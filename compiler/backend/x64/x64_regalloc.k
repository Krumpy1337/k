int x_callee_reg(int slot) {
    if (slot == 0) { return 3; }
    if (slot == 1) { return 12; }
    if (slot == 2) { return 13; }
    if (slot == 3) { return 14; }
    return 15;
}

void x_ra_note_local(struct X64* x, int lid, int addr_taken, int weight) {
    if (lid < 0) { return; }
    if (addr_taken != 0) {
        x.local_uses[lid] = (u64)999999999;
        return;
    }
    let u = (int)x.local_uses[lid];
    if (u >= 999999999) { return; }
    u = u + weight;
    if (u >= 999999999) { u = 999999998; }
    x.local_uses[lid] = (u64)u;
}

int x_ra_weight(int depth) {
    if (depth <= 0) { return 1; }
    if (depth == 1) { return 8; }
    if (depth == 2) { return 64; }
    return 512;
}

void x_ra_push_args(struct X64* x, int first_arg) {
    let cur = first_arg;
    let steps = 0;
    while (steps < limit_args()) {
        steps = steps + 1;
        if (cur < 0) { return; }
        x_ek_push(x, 1, (int)x.ast.arg_expr[cur], 0);
        cur = (int)x.ast.arg_next[cur];
    }
    fail_steps("ra call args", limit_args());
}

void x_ra_visit_expr(struct X64* x, int id, int flag, int weight) {
    let ast = x.ast;
    let k = (int)ast.expr_kind[id];
    if (k == 5) {
        x_ra_note_local(x, (int)ast.expr_a[id], flag, weight);
        return;
    }
    if (k == 6) {
        let cf = 0;
        if ((int)ast.expr_a[id] == 3) { cf = 1; }
        x_ek_push(x, 1, (int)ast.expr_b[id], cf);
        return;
    }
    if (k == 7) { x_ek_push(x, 1, (int)ast.expr_b[id], 0); return; }
    if (k == 8) {
        x_ek_push(x, 1, (int)ast.expr_b[id], 0);
        x_ek_push(x, 1, (int)ast.expr_c[id], 0);
        return;
    }
    if (k == 9) {
        if ((int)ast.expr_c[id] != -28 && !x_call_is_inlined(x, id)) { x.ra_nonleaf = 1; }
        x_ra_push_args(x, (int)ast.expr_a[id]);
        return;
    }
    if (k == 10) {
        x_ek_push(x, 1, (int)ast.expr_a[id], 0);
        x_ek_push(x, 1, (int)ast.expr_b[id], 0);
        return;
    }
    if (k == 11) {
        let bf = 0;
        if ((int)ast.expr_c[id] == 0) { bf = 1; }
        x_ek_push(x, 1, (int)ast.expr_a[id], bf);
    }
}

void x_ra_scan_expr(struct X64* x, int root, int depth) {
    let weight = x_ra_weight(depth);
    if (root < 0) { return; }
    x.ek_len = 0;
    x_ek_push(x, 1, root, 0);
    let steps = 0;
    while (steps < limit_eval_stack()) {
        steps = steps + 1;
        if (x.ek_len == 0) { return; }
        x.ek_len = x.ek_len - 1;
        let id = (int)x.ek_id[x.ek_len];
        let fl = (int)x.ek_flag[x.ek_len];
        x_ra_visit_expr(x, id, fl, weight);
    }
    fail_steps("ra expr", limit_eval_stack());
}

void x_ra_scan_one_stmt(struct X64* x, int sid, int d) {
    let ast = x.ast;
    let k = (int)ast.stmt_kind[sid];
    let a = (int)ast.stmt_a[sid];
    let b = (int)ast.stmt_b[sid];
    let c = (int)ast.stmt_c[sid];
    if (k == 1) {
        x_ra_note_local(x, b, 0, x_ra_weight(d));
        x_ra_scan_expr(x, a, d);
        return;
    }
    if (k == 2) { x_ra_note_local(x, b, 1, 1); return; }
    if (k == 3) {
        x_ra_scan_expr(x, a, d);
        x_ra_scan_expr(x, b, d);
        return;
    }
    if (k == 4) {
        x_ra_scan_expr(x, a, d);
        if (c >= 0) { x_sk_push(x, 1, c, d); }
        if (b >= 0) { x_sk_push(x, 1, b, d); }
        return;
    }
    if (k == 5) {
        x_ra_scan_expr(x, a, d + 1);
        if (b >= 0) { x_sk_push(x, 1, b, d + 1); }
        return;
    }
    if (k == 6 || k == 7) { x_ra_scan_expr(x, a, d); return; }
    if (k == 8) {
        if (a >= 0) { x_sk_push(x, 1, a, d); }
        return;
    }
    if (k == 11) {
        if (a >= 0) { x_sk_push(x, 1, a, d); }
        x_ra_scan_expr(x, b, d + 1);
        if (c >= 0) { x_sk_push(x, 1, c, d + 1); }
        let body = (int)ast.stmt_d[sid];
        if (body >= 0) { x_sk_push(x, 1, body, d + 1); }
        return;
    }
    if (k == 12) {
        x_ra_scan_expr(x, a, d);
        if (b >= 0) { x_sk_push(x, 1, b, d); }
        return;
    }
    if (k == 13) {
        if (b == 0) { x_ra_scan_expr(x, a, d); }
    }
}

