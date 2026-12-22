void sema_wk_push(struct Sema* s, int kind, int id) {
    if (s.wk_len >= limit_eval_stack()) {
        fail_capacity("sema expr stack", limit_eval_stack());
    }
    s.wk_kind[s.wk_len] = (u64)kind;
    s.wk_id[s.wk_len] = (u64)id;
    s.wk_len = s.wk_len + 1;
}

void sema_push_call_args(struct Sema* s, int first_arg) {
    let cur = first_arg;
    let steps = 0;
    while (steps < limit_args()) {
        steps = steps + 1;
        if (cur < 0) {
            return;
        }
        sema_wk_push(s, 1, (int)s.ast.arg_expr[cur]);
        cur = (int)s.ast.arg_next[cur];
    }
    fail_steps("sema call args", limit_args());
}

void sema_visit_expr(struct Sema* s, int id) {
    let ast = s.ast;
    let k = (int)ast.expr_kind[id];
    sema_wk_push(s, 2, id);
    if (k == 6) {
        sema_wk_push(s, 1, (int)ast.expr_b[id]);
        return;
    }
    if (k == 7) {
        sema_wk_push(s, 1, (int)ast.expr_b[id]);
        return;
    }
    if (k == 8) {
        sema_wk_push(s, 1, (int)ast.expr_c[id]);
        sema_wk_push(s, 1, (int)ast.expr_b[id]);
        return;
    }
    if (k == 9) {
        sema_push_call_args(s, (int)ast.expr_a[id]);
        return;
    }
    if (k == 10) {
        sema_wk_push(s, 1, (int)ast.expr_b[id]);
        sema_wk_push(s, 1, (int)ast.expr_a[id]);
        return;
    }
    if (k == 11) {
        sema_wk_push(s, 1, (int)ast.expr_a[id]);
    }
}

void sema_fold_to_lit(struct Ast* ast, int id, int value) {
    ast.expr_kind[id] = (u64)1;
    ast.expr_a[id] = (u64)value;
    ast.expr_type[id] = (u64)ty_int();
}

bool sema_fold_defined(int op, int lv, int rv) {
    if (op == 25 || op == 50) {
        if (rv == 0) { return false; }
        return rv != -1 || lv != (int)((u64)1 << (u64)63);
    }
    if (op == 37 || op == 38) {
        return rv >= 0 && rv <= 63;
    }
    return true;
}

void sema_fold_bin_const(struct Ast* ast, int id, int op, int lv, int rv) {
    if (sema_fold_defined(op, lv, rv) == false) { return; }
    if (op == 22) { sema_fold_to_lit(ast, id, lv + rv); }
    if (op == 23) { sema_fold_to_lit(ast, id, lv - rv); }
    if (op == 24) { sema_fold_to_lit(ast, id, lv * rv); }
    if (op == 25) { sema_fold_to_lit(ast, id, lv / rv); }
    if (op == 50) { sema_fold_to_lit(ast, id, lv % rv); }
    if (op == 33) { sema_fold_to_lit(ast, id, lv & rv); }
    if (op == 34) { sema_fold_to_lit(ast, id, lv | rv); }
    if (op == 35) { sema_fold_to_lit(ast, id, lv ^ rv); }
    if (op == 37) { sema_fold_to_lit(ast, id, lv << rv); }
    if (op == 38) { sema_fold_to_lit(ast, id, lv >> rv); }
}

void sema_fold_expr(struct Ast* ast, int id) {
    let k = (int)ast.expr_kind[id];
    let op = (int)ast.expr_a[id];
    if (k == 6) {
        let bid = (int)ast.expr_b[id];
        if ((int)ast.expr_kind[bid] != 1) { return; }
        let v = (int)ast.expr_a[bid];
        if (op == 1) { sema_fold_to_lit(ast, id, 0 - v); }
        if (op == 2) { sema_fold_to_lit(ast, id, ~v); }
        return;
    }
    if (k != 8) { return; }
    let lid = (int)ast.expr_b[id];
    let rid = (int)ast.expr_c[id];
    if ((int)ast.expr_kind[lid] != 1) { return; }
    if ((int)ast.expr_kind[rid] != 1) { return; }
    sema_fold_bin_const(ast, id, op, (int)ast.expr_a[lid], (int)ast.expr_a[rid]);
}

