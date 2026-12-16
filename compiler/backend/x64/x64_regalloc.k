int x_callee_reg(int slot) {
    if (slot == 0) { return 3; }
    if (slot == 1) { return 12; }
    if (slot == 2) { return 13; }
    if (slot == 3) { return 14; }
    return 15;
}

void x_ra_note_local(struct X64* x, int lid, int addr_taken) {
    if (lid < 0) { return; }
    if (addr_taken != 0) {
        x.local_uses[lid] = (u64)999999999;
        return;
    }
    if ((int)x.local_uses[lid] < 999999999) {
        x.local_uses[lid] = (u64)((int)x.local_uses[lid] + 1);
    }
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

void x_ra_visit_expr(struct X64* x, int id, int flag) {
    let ast = x.ast;
    let k = (int)ast.expr_kind[id];
    if (k == 5) {
        x_ra_note_local(x, (int)ast.expr_a[id], flag);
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
    if (k == 9) { x_ra_push_args(x, (int)ast.expr_a[id]); return; }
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

void x_ra_scan_expr(struct X64* x, int root) {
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
        x_ra_visit_expr(x, id, fl);
    }
    fail_steps("ra expr", limit_eval_stack());
}

void x_ra_scan_one_stmt(struct X64* x, int sid) {
    let ast = x.ast;
    let k = (int)ast.stmt_kind[sid];
    if (k == 1) {
        x_ra_note_local(x, (int)ast.stmt_b[sid], 0);
        x_ra_scan_expr(x, (int)ast.stmt_a[sid]);
        return;
    }
    if (k == 2) { x_ra_note_local(x, (int)ast.stmt_b[sid], 1); return; }
    if (k == 3) {
        x_ra_scan_expr(x, (int)ast.stmt_a[sid]);
        x_ra_scan_expr(x, (int)ast.stmt_b[sid]);
        return;
    }
    if (k == 4) {
        x_ra_scan_expr(x, (int)ast.stmt_a[sid]);
        if ((int)ast.stmt_c[sid] >= 0) { x_sk_push(x, 1, (int)ast.stmt_c[sid], 0); }
        if ((int)ast.stmt_b[sid] >= 0) { x_sk_push(x, 1, (int)ast.stmt_b[sid], 0); }
        return;
    }
    if (k == 5) {
        x_ra_scan_expr(x, (int)ast.stmt_a[sid]);
        if ((int)ast.stmt_b[sid] >= 0) { x_sk_push(x, 1, (int)ast.stmt_b[sid], 0); }
        return;
    }
    if (k == 6 || k == 7) { x_ra_scan_expr(x, (int)ast.stmt_a[sid]); return; }
    if (k == 8) {
        if ((int)ast.stmt_a[sid] >= 0) { x_sk_push(x, 1, (int)ast.stmt_a[sid], 0); }
        return;
    }
    if (k == 11) {
        if ((int)ast.stmt_a[sid] >= 0) { x_sk_push(x, 1, (int)ast.stmt_a[sid], 0); }
        x_ra_scan_expr(x, (int)ast.stmt_b[sid]);
        if ((int)ast.stmt_c[sid] >= 0) { x_sk_push(x, 1, (int)ast.stmt_c[sid], 0); }
        if ((int)ast.stmt_d[sid] >= 0) { x_sk_push(x, 1, (int)ast.stmt_d[sid], 0); }
        return;
    }
    if (k == 12) {
        x_ra_scan_expr(x, (int)ast.stmt_a[sid]);
        if ((int)ast.stmt_b[sid] >= 0) { x_sk_push(x, 1, (int)ast.stmt_b[sid], 0); }
        return;
    }
    if (k == 13) {
        if ((int)ast.stmt_b[sid] == 0) { x_ra_scan_expr(x, (int)ast.stmt_a[sid]); }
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
        let nxt = (int)ast.stmt_next[sid];
        if (nxt >= 0) { x_sk_push(x, 1, nxt, 0); }
        x_ra_scan_one_stmt(x, sid);
    }
    fail_steps("ra scan body", limit_stmts());
}

bool x_ra_eligible(struct X64* x, int lid, int best_u) {
    if ((int)x.local_reg[lid] != 0) { return false; }
    let u = (int)x.local_uses[lid];
    if (u <= best_u || u >= 999999999) { return false; }
    return ast_type_size(x.ast, (int)x.ast.local_type[lid]) == 8;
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

void x_ra_assign_slots(struct X64* x, int lstart, int llen, int max_slots) {
    let slot = 0;
    let steps = 0;
    while (steps < max_slots) {
        steps = steps + 1;
        if (slot >= 5) { return; }
        let best = x_ra_pick_best(x, lstart, llen);
        if (best < 0) { return; }
        x.local_reg[best] = (u64)x_callee_reg(slot);
        x.used_callee_mask = x.used_callee_mask | (1 << slot);
        slot = slot + 1;
    }
    fail_steps("ra assign", max_slots);
}

void x_regalloc_fn(struct X64* x, int fid) {
    let ast = x.ast;
    x.used_callee_mask = 0;
    let lstart = (int)ast.fn_local_start[fid];
    let llen = (int)ast.fn_local_len[fid];
    let i = 0;
    let steps = 0;
    while (steps < limit_locals()) {
        steps = steps + 1;
        if (i >= llen) {
            if ((int)ast.fn_is_interrupt[fid] != 0) { return; }
            x_ra_scan_body(x, fid);
            x_ra_assign_slots(x, lstart, llen, 6);
            return;
        }
        x.local_reg[lstart + i] = (u64)0;
        x.local_uses[lstart + i] = (u64)0;
        i = i + 1;
    }
    fail_steps("ra zero", limit_locals());
}
