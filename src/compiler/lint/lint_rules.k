bool lint_is_guard_call(struct Files* files, int f, int s, int e) {
    if (e - s >= 5) {
        if (bytes_equal_text(file_source(files, f), s, 5, "fail_", 6)) {
            return true;
        }
    }
    if (span_is_text(files, f, s, e, "k_rt_panic")) { return true; }
    if (span_is_text(files, f, s, e, "p_error")) { return true; }
    if (span_is_text(files, f, s, e, "sema_error")) { return true; }
    return span_is_text(files, f, s, e, "lint_report");
}

bool lint_is_param(struct Linter* l, int fid, int tok) {
    let ast = l.ast;
    let pstart = (int)ast.fn_param_start[fid];
    let plen = (int)ast.fn_param_len[fid];
    let tf = (int)l.tokens.file[tok];
    let ts = (int)l.tokens.start[tok];
    let te = (int)l.tokens.end[tok];
    let i = 0;
    let steps = 0;
    while (steps < limit_params()) {
        steps = steps + 1;
        if (i >= plen) {
            return false;
        }
        let pid = pstart + i;
        let pf = (int)ast.param_file[pid];
        let ps = (int)ast.param_start[pid];
        let pe = (int)ast.param_end[pid];
        if (span_equal(l.files, tf, ts, te, pf, ps, pe)) {
            return true;
        }
        i = i + 1;
    }
    fail_steps("lint is param", limit_params());
    return false;
}

bool lint_is_valid_bound(struct Linter* l, int fid, int rhs) {
    let ast = l.ast;
    let rk = (int)ast.expr_kind[rhs];
    if (rk == 5) {
        return lint_is_param(l, fid, (int)ast.expr_tok[rhs]);
    }
    if (rk == 9) {
        let callee = (int)ast.expr_c[rhs];
        if (callee >= 0) {
            return lint_path_ends_limits(l.files, (int)ast.fn_file[callee]);
        }
        return false;
    }
    if (rk == 11) {
        let ftok = (int)ast.expr_tok[rhs];
        let ff = (int)l.tokens.file[ftok];
        let fs = (int)l.tokens.start[ftok];
        let fe = (int)l.tokens.end[ftok];
        if (span_is_text(l.files, ff, fs, fe, "len")) { return true; }
        return span_is_text(l.files, ff, fs, fe, "cap");
    }
    return false;
}

bool lint_block_ends_return(struct Linter* l, int first) {
    let cur = first;
    let last = -1;
    let steps = 0;
    while (steps < limit_stmts()) {
        steps = steps + 1;
        if (cur < 0) {
            if (last < 0) {
                return false;
            }
            return (int)l.ast.stmt_kind[last] == 6;
        }
        last = cur;
        cur = (int)l.ast.stmt_next[cur];
    }
    fail_steps("lint block end", limit_stmts());
    return false;
}

bool lint_is_step_inc(struct Linter* l, int s1, int ctr_tok) {
    let ast = l.ast;
    if ((int)ast.stmt_kind[s1] != 3) { return false; }
    let lhs = (int)ast.stmt_a[s1];
    let rhs = (int)ast.stmt_b[s1];
    if ((int)ast.expr_kind[lhs] != 5) { return false; }
    if ((int)ast.expr_kind[rhs] != 8) { return false; }
    if ((int)ast.expr_a[rhs] != 22) { return false; }
    let rl = (int)ast.expr_b[rhs];
    let rr = (int)ast.expr_c[rhs];
    if ((int)ast.expr_kind[rl] != 5) { return false; }
    if ((int)ast.expr_kind[rr] != 1) { return false; }
    if ((int)ast.expr_a[rr] != 1) { return false; }
    let cf = (int)l.tokens.file[ctr_tok];
    let cs = (int)l.tokens.start[ctr_tok];
    let ce = (int)l.tokens.end[ctr_tok];
    let lt = (int)ast.expr_tok[lhs];
    if (span_equal(l.files, cf, cs, ce, (int)l.tokens.file[lt], (int)l.tokens.start[lt], (int)l.tokens.end[lt]) == false) {
        return false;
    }
    let rlt = (int)ast.expr_tok[rl];
    return span_equal(l.files, cf, cs, ce, (int)l.tokens.file[rlt], (int)l.tokens.start[rlt], (int)l.tokens.end[rlt]);
}