void sema_finish_unary_or_bin(struct Sema* s, int id, int k) {
    let ast = s.ast;
    if (k == 6) {
        let op = (int)ast.expr_a[id];
        let bid = (int)ast.expr_b[id];
        let rty = (int)ast.expr_type[bid];
        sema_fold_expr(ast, id);
        if ((int)ast.expr_kind[id] == 1) {
            return;
        }
        if (op == 3) {
            ast.expr_type[id] = (u64)ty_addr_of(rty);
            return;
        }
        if (op == 4) {
            let dty = ty_deref(rty);
            if (dty == 0) {
                sema_error(s, (int)ast.expr_tok[id], "cannot dereference non-pointer");
                return;
            }
            ast.expr_type[id] = (u64)dty;
            return;
        }
        if (op == 5) {
            ast.expr_type[id] = (u64)ty_bool();
            return;
        }
        ast.expr_type[id] = (u64)rty;
        return;
    }
    if (k == 7) {
        ast.expr_type[id] = ast.expr_a[id];
        return;
    }
    let op = (int)ast.expr_a[id];
    let lty = (int)ast.expr_type[(int)ast.expr_b[id]];
    if (op >= 27) {
        if (op <= 32) {
            ast.expr_type[id] = (u64)ty_bool();
            return;
        }
    }
    if (op == 52) { ast.expr_type[id] = (u64)ty_bool(); return; }
    if (op == 53) { ast.expr_type[id] = (u64)ty_bool(); return; }
    ast.expr_type[id] = (u64)lty;
    sema_fold_expr(ast, id);
}

bool sema_in_pure_fn(struct Sema* s) {
    if (s.cur_fn < 0) { return false; }
    return (int)s.ast.fn_is_pure[s.cur_fn] != 0;
}

void sema_check_pure_assign(struct Sema* s, int lhs, int tok) {
    if (sema_in_pure_fn(s) == false) { return; }
    let ast = s.ast;
    let k = (int)ast.expr_kind[lhs];
    if (k == 5) { return; }
    if (k == 11 && (int)ast.expr_c[lhs] == 0) { return; }
    sema_error(s, tok, "pure function cannot mutate global or pointed-to memory");
}

void sema_check_call_const_args(struct Sema* s, int fid, int first_arg, int tok) {
    let ast = s.ast;
    let pstart = (int)ast.fn_param_start[fid];
    let plen = (int)ast.fn_param_len[fid];
    let cur = first_arg;
    let i = 0;
    let steps = 0;
    while (steps < limit_args()) {
        steps += 1;
        if (cur < 0 || i >= plen) { return; }
        let aty = (int)ast.expr_type[(int)ast.arg_expr[cur]];
        let pty = (int)ast.param_type[pstart + i];
        if (ty_is_ptr(pty) && ty_is_const(pty) == false && ty_is_const(aty)) {
            sema_error(s, tok, "cannot pass const pointer to non-const parameter");
            return;
        }
        cur = (int)ast.arg_next[cur];
        i += 1;
    }
    fail_steps("sema const args", limit_args());
}

bool sema_fn_is_rt_target(struct Ast* ast, struct Files* files, int fid) {
    if ((int)ast.fn_is_extern[fid] == 0) { return false; }
    return span_is_text(files, (int)ast.fn_file[fid], (int)ast.fn_start[fid], (int)ast.fn_end[fid], "k_rt_target");
}

void sema_check_rt_target_call(struct Sema* s, int id, int fid) {
    let ast = s.ast;
    if (sema_fn_is_rt_target(ast, s.files, fid) == false) { return; }
    if ((int)ast.fn_param_len[fid] == 0 && (int)ast.expr_b[id] == 0 && (int)ast.fn_ret[fid] == ty_int()) { return; }
    sema_error(s, (int)ast.expr_tok[id], "k_rt_target must be declared and called as int k_rt_target()");
}

