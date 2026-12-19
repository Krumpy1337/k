bool x_call_is_inlined(struct X64* x, int id) {
    assert((int)x.ast.expr_kind[id] == 9);
    let fid = (int)x.ast.expr_c[id];
    if (fid < 0) {
        return false;
    }
    assert(fid < x.ast.fn_len);
    return (int)x.fn_inline[fid] != 0;
}

void x_opt_mark_inline(struct X64* x) {
    let i = 0;
    let steps = 0;
    while (steps < limit_functions()) {
        steps = steps + 1;
        if (i >= x.ast.fn_len) {
            return;
        }
        x.fn_inline[i] = (u64)0;
        i = i + 1;
    }
    fail_steps("x64 opt inline", limit_functions());
}

int x_fn_entry_rank(struct X64* x, int f) {
    let ast = x.ast;
    let ff = (int)ast.fn_file[f];
    let fs = (int)ast.fn_start[f];
    let fe = (int)ast.fn_end[f];
    if (span_is_text(x.files, ff, fs, fe, "main")) {
        return 2;
    }
    if (span_is_text(x.files, ff, fs, fe, "kmain")) {
        return 1;
    }
    return 0;
}

bool x_opt_is_root(struct X64* x, int f) {
    let ast = x.ast;
    if ((int)ast.fn_is_extern[f] != 0) {
        return false;
    }
    if ((int)ast.fn_is_interrupt[f] != 0) {
        return true;
    }
    return x_fn_entry_rank(x, f) > 0;
}

void x_opt_own_range(struct X64* x, int f, int first, int last) {
    assert(first >= 0 && last < x.tokens.len);
    let t = first;
    let steps = 0;
    while (steps < limit_tokens()) {
        steps = steps + 1;
        if (t > last) {
            return;
        }
        x.opt_tok_owner[t] = (u64)f;
        t = t + 1;
    }
    fail_steps("x64 opt own range", limit_tokens());
}

void x_opt_clear(struct X64* x) {
    let t = 0;
    let steps = 0;
    while (steps < limit_tokens()) {
        steps = steps + 1;
        if (t >= x.tokens.len) {
            return;
        }
        x.opt_tok_owner[t] = (u64)0 - (u64)1;
        t = t + 1;
    }
    fail_steps("x64 opt clear", limit_tokens());
}

void x_opt_init_fns(struct X64* x) {
    let ast = x.ast;
    x_opt_clear(x);
    let f = 0;
    let steps = 0;
    while (steps < limit_functions()) {
        steps = steps + 1;
        if (f >= ast.fn_len) {
            x.opt_edge_start[f] = (u64)0;
            return;
        }
        x.fn_reach[f] = (u64)0;
        x.fn_emitted[f] = (u64)0;
        x.opt_edge_start[f] = (u64)0;
        if ((int)ast.fn_is_extern[f] == 0) {
            x_opt_own_range(x, f, (int)ast.fn_open_tok[f], (int)ast.fn_close_tok[f]);
        }
        if (x_opt_is_root(x, f)) {
            x.fn_reach[f] = (u64)1;
        }
        f = f + 1;
    }
    fail_steps("x64 opt init fns", limit_functions());
}

int x_opt_callee(struct X64* x, int e) {
    let ast = x.ast;
    let kind = (int)ast.expr_kind[e];
    if (kind == 14) {
        let taken = (int)ast.expr_a[e];
        assert(taken >= 0 && taken < ast.fn_len);
        return taken;
    }
    if (kind != 9) {
        return -1;
    }
    let fid = (int)ast.expr_c[e];
    if (fid < 0) {
        return -1;
    }
    if (x_call_is_inlined(x, e)) {
        return -1;
    }
    return fid;
}

int x_opt_owner(struct X64* x, int e) {
    let tok = (int)x.ast.expr_tok[e];
    if (tok < 0 || tok >= x.tokens.len) {
        return -1;
    }
    return (int)x.opt_tok_owner[tok];
}