void lint_check_while_body(struct Linter* l, int sid, int ctr_tok, int f, int off) {
    let ast = l.ast;
    let s1 = (int)ast.stmt_b[sid];
    if (s1 < 0) {
        lint_report(l, f, off, "fuel loop body is empty");
        return;
    }
    if (lint_is_step_inc(l, s1, ctr_tok) == false) {
        lint_report(l, f, off, "fuel loop first statement must increment counter by 1");
    }
    let s2 = (int)ast.stmt_next[s1];
    if (s2 < 0) {
        lint_report(l, f, off, "fuel loop second statement must be an early-exit `if`");
        return;
    }
    if ((int)ast.stmt_kind[s2] != 4) {
        lint_report(l, f, off, "fuel loop second statement must be `if (<done>) { return ...; }`");
        return;
    }
    if ((int)ast.stmt_c[s2] >= 0) {
        lint_report(l, f, off, "fuel loop early-exit `if` must not have `else`");
    }
    if (lint_block_ends_return(l, (int)ast.stmt_b[s2]) == false) {
        lint_report(l, f, off, "fuel loop early-exit `if` must end in `return`");
    }
}

void lint_check_while(struct Linter* l, int fid, int sid) {
    let ast = l.ast;
    let tok = (int)ast.stmt_tok[sid];
    let f = (int)l.tokens.file[tok];
    let off = (int)l.tokens.start[tok];
    let cond = (int)ast.stmt_a[sid];
    if ((int)ast.expr_kind[cond] != 8) {
        lint_report(l, f, off, "while condition must be `<counter> < <bound>`");
        return;
    }
    if ((int)ast.expr_a[cond] != 29) {
        lint_report(l, f, off, "while condition must use `<`");
        return;
    }
    let lhs = (int)ast.expr_b[cond];
    let rhs = (int)ast.expr_c[cond];
    if ((int)ast.expr_kind[lhs] != 5) {
        lint_report(l, f, off, "fuel loop counter must be a variable");
        return;
    }
    if (lint_is_valid_bound(l, fid, rhs) == false) {
        lint_report(l, f, off, "fuel loop bound must be a parameter, limits.k call, or `.len`/`.cap`");
    }
    lint_check_while_body(l, sid, (int)ast.expr_tok[lhs], f, off);
    let nxt = (int)ast.stmt_next[sid];
    if (nxt < 0) {
        lint_report(l, f, off, "fuel loop must be followed by a call reporting exhausted step limit");
        return;
    }
    let nk = (int)ast.stmt_kind[nxt];
    let ne = (int)ast.stmt_a[nxt];
    if (nk == 7) {
        if ((int)ast.expr_kind[ne] == 9) { return; }
    }
    if (nk == 6) {
        if (ne >= 0) {
            if ((int)ast.expr_kind[ne] == 9) { return; }
        }
    }
    lint_report(l, f, off, "fuel loop must be followed by a call statement or return call");
}

void lint_st_push(struct Linter* l, int sid, int depth) {
    if (sid < 0) {
        return;
    }
    if (l.st_len >= limit_parse_stack()) {
        fail_capacity("lint stmt stack", limit_parse_stack());
    }
    l.st_id[l.st_len] = (u64)sid;
    l.st_depth[l.st_len] = (u64)depth;
    l.st_len = l.st_len + 1;
}

void lint_maybe_count_guard(struct Linter* l, int sid, int depth) {
    if (depth != 0) {
        return;
    }
    if ((int)l.ast.stmt_c[sid] >= 0) {
        return;
    }
    if (lint_block_ends_return(l, (int)l.ast.stmt_b[sid])) {
        l.total_asserts = l.total_asserts + 1;
    }
}

bool lint_is_valid_range_bound(struct Linter* l, int fid, int rhs) {
    let ast = l.ast;
    let rk = (int)ast.expr_kind[rhs];
    if (rk == 1) { return true; }
    if (rk == 8) {
        let op = (int)ast.expr_a[rhs];
        if (op == 22 || op == 23 || op == 24) {
            return lint_is_valid_bound(l, fid, (int)ast.expr_b[rhs]) || (int)ast.expr_kind[(int)ast.expr_b[rhs]] == 1;
        }
    }
    return lint_is_valid_bound(l, fid, rhs);
}

void lint_check_for_range(struct Linter* l, int fid, bool is_main, int sid, int depth) {
    let ast = l.ast;
    let re = (int)ast.stmt_a[sid];
    let tok = (int)ast.stmt_tok[sid];
    lint_scan_expr(l, fid, is_main, (int)ast.expr_a[re]);
    lint_scan_expr(l, fid, is_main, (int)ast.expr_b[re]);
    if (lint_is_valid_range_bound(l, fid, (int)ast.expr_b[re]) == false) {
        lint_report(l, (int)l.tokens.file[tok], (int)l.tokens.start[tok], "for-range bound must be constant, parameter, limits.k call, or `.len`/`.cap`");
    }
    if ((int)ast.stmt_c[sid] >= 0) { lint_st_push(l, (int)ast.stmt_c[sid], depth + 1); }
    lint_st_push(l, (int)ast.stmt_b[sid], depth + 1);
}