void sema_finish_call_idx_field(struct Sema* s, int id, int k) {
    let ast = s.ast;
    let tok = (int)ast.expr_tok[id];
    if (k == 9) {
        let bid = sema_find_builtin(s, tok);
        if (bid < 0) {
            if (sema_in_pure_fn(s) && bid != -28) {
                sema_error(s, tok, "pure function cannot call impure intrinsic");
                return;
            }
            ast.expr_c[id] = (u64)bid;
            ast.expr_type[id] = (u64)sema_builtin_ret(bid);
            return;
        }
        let fid = sema_find_fn(s, tok);
        if (fid < 0) {
            sema_error(s, tok, "call to unknown function");
            return;
        }
        if (sema_in_pure_fn(s) && (int)ast.fn_is_pure[fid] == 0) {
            sema_error(s, tok, "pure function cannot call non-pure function");
            return;
        }
        sema_check_call_const_args(s, fid, (int)ast.expr_a[id], tok);
        sema_check_rt_target_call(s, id, fid);
        ast.expr_c[id] = (u64)fid;
        ast.expr_type[id] = ast.fn_ret[fid];
        return;
    }
    if (k == 10) {
        let bty = (int)ast.expr_type[(int)ast.expr_a[id]];
        let dty = ty_deref(bty);
        if (dty == 0) {
            sema_error(s, tok, "cannot index non-pointer");
            return;
        }
        ast.expr_type[id] = (u64)dty;
        return;
    }
    let bty = (int)ast.expr_type[(int)ast.expr_a[id]];
    let is_ptr = 0;
    if (ty_is_ptr(bty)) {
        is_ptr = 1;
        bty = ty_deref(bty);
    }
    if (ty_is_struct_base(bty) == false) {
        sema_error(s, tok, "field access on non-struct");
        return;
    }
    let fid = sema_find_field(s, ty_struct_id(bty), tok);
    if (fid < 0) {
        sema_error(s, tok, "unknown struct field");
        return;
    }
    ast.expr_b[id] = ast.field_offset[fid];
    ast.expr_c[id] = (u64)is_ptr;
    ast.expr_type[id] = ast.field_type[fid];
}

void sema_finish_ident(struct Sema* s, int id) {
    let ast = s.ast;
    let tok = (int)ast.expr_tok[id];
    if (s.cur_fn >= 0) {
        let lid = sema_find_local(s, tok);
        if (lid >= 0) {
            ast.expr_a[id] = (u64)lid;
            ast.expr_type[id] = ast.local_type[lid];
            return;
        }
    }
    let cid = sema_find_const(s, tok);
    if (cid >= s.const_done) {
        sema_error(s, tok, "forward reference to constant");
        return;
    }
    if (cid >= 0) {
        ast.expr_kind[id] = (u64)1;
        ast.expr_a[id] = ast.const_val[cid];
        ast.expr_type[id] = (u64)ty_int();
        return;
    }
    let gid = sema_find_global(s, tok);
    if (gid >= 0) {
        ast.expr_kind[id] = (u64)13;
        ast.expr_a[id] = (u64)gid;
        if ((int)ast.global_count[gid] > 1) {
            ast.expr_type[id] = (u64)ty_addr_of((int)ast.global_type[gid]);
        } else {
            ast.expr_type[id] = ast.global_type[gid];
        }
        return;
    }
    let fid = sema_find_fn(s, tok);
    if (fid >= 0) {
        if ((int)ast.fn_is_extern[fid] != 0) {
            sema_error(s, tok, "cannot take the address of extern function");
            return;
        }
        ast.expr_kind[id] = (u64)14;
        ast.expr_a[id] = (u64)fid;
        ast.expr_type[id] = (u64)ty_u64();
        return;
    }
    sema_error(s, tok, "unknown identifier");
}

