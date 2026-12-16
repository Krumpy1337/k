struct Linter {
    struct Ast* ast;
    struct Tokens* tokens;
    struct Files* files;
    struct Out* err;
    int violations;

    u64* edge_from;
    u64* edge_to;
    int edge_len;

    u64* indeg;
    u64* queue;
    u64* st_id;
    u64* st_depth;
    int st_len;

    u64* ex_stk;
    int ex_len;

    int total_asserts;
    int nontrivial_fns;
    int first_nontrivial_fn;
}

void lint_init(struct Linter* l, struct Arena* arena, struct Ast* ast, struct Tokens* tokens, struct Files* files, struct Out* err) {
    l.ast = ast;
    l.tokens = tokens;
    l.files = files;
    l.err = err;
    l.violations = 0;

    let ec = limit_call_edges();
    l.edge_from = arena_words(arena, ec);
    l.edge_to = arena_words(arena, ec);
    l.edge_len = 0;

    let fc = limit_functions();
    l.indeg = arena_words(arena, fc);
    l.queue = arena_words(arena, fc);

    let sc = limit_parse_stack();
    l.st_id = arena_words(arena, sc);
    l.st_depth = arena_words(arena, sc);
    l.st_len = 0;

    l.ex_stk = arena_words(arena, limit_eval_stack());
    l.ex_len = 0;

    l.total_asserts = 0;
    l.nontrivial_fns = 0;
    l.first_nontrivial_fn = -1;
}

int lint_count_newlines(u8* src, int start, int end, int fuel) {
    let at = start;
    let lines = 0;
    let steps = 0;
    while (steps < fuel) {
        steps = steps + 1;
        if (at >= end) {
            return lines;
        }
        if ((int)src[at] == 10) {
            lines = lines + 1;
        }
        at = at + 1;
    }
    fail_steps("lint count lines", fuel);
    return lines;
}

int lint_line_of(struct Linter* l, int file, int byte_off) {
    let src = file_source(l.files, file);
    return lint_count_newlines(src, 0, byte_off, byte_off + 1) + 1;
}

void lint_report(struct Linter* l, int file, int byte_off, char* msg) {
    l.violations = l.violations + 1;
    let pstart = (int)l.files.path_start[file];
    let plen = (int)l.files.path_len[file];
    out_span(l.err, l.files.paths, pstart, pstart + plen, plen + 1);
    out_text(l.err, ":");
    out_decimal(l.err, lint_line_of(l, file, byte_off));
    out_text(l.err, ": error: ");
    out_text(l.err, msg);
    out_text(l.err, "\n");
}

void lint_add_edge(struct Linter* l, int caller, int callee) {
    if (l.edge_len >= limit_call_edges()) {
        fail_capacity("lint call edges", limit_call_edges());
    }
    let id = l.edge_len;
    l.edge_from[id] = (u64)caller;
    l.edge_to[id] = (u64)callee;
    l.edge_len = id + 1;
}

bool lint_path_ends_limits(struct Files* files, int file) {
    let pstart = (int)files.path_start[file];
    let plen = (int)files.path_len[file];
    if (plen < 8) {
        return false;
    }
    return bytes_equal_text(files.paths, pstart + plen - 8, 8, "limits.k", 9);
}

void lint_ex_push(struct Linter* l, int eid) {
    if (l.ex_len >= limit_eval_stack()) {
        fail_capacity("lint expr stack", limit_eval_stack());
    }
    l.ex_stk[l.ex_len] = (u64)eid;
    l.ex_len = l.ex_len + 1;
}

void lint_push_call_args(struct Linter* l, int first_arg) {
    let cur = first_arg;
    let steps = 0;
    while (steps < limit_args()) {
        steps = steps + 1;
        if (cur < 0) {
            return;
        }
        lint_ex_push(l, (int)l.ast.arg_expr[cur]);
        cur = (int)l.ast.arg_next[cur];
    }
    fail_steps("lint call args", limit_args());
}

void lint_scan_expr_node(struct Linter* l, int fid, bool is_main, int eid) {
    let ast = l.ast;
    let k = (int)ast.expr_kind[eid];
    if (k == 6) { lint_ex_push(l, (int)ast.expr_b[eid]); return; }
    if (k == 7) { lint_ex_push(l, (int)ast.expr_b[eid]); return; }
    if (k == 8) {
        lint_ex_push(l, (int)ast.expr_c[eid]);
        lint_ex_push(l, (int)ast.expr_b[eid]);
        return;
    }
    if (k == 10) {
        lint_ex_push(l, (int)ast.expr_b[eid]);
        lint_ex_push(l, (int)ast.expr_a[eid]);
        return;
    }
    if (k == 11) { lint_ex_push(l, (int)ast.expr_a[eid]); return; }
    if (k != 9) {
        return;
    }
    lint_push_call_args(l, (int)ast.expr_a[eid]);
    let tok = (int)ast.expr_tok[eid];
    let f = (int)l.tokens.file[tok];
    let s = (int)l.tokens.start[tok];
    let e = (int)l.tokens.end[tok];
    if (is_main == false) {
        if (span_is_text(l.files, f, s, e, "k_rt_reserve")) {
            lint_report(l, f, s, "only `main` may call `k_rt_reserve`");
        }
    }
    let callee = (int)ast.expr_c[eid];
    if (callee == -28) {
        l.total_asserts = l.total_asserts + 1;
    }
    if (lint_is_guard_call(l.files, f, s, e)) {
        l.total_asserts = l.total_asserts + 1;
    }
    if (callee >= 0) {
        if ((int)ast.fn_is_extern[callee] == 0) {
            lint_add_edge(l, fid, callee);
        }
    }
}

void lint_scan_expr(struct Linter* l, int fid, bool is_main, int root) {
    if (root < 0) {
        return;
    }
    l.ex_len = 0;
    lint_ex_push(l, root);
    let steps = 0;
    while (steps < limit_eval_stack()) {
        steps = steps + 1;
        if (l.ex_len == 0) {
            return;
        }
        l.ex_len = l.ex_len - 1;
        lint_scan_expr_node(l, fid, is_main, (int)l.ex_stk[l.ex_len]);
    }
    fail_steps("lint scan expr", limit_eval_stack());
}