void lint_check_stmt_hi(struct Linter* l, int fid, bool is_main, int sid, int depth, int k) {
    let ast = l.ast;
    if (k == 11) {
        if ((int)ast.stmt_b[sid] >= 0) { lint_scan_expr(l, fid, is_main, (int)ast.stmt_b[sid]); }
        lint_st_push(l, (int)ast.stmt_c[sid], depth + 1);
        lint_st_push(l, (int)ast.stmt_d[sid], depth + 1);
        lint_st_push(l, (int)ast.stmt_a[sid], depth + 1);
        return;
    }
    if (k == 12) {
        lint_scan_expr(l, fid, is_main, (int)ast.stmt_a[sid]);
        lint_st_push(l, (int)ast.stmt_b[sid], depth + 1);
        return;
    }
    if (k == 13) {
        if ((int)ast.stmt_b[sid] == 0) { lint_scan_expr(l, fid, is_main, (int)ast.stmt_a[sid]); }
        return;
    }
    lint_check_for_range(l, fid, is_main, sid, depth);
}

void lint_check_stmt(struct Linter* l, int fid, bool is_main, int sid, int depth) {
    let ast = l.ast;
    let k = (int)ast.stmt_kind[sid];
    if (depth > 3) {
        let tok = (int)ast.stmt_tok[sid];
        lint_report(l, (int)l.tokens.file[tok], (int)l.tokens.start[tok], "block nesting depth exceeds 3");
    }
    if (k == 1 || k == 6) { lint_scan_expr(l, fid, is_main, (int)ast.stmt_a[sid]); return; }
    if (k == 2) { return; }
    if (k == 3) {
        lint_scan_expr(l, fid, is_main, (int)ast.stmt_a[sid]);
        lint_scan_expr(l, fid, is_main, (int)ast.stmt_b[sid]);
        return;
    }
    if (k == 4) {
        lint_maybe_count_guard(l, sid, depth);
        lint_scan_expr(l, fid, is_main, (int)ast.stmt_a[sid]);
        lint_st_push(l, (int)ast.stmt_c[sid], depth + 1);
        lint_st_push(l, (int)ast.stmt_b[sid], depth + 1);
        return;
    }
    if (k == 5) {
        lint_scan_expr(l, fid, is_main, (int)ast.stmt_a[sid]);
        lint_check_while(l, fid, sid);
        lint_st_push(l, (int)ast.stmt_b[sid], depth + 1);
        return;
    }
    if (k == 7) {
        let eid = (int)ast.stmt_a[sid];
        lint_scan_expr(l, fid, is_main, eid);
        if ((int)ast.expr_kind[eid] == 9) {
            if (ty_base((int)ast.expr_type[eid]) != 10) {
                let tok = (int)ast.expr_tok[eid];
                lint_report(l, (int)l.tokens.file[tok], (int)l.tokens.start[tok], "call discards non-void return value");
            }
        }
        return;
    }
    if (k >= 11) {
        lint_check_stmt_hi(l, fid, is_main, sid, depth, k);
        return;
    }
    if (k >= 9) {
        return;
    }
    lint_st_push(l, (int)ast.stmt_a[sid], depth + 1);
}

void lint_check_fn(struct Linter* l, int fid) {
    let ast = l.ast;
    let ff = (int)ast.fn_file[fid];
    let fs = (int)ast.fn_start[fid];
    let fe = (int)ast.fn_end[fid];
    let is_main = span_is_text(l.files, ff, fs, fe, "main");
    let ot = (int)ast.fn_open_tok[fid];
    let ct = (int)ast.fn_close_tok[fid];
    let os = (int)l.tokens.start[ot];
    let ce = (int)l.tokens.end[ct];
    let body_lines = lint_count_newlines(file_source(l.files, ff), os, ce, ce - os + 1) + 1;
    if (body_lines > 60) {
        lint_report(l, ff, fs, "function body exceeds 60 lines");
    }
    if (body_lines > 15) {
        l.nontrivial_fns = l.nontrivial_fns + 1;
        if (l.first_nontrivial_fn < 0) {
            l.first_nontrivial_fn = fid;
        }
    }
    l.st_len = 0;
    lint_st_push(l, (int)ast.fn_body_first[fid], 0);
    let steps = 0;
    while (steps < limit_stmts()) {
        steps = steps + 1;
        if (l.st_len == 0) {
            return;
        }
        l.st_len = l.st_len - 1;
        let sid = (int)l.st_id[l.st_len];
        let dep = (int)l.st_depth[l.st_len];
        lint_st_push(l, (int)ast.stmt_next[sid], dep);
        lint_check_stmt(l, fid, is_main, sid, dep);
    }
    fail_steps("lint fn", limit_stmts());
}