void sema_finish_expr(struct Sema* s, int id) {
    let ast = s.ast;
    let k = (int)ast.expr_kind[id];
    if (k >= 13) { return; }
    if (k == 1) { ast.expr_type[id] = (u64)ty_int(); return; }
    if (k == 2) { ast.expr_type[id] = (u64)ty_char(); return; }
    if (k == 3) { ast.expr_type[id] = (u64)ty_addr_of(ty_char()); return; }
    if (k == 4) { ast.expr_type[id] = (u64)ty_bool(); return; }
    if (k == 12) {
        let sz = ast_type_size(ast, (int)ast.expr_a[id]);
        ast.expr_kind[id] = (u64)1;
        ast.expr_a[id] = (u64)sz;
        ast.expr_type[id] = (u64)ty_int();
        return;
    }
    if (k == 5) {
        sema_finish_ident(s, id);
        return;
    }
    if (k <= 8) {
        sema_finish_unary_or_bin(s, id, k);
        return;
    }
    sema_finish_call_idx_field(s, id, k);
}

int sema_check_expr(struct Sema* s, int root) {
    s.wk_len = 0;
    sema_wk_push(s, 1, root);
    let steps = 0;
    while (steps < limit_eval_stack()) {
        steps = steps + 1;
        if (s.had_error != 0) {
            return 0;
        }
        if (s.wk_len == 0) {
            return (int)s.ast.expr_type[root];
        }
        s.wk_len = s.wk_len - 1;
        let kind = (int)s.wk_kind[s.wk_len];
        let id = (int)s.wk_id[s.wk_len];
        if (kind == 1) {
            sema_visit_expr(s, id);
        } else {
            sema_finish_expr(s, id);
        }
    }
    fail_steps("sema expr", limit_eval_stack());
    return 0;
}

void sema_stk_push(struct Sema* s, int kind, int id, int scope) {
    if (s.stk_len >= limit_parse_stack()) {
        fail_capacity("sema stmt stack", limit_parse_stack());
    }
    s.stk_kind[s.stk_len] = (u64)kind;
    s.stk_id[s.stk_len] = (u64)id;
    s.stk_scope[s.stk_len] = (u64)scope;
    s.stk_len = s.stk_len + 1;
}

void sema_push_block(struct Sema* s, int first) {
    if (first >= 0) {
        sema_stk_push(s, 2, -1, s.scope_depth + 1);
        sema_stk_push(s, 1, first, s.scope_depth + 1);
    }
}

void sema_enter_breakable(struct Sema* s, int marker) {
    sema_stk_push(s, marker, -1, s.scope_depth);
    s.break_depth = s.break_depth + 1;
    if (marker == 4) {
        s.loop_depth = s.loop_depth + 1;
    }
}

void sema_check_jump(struct Sema* s, int sid, int k) {
    let tok = (int)s.ast.stmt_tok[sid];
    if (k == 9 && s.break_depth == 0) {
        sema_error(s, tok, "break outside a loop or switch");
    }
    if (k == 10 && s.loop_depth == 0) {
        sema_error(s, tok, "continue outside a loop");
    }
}

void sema_check_case_label(struct Sema* s, int ex) {
    let ct = sema_check_expr(s, ex);
    if (ct == 0) { return; }
    let ek = (int)s.ast.expr_kind[ex];
    if (ek != 1 && ek != 2 && ek != 4) {
        sema_error(s, (int)s.ast.expr_tok[ex], "case label is not a constant expression");
    }
}