void x_ra_scan_body(struct X64* x, int fid) {
    let ast = x.ast;
    x.sk_len = 0;
    let first = (int)ast.fn_body_first[fid];
    if (first >= 0) { x_sk_push(x, 1, first, 0); }
    let steps = 0;
    while (steps < limit_stmts()) {
        steps = steps + 1;
        if (x.sk_len == 0) { return; }
        x.sk_len = x.sk_len - 1;
        let sid = (int)x.sk_a[x.sk_len];
        let d = (int)x.sk_b[x.sk_len];
        let nxt = (int)ast.stmt_next[sid];
        if (nxt >= 0) { x_sk_push(x, 1, nxt, d); }
        x_ra_scan_one_stmt(x, sid, d);
    }
    fail_steps("ra scan body", limit_stmts());
}

bool x_local_plain_scalar(struct X64* x, int lid) {
    if ((int)x.local_uses[lid] >= 999999999) { return false; }
    let sz = ast_type_size(x.ast, (int)x.ast.local_type[lid]);
    return sz == 1 || sz == 2 || sz == 4 || sz == 8;
}

bool x_ra_eligible(struct X64* x, int lid, int best_u) {
    if ((int)x.local_reg[lid] != 0) { return false; }
    if ((int)x.local_uses[lid] <= best_u) { return false; }
    return x_local_plain_scalar(x, lid);
}

int x_ra_pick_best(struct X64* x, int lstart, int llen) {
    let best = -1;
    let best_u = 1;
    let i = 0;
    let steps = 0;
    while (steps < limit_locals()) {
        steps = steps + 1;
        if (i >= llen) { return best; }
        let lid = lstart + i;
        if (x_ra_eligible(x, lid, best_u)) {
            best = lid;
            best_u = (int)x.local_uses[lid];
        }
        i = i + 1;
    }
    fail_steps("ra pick", limit_locals());
    return best;
}

int x_leaf_pool_cand(int target, int i) {
    if (target == 2 || target == 3) {
        if (i == 0) { return 9; }
        if (i == 1) { return 8; }
        return -1;
    }
    if (i == 0) { return 10; }
    if (i == 1) { return 9; }
    if (i == 2) { return 8; }
    if (i == 3) { return 6; }
    return -1;
}

bool x_reg_holds_param(int target, int reg, int plen) {
    let i = 0;
    let steps = 0;
    while (steps < limit_params()) {
        steps = steps + 1;
        if (i >= plen || i >= abi_reg_count(target)) { return false; }
        if (x_reg_arg(target, i) == reg) { return true; }
        i = i + 1;
    }
    fail_steps("ra param regs", limit_params());
    return false;
}

int x_leaf_pool_reg(int target, int plen, int nth) {
    let left = nth;
    let i = 0;
    let steps = 0;
    while (steps < limit_params()) {
        steps = steps + 1;
        if (x_leaf_pool_cand(target, i) < 0) { return -1; }
        let r = x_leaf_pool_cand(target, i);
        if (!x_reg_holds_param(target, r, plen)) {
            if (left == 0) { return r; }
            left = left - 1;
        }
        i = i + 1;
    }
    fail_steps("ra leaf pool", limit_params());
    return -1;
}

int x_leaf_pool_len(int target, int plen) {
    let n = 0;
    let steps = 0;
    while (steps < limit_params()) {
        steps = steps + 1;
        if (x_leaf_pool_reg(target, plen, n) < 0) { return n; }
        n = n + 1;
    }
    fail_steps("ra leaf pool len", limit_params());
    return n;
}

void x_ra_assign_slots(struct X64* x, int lstart, int llen, int plen, int max_slots) {
    let pool = 0;
    let slot = 0;
    let steps = 0;
    while (steps < max_slots) {
        steps = steps + 1;
        if (x_ra_pick_best(x, lstart, llen) < 0) { return; }
        let best = x_ra_pick_best(x, lstart, llen);
        let preg = x_leaf_pool_reg(x.target, plen, pool);
        if (x.ra_nonleaf == 0 && preg >= 0) {
            x.local_reg[best] = (u64)preg;
            pool = pool + 1;
        } else {
            if (slot >= 5) { return; }
            x.local_reg[best] = (u64)x_callee_reg(slot);
            x.used_callee_mask = x.used_callee_mask | (1 << slot);
            slot = slot + 1;
        }
    }
    fail_steps("ra assign", max_slots);
}

void x_regalloc_fn(struct X64* x, int fid) {
    let ast = x.ast;
    assert(x.inline_marked != 0);
    x.used_callee_mask = 0;
    x.ra_nonleaf = 0;
    if (x.trace_enabled != 0) { x.ra_nonleaf = 1; }
    let lstart = (int)ast.fn_local_start[fid];
    let llen = (int)ast.fn_local_len[fid];
    let i = 0;
    let steps = 0;
    while (steps < limit_locals()) {
        steps = steps + 1;
        if (i >= llen) {
            x_ra_scan_body(x, fid);
            if ((int)ast.fn_is_interrupt[fid] != 0) { return; }
            let plen = (int)ast.fn_param_len[fid];
            let pool_len = 0;
            if (x.ra_nonleaf == 0) { pool_len = x_leaf_pool_len(x.target, plen); }
            x_ra_assign_slots(x, lstart, llen, plen, pool_len + 5 + 1);
            return;
        }
        x.local_reg[lstart + i] = (u64)0;
        x.local_uses[lstart + i] = (u64)0;
        i = i + 1;
    }
    fail_steps("ra zero", limit_locals());
}