void x_opt_count_edges(struct X64* x) {
    let e = 0;
    let steps = 0;
    while (steps < limit_exprs()) {
        steps = steps + 1;
        if (e >= x.ast.expr_len) {
            return;
        }
        let callee = x_opt_callee(x, e);
        let owner = x_opt_owner(x, e);
        if (callee >= 0 && owner < 0) {
            x.fn_reach[callee] = (u64)1;
        }
        if (callee >= 0 && owner >= 0) {
            x.opt_edge_start[owner + 1] = (u64)((int)x.opt_edge_start[owner + 1] + 1);
        }
        e = e + 1;
    }
    fail_steps("x64 opt count edges", limit_exprs());
}

void x_opt_prefix_sums(struct X64* x) {
    let f = 0;
    let steps = 0;
    while (steps < limit_functions()) {
        steps = steps + 1;
        if (f >= x.ast.fn_len) {
            return;
        }
        x.opt_edge_start[f + 1] = (u64)((int)x.opt_edge_start[f + 1] + (int)x.opt_edge_start[f]);
        x.opt_edge_fill[f] = x.opt_edge_start[f];
        f = f + 1;
    }
    fail_steps("x64 opt prefix sums", limit_functions());
}

void x_opt_fill_edges(struct X64* x) {
    let e = 0;
    let steps = 0;
    while (steps < limit_exprs()) {
        steps = steps + 1;
        if (e >= x.ast.expr_len) {
            return;
        }
        let callee = x_opt_callee(x, e);
        let owner = x_opt_owner(x, e);
        if (callee >= 0 && owner >= 0) {
            let slot = (int)x.opt_edge_fill[owner];
            x.opt_edge_to[slot] = (u64)callee;
            x.opt_edge_fill[owner] = (u64)(slot + 1);
        }
        e = e + 1;
    }
    fail_steps("x64 opt fill edges", limit_exprs());
}

void x_opt_push(struct X64* x, int f) {
    if (x.opt_work_len >= limit_functions()) {
        fail_capacity("x64 opt worklist", limit_functions());
    }
    x.opt_work[x.opt_work_len] = (u64)f;
    x.opt_work_len = x.opt_work_len + 1;
}

void x_opt_seed(struct X64* x) {
    x.opt_work_len = 0;
    let f = 0;
    let steps = 0;
    while (steps < limit_functions()) {
        steps = steps + 1;
        if (f >= x.ast.fn_len) {
            return;
        }
        if ((int)x.fn_reach[f] != 0) {
            x_opt_push(x, f);
        }
        f = f + 1;
    }
    fail_steps("x64 opt seed", limit_functions());
}

void x_opt_visit_edges(struct X64* x, int f) {
    let i = (int)x.opt_edge_start[f];
    let end = (int)x.opt_edge_start[f + 1];
    let steps = 0;
    while (steps < limit_exprs()) {
        steps = steps + 1;
        if (i >= end) {
            return;
        }
        let to = (int)x.opt_edge_to[i];
        if ((int)x.fn_reach[to] == 0) {
            x.fn_reach[to] = (u64)1;
            x_opt_push(x, to);
        }
        i = i + 1;
    }
    fail_steps("x64 opt visit edges", limit_exprs());
}

void x_opt_walk(struct X64* x) {
    x_opt_seed(x);
    let steps = 0;
    while (steps < limit_functions()) {
        steps = steps + 1;
        if (x.opt_work_len == 0) {
            return;
        }
        x.opt_work_len = x.opt_work_len - 1;
        x_opt_visit_edges(x, (int)x.opt_work[x.opt_work_len]);
    }
    fail_steps("x64 opt walk", limit_functions());
}

void x_opt_reach(struct X64* x) {
    x_opt_init_fns(x);
    x_opt_count_edges(x);
    x_opt_prefix_sums(x);
    x_opt_fill_edges(x);
    x_opt_walk(x);
}