void sema_check_for_switch(struct Sema* s, int sid, int k) {
    let ast = s.ast;
    if (k == 11) {
        let sc = s.scope_depth + 1;
        sema_stk_push(s, 2, -1, sc);
        sema_enter_breakable(s, 4);
        if ((int)ast.stmt_c[sid] >= 0) { sema_stk_push(s, 1, (int)ast.stmt_c[sid], sc); }
        if ((int)ast.stmt_d[sid] >= 0) { sema_stk_push(s, 1, (int)ast.stmt_d[sid], sc); }
        if ((int)ast.stmt_b[sid] >= 0) { sema_stk_push(s, 3, (int)ast.stmt_b[sid], sc); }
        if ((int)ast.stmt_a[sid] >= 0) { sema_stk_push(s, 1, (int)ast.stmt_a[sid], sc); }
        return;
    }
    if (k == 12) {
        let st = sema_check_expr(s, (int)ast.stmt_a[sid]);
        if (st == 0) { return; }
        sema_enter_breakable(s, 5);
        sema_push_block(s, (int)ast.stmt_b[sid]);
        return;
    }
    if (k == 13 && (int)ast.stmt_b[sid] == 0) {
        sema_check_case_label(s, (int)ast.stmt_a[sid]);
        return;
    }
    if (k == 14) {
        let re = (int)ast.stmt_a[sid];
        let st = sema_check_expr(s, (int)ast.expr_a[re]);
        let bt = sema_check_expr(s, (int)ast.expr_b[re]);
        if (st == 0 || bt == 0) { return; }
        if ((int)ast.stmt_c[sid] >= 0) { sema_push_block(s, (int)ast.stmt_c[sid]); }
        let sc = s.scope_depth + 1;
        sema_stk_push(s, 2, -1, sc);
        s.scope_depth = sc;
        let vtok = (int)ast.expr_tok[re];
        let lid = sema_add_local(s, (int)s.tokens.file[vtok], (int)s.tokens.start[vtok], (int)s.tokens.end[vtok], ty_with_const(ty_int()));
        ast.expr_c[re] = (u64)lid;
        sema_enter_breakable(s, 4);
        if ((int)ast.stmt_b[sid] >= 0) { sema_stk_push(s, 1, (int)ast.stmt_b[sid], sc); }
    }
}

void sema_check_stmt_cf(struct Sema* s, int sid, int k) {
    let ast = s.ast;
    if (k >= 11) {
        sema_check_for_switch(s, sid, k);
        return;
    }
    if (k == 4) {
        let ct = sema_check_expr(s, (int)ast.stmt_a[sid]);
        if (ct == 0) {
            return;
        }
        sema_push_block(s, (int)ast.stmt_c[sid]);
        sema_push_block(s, (int)ast.stmt_b[sid]);
        return;
    }
    if (k == 5) {
        let ct = sema_check_expr(s, (int)ast.stmt_a[sid]);
        if (ct == 0) {
            return;
        }
        sema_enter_breakable(s, 4);
        sema_push_block(s, (int)ast.stmt_b[sid]);
        return;
    }
    if (k == 6) {
        let ex = (int)ast.stmt_a[sid];
        if (ex >= 0) {
            let rt = sema_check_expr(s, ex);
            if (rt == 0) { return; }
        }
        return;
    }
    if (k == 7) {
        let et = sema_check_expr(s, (int)ast.stmt_a[sid]);
        if (et == 0) { return; }
        return;
    }
    if (k >= 9) {
        sema_check_jump(s, sid, k);
        return;
    }
    sema_push_block(s, (int)ast.stmt_a[sid]);
}

void sema_target_push_children(struct Sema* s, int id) {
    let ast = s.ast;
    let k = (int)ast.expr_kind[id];
    if (k == 6) { sema_wk_push(s, 1, (int)ast.expr_b[id]); }
    if (k == 7) { sema_wk_push(s, 1, (int)ast.expr_b[id]); }
    if (k == 8) {
        sema_wk_push(s, 1, (int)ast.expr_b[id]);
        sema_wk_push(s, 1, (int)ast.expr_c[id]);
    }
    if (k == 10) {
        sema_wk_push(s, 1, (int)ast.expr_a[id]);
        sema_wk_push(s, 1, (int)ast.expr_b[id]);
    }
    if (k == 11) { sema_wk_push(s, 1, (int)ast.expr_a[id]); }
}