int lint_kahn_relax(struct Linter* l, int u, int qtail_init) {
    let qt = qtail_init;
    let i = 0;
    let steps = 0;
    while (steps < limit_call_edges()) {
        steps = steps + 1;
        if (i >= l.edge_len) {
            return qt;
        }
        if ((int)l.edge_from[i] == u) {
            let v = (int)l.edge_to[i];
            let deg = (int)l.indeg[v] - 1;
            l.indeg[v] = (u64)deg;
            if (deg == 0) {
                l.queue[qt] = (u64)v;
                qt = qt + 1;
            }
        }
        i = i + 1;
    }
    fail_steps("lint kahn relax", limit_call_edges());
    return qt;
}

int lint_kahn_init(struct Linter* l) {
    let ast = l.ast;
    let i = 0;
    let s1 = 0;
    while (s1 < limit_functions()) {
        s1 = s1 + 1;
        if (i >= ast.fn_len) {
            return lint_kahn_indeg(l);
        }
        l.indeg[i] = (u64)0;
        i = i + 1;
    }
    fail_steps("lint kahn zero", limit_functions());
    return 0;
}

int lint_kahn_indeg(struct Linter* l) {
    let i = 0;
    let s1 = 0;
    while (s1 < limit_call_edges()) {
        s1 = s1 + 1;
        if (i >= l.edge_len) {
            return lint_kahn_seed(l);
        }
        let v = (int)l.edge_to[i];
        l.indeg[v] = (u64)((int)l.indeg[v] + 1);
        i = i + 1;
    }
    fail_steps("lint kahn indeg", limit_call_edges());
    return 0;
}

int lint_kahn_seed(struct Linter* l) {
    let ast = l.ast;
    let qt = 0;
    let i = 0;
    let s1 = 0;
    while (s1 < limit_functions()) {
        s1 = s1 + 1;
        if (i >= ast.fn_len) {
            return qt;
        }
        if ((int)l.indeg[i] == 0) {
            l.queue[qt] = (u64)i;
            qt = qt + 1;
        }
        i = i + 1;
    }
    fail_steps("lint kahn seed", limit_functions());
    return qt;
}

void lint_report_cycles(struct Linter* l) {
    let ast = l.ast;
    let i = 0;
    let steps = 0;
    while (steps < limit_functions()) {
        steps = steps + 1;
        if (i >= ast.fn_len) {
            return;
        }
        if ((int)l.indeg[i] > 0) {
            lint_report(l, (int)ast.fn_file[i], (int)ast.fn_start[i], "call graph cycle (recursion forbidden)");
        }
        i = i + 1;
    }
    fail_steps("lint report cycles", limit_functions());
}

void lint_check_cycles(struct Linter* l) {
    let qtail = lint_kahn_init(l);
    let qhead = 0;
    let steps = 0;
    while (steps < limit_functions()) {
        steps = steps + 1;
        if (qhead >= qtail) {
            lint_report_cycles(l);
            return;
        }
        let u = (int)l.queue[qhead];
        qhead = qhead + 1;
        qtail = lint_kahn_relax(l, u, qtail);
    }
    fail_steps("lint cycles", limit_functions());
}

void lint_check_assert_density(struct Linter* l) {
    if (l.nontrivial_fns == 0) {
        return;
    }
    if (l.total_asserts >= l.nontrivial_fns * 2) {
        return;
    }
    let nf = l.first_nontrivial_fn;
    lint_report(l, (int)l.ast.fn_file[nf], (int)l.ast.fn_start[nf], "assertion/guard density below 2 per non-trivial function (Rule 5)");
}

int lint_run_all(struct Linter* l) {
    let ast = l.ast;
    let i = 0;
    let steps = 0;
    while (steps < limit_functions()) {
        steps = steps + 1;
        if (i >= ast.fn_len) {
            lint_check_cycles(l);
            lint_check_assert_density(l);
            return l.violations;
        }
        if ((int)ast.fn_is_extern[i] == 0) {
            lint_check_fn(l, i);
        }
        i = i + 1;
    }
    fail_steps("lint run all", limit_functions());
    return l.violations;
}
