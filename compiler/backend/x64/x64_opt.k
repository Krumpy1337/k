bool x_call_is_inlined(struct X64* x, int id) {
    assert((int)x.ast.expr_kind[id] == 9);
    let fid = (int)x.ast.expr_c[id];
    if (fid < 0) {
        return false;
    }
    assert(fid < x.ast.fn_len);
    if ((int)x.ast.expr_b[id] != (int)x.ast.fn_param_len[fid]) {
        return false;
    }
    return (int)x.fn_inline[fid] != 0;
}

int x_inl_param_index(struct X64* x, int f, int lid) {
    let ast = x.ast;
    let pstart = (int)ast.fn_param_start[f];
    let plen = (int)ast.fn_param_len[f];
    let i = 0;
    let steps = 0;
    while (steps < limit_params()) {
        steps = steps + 1;
        if (i >= plen) { return -1; }
        if ((int)ast.param_local[pstart + i] == lid) { return i; }
        i = i + 1;
    }
    fail_steps("x64 inline param", limit_params());
    return -1;
}

bool x_inl_scalar(struct Ast* ast, int ty) {
    if (ty_is_ptr(ty)) { return true; }
    if (ty_is_struct_base(ty)) { return false; }
    let sz = ast_type_size(ast, ty);
    return sz >= 1 && sz <= 8;
}

bool x_inl_node_ok(struct X64* x, int f, int id) {
    let ast = x.ast;
    let k = (int)ast.expr_kind[id];
    let a = (int)ast.expr_a[id];
    if (k == 1 || k == 2 || k == 4 || k == 13) { return true; }
    if (k == 5) { return x_inl_param_index(x, f, a) >= 0; }
    if (k == 6 && a == 3) { return false; }
    if (k == 8 && (a == 52 || a == 53)) { return false; }
    if (k == 11 && (int)ast.expr_c[id] == 0) { return false; }
    if (k == 6 || k == 7) {
        x_ek_push(x, 1, (int)ast.expr_b[id], 0);
        return true;
    }
    if (k == 8) {
        x_ek_push(x, 1, (int)ast.expr_b[id], 0);
        x_ek_push(x, 1, (int)ast.expr_c[id], 0);
        return true;
    }
    if (k == 10 || k == 11) {
        x_ek_push(x, 1, a, 0);
        if (k == 10) { x_ek_push(x, 1, (int)ast.expr_b[id], 0); }
        return true;
    }
    return false;
}

bool x_inl_body_ok(struct X64* x, int f, int root) {
    x.ek_len = 0;
    x_ek_push(x, 1, root, 0);
    let count = 0;
    let steps = 0;
    while (steps < limit_eval_stack()) {
        steps = steps + 1;
        if (x.ek_len == 0) { return true; }
        x.ek_len = x.ek_len - 1;
        count = count + 1;
        if (count > 16) { return false; }
        if (!x_inl_node_ok(x, f, (int)x.ek_id[x.ek_len])) { return false; }
    }
    fail_steps("x64 inline body", limit_eval_stack());
    return false;
}

bool x_inl_params_ok(struct X64* x, int f) {
    let ast = x.ast;
    let pstart = (int)ast.fn_param_start[f];
    let plen = (int)ast.fn_param_len[f];
    if (plen > abi_reg_count(x.target)) { return false; }
    let i = 0;
    let steps = 0;
    while (steps < limit_params()) {
        steps = steps + 1;
        if (i >= plen) { return true; }
        if (!x_inl_scalar(ast, (int)ast.param_type[pstart + i])) { return false; }
        i = i + 1;
    }
    fail_steps("x64 inline params", limit_params());
    return false;
}

bool x_fn_inlinable(struct X64* x, int f) {
    let ast = x.ast;
    if ((int)ast.fn_is_extern[f] != 0 || (int)ast.fn_is_interrupt[f] != 0) { return false; }
    if (x_fn_entry_rank(x, f) != 0) { return false; }
    let ff = (int)ast.fn_file[f];
    let fs = (int)ast.fn_start[f];
    let fe = (int)ast.fn_end[f];
    if (span_is_text(x.files, ff, fs, fe, "_start")) { return false; }
    if (span_is_text(x.files, ff, fs, fe, "efi_main")) { return false; }
    if (!x_inl_scalar(ast, (int)ast.fn_ret[f]) || !x_inl_params_ok(x, f)) { return false; }
    let body = (int)ast.fn_body_first[f];
    if (body < 0) { return false; }
    if ((int)ast.stmt_kind[body] != 6 || (int)ast.stmt_next[body] >= 0) { return false; }
    let root = (int)ast.stmt_a[body];
    if (root < 0) { return false; }
    return x_inl_body_ok(x, f, root);
}

void x_opt_mark_inline(struct X64* x) {
    let i = 0;
    let steps = 0;
    while (steps < limit_functions()) {
        steps = steps + 1;
        if (i >= x.ast.fn_len) {
            x.inline_marked = 1;
            return;
        }
        x.fn_inline[i] = (u64)0;
        if (x.trace_enabled == 0 && x_fn_inlinable(x, i)) {
            x.fn_inline[i] = (u64)1;
        }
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