void sema_check_compound_target(struct Sema* s, int lhs, int rhs) {
    let ast = s.ast;
    if ((int)ast.expr_kind[rhs] != 8) { return; }
    if ((int)ast.expr_b[rhs] != lhs) { return; }
    s.wk_len = 0;
    sema_wk_push(s, 1, lhs);
    let steps = 0;
    while (steps < limit_eval_stack()) {
        steps = steps + 1;
        if (s.wk_len == 0) {
            return;
        }
        s.wk_len = s.wk_len - 1;
        let id = (int)s.wk_id[s.wk_len];
        if ((int)ast.expr_kind[id] == 9) {
            sema_error(s, (int)ast.expr_tok[id], "compound assignment target must not contain calls");
            return;
        }
        sema_target_push_children(s, id);
    }
    fail_steps("sema compound target", limit_eval_stack());
}

bool sema_is_assignable(struct Sema* s, int id) {
    let ast = s.ast;
    let k = (int)ast.expr_kind[id];
    if (k == 13) { return (int)ast.global_count[(int)ast.expr_a[id]] == 1; }
    if (k == 5) { return ty_is_const((int)ast.local_type[(int)ast.expr_a[id]]) == false; }
    if (k == 6) { return (int)ast.expr_a[id] == 4 && ty_is_const((int)ast.expr_type[(int)ast.expr_b[id]]) == false; }
    if (k == 10) { return ty_is_const((int)ast.expr_type[(int)ast.expr_a[id]]) == false; }
    if (k == 11 && (int)ast.expr_c[id] != 0) { return ty_is_const((int)ast.expr_type[(int)ast.expr_a[id]]) == false; }
    return k == 11;
}

void sema_check_one_stmt(struct Sema* s, int sid) {
    let ast = s.ast;
    let k = (int)ast.stmt_kind[sid];
    if (k == 1) {
        let ty = sema_check_expr(s, (int)ast.stmt_a[sid]);
        let tok = (int)ast.stmt_tok[sid];
        let lid = sema_add_local(s, (int)s.tokens.file[tok], (int)s.tokens.start[tok], (int)s.tokens.end[tok], ty);
        ast.stmt_b[sid] = (u64)lid;
        return;
    }
    if (k == 2) {
        let ty = (int)ast.stmt_a[sid];
        let tok = (int)ast.stmt_tok[sid];
        let lid = sema_add_local(s, (int)s.tokens.file[tok], (int)s.tokens.start[tok], (int)s.tokens.end[tok], ty);
        ast.stmt_b[sid] = (u64)lid;
        return;
    }
    if (k == 3) {
        sema_check_compound_target(s, (int)ast.stmt_a[sid], (int)ast.stmt_b[sid]);
        let lt = sema_check_expr(s, (int)ast.stmt_a[sid]);
        if (lt == 0) {
            return;
        }
        if (!sema_is_assignable(s, (int)ast.stmt_a[sid])) {
            sema_error(s, (int)ast.stmt_tok[sid], "assignment target is not assignable");
            return;
        }
        sema_check_pure_assign(s, (int)ast.stmt_a[sid], (int)ast.stmt_tok[sid]);
        let rt = sema_check_expr(s, (int)ast.stmt_b[sid]);
        if (rt == 0) {
            return;
        }
        return;
    }
    sema_check_stmt_cf(s, sid, k);
}

void sema_bind_params(struct Sema* s, int fid) {
    let ast = s.ast;
    let pstart = (int)ast.fn_param_start[fid];
    let plen = (int)ast.fn_param_len[fid];
    let i = 0;
    let steps = 0;
    while (steps < limit_params()) {
        steps = steps + 1;
        if (i >= plen) {
            return;
        }
        let pid = pstart + i;
        let lid = sema_add_local(s, (int)ast.param_file[pid], (int)ast.param_start[pid], (int)ast.param_end[pid], (int)ast.param_type[pid]);
        ast.param_local[pid] = (u64)lid;
        i = i + 1;
    }
    fail_steps("sema params", limit_params());
}

void sema_step_stk(struct Sema* s, int kind, int sid, int sc) {
    if (kind >= 4) {
        s.break_depth = s.break_depth - 1;
        if (kind == 4) {
            s.loop_depth = s.loop_depth - 1;
        }
        return;
    }
    if (kind == 2) {
        sema_pop_scope(s, sc);
        s.scope_depth = sc - 1;
        return;
    }
    if (kind == 3) {
        s.scope_depth = sc;
        let ct = sema_check_expr(s, sid);
        if (ct == 0) { return; }
        return;
    }
    s.scope_depth = sc;
    let nxt = (int)s.ast.stmt_next[sid];
    if (nxt >= 0) {
        sema_stk_push(s, 1, nxt, sc);
    }
    sema_check_one_stmt(s, sid);
}

void sema_check_fn(struct Sema* s, int fid) {
    let ast = s.ast;
    s.cur_fn = fid;
    s.scope_depth = 0;
    s.frame_bytes = 0;
    s.loop_depth = 0;
    s.break_depth = 0;
    ast.fn_local_start[fid] = (u64)ast.local_len;
    sema_bind_params(s, fid);
    let first = (int)ast.fn_body_first[fid];
    s.stk_len = 0;
    if (first >= 0) {
        sema_stk_push(s, 1, first, 0);
    }
    let steps = 0;
    while (steps < limit_stmts()) {
        steps = steps + 1;
        if (s.had_error != 0) {
            return;
        }
        if (s.stk_len == 0) {
            ast.fn_local_len[fid] = (u64)(ast.local_len - (int)ast.fn_local_start[fid]);
            ast.fn_frame_size[fid] = (u64)align_up(s.frame_bytes, 16);
            return;
        }
        s.stk_len = s.stk_len - 1;
        let kind = (int)s.stk_kind[s.stk_len];
        let sid = (int)s.stk_id[s.stk_len];
        let sc = (int)s.stk_scope[s.stk_len];
        sema_step_stk(s, kind, sid, sc);
    }
    fail_steps("sema fn", limit_stmts());
}

int sema_const_value(struct Sema* s, int cid) {
    let ast = s.ast;
    let init = (int)ast.const_init[cid];
    if (init < 0) {
        return (int)ast.const_val[cid - 1] + 1;
    }
    let ty = sema_check_expr(s, init);
    if (ty == 0 || (int)ast.expr_kind[init] != 1) {
        sema_error(s, (int)ast.expr_tok[init], "constant initializer is not a constant expression");
        return 0;
    }
    return (int)ast.expr_a[init];
}

void sema_resolve_consts(struct Sema* s) {
    let ast = s.ast;
    let steps = 0;
    while (steps < limit_consts()) {
        steps = steps + 1;
        if (s.const_done >= ast.const_len) {
            return;
        }
        let cid = s.const_done;
        let ctok = (int)ast.const_tok[cid];
        if (sema_find_const(s, ctok) != cid) {
            sema_error(s, ctok, "duplicate constant");
            return;
        }
        ast.const_val[cid] = (u64)sema_const_value(s, cid);
        if (s.had_error != 0) {
            return;
        }
        s.const_done = cid + 1;
    }
    fail_steps("sema consts", limit_consts());
}

void sema_check_all(struct Sema* s) {
    sema_build_sym_tables(s);
    sema_layout_structs(s);
    if (s.had_error != 0) {
        return;
    }
    sema_layout_globals(s);
    sema_resolve_consts(s);
    if (s.had_error != 0) {
        return;
    }
    let ast = s.ast;
    let i = 0;
    let steps = 0;
    while (steps < limit_functions()) {
        steps = steps + 1;
        if (i >= ast.fn_len) {
            return;
        }
        if (s.had_error != 0) {
            return;
        }
        if ((int)ast.fn_is_extern[i] == 0) {
            sema_check_fn(s, i);
        }
        i = i + 1;
    }
    fail_steps("sema all", limit_functions());
}
