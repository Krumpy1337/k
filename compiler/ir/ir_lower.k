void ir_wk_push(struct Ir* ir, int kind, int id) {
    if (ir.wk_len >= limit_eval_stack()) {
        fail_capacity("ir expr stack", limit_eval_stack());
    }
    ir.wk_kind[ir.wk_len] = (u64)kind;
    ir.wk_id[ir.wk_len] = (u64)id;
    ir.wk_len += 1;
}

void ir_sk_push(struct Ir* ir, int kind, int a, int b) {
    if (ir.sk_len >= limit_parse_stack()) {
        fail_capacity("ir stmt stack", limit_parse_stack());
    }
    ir.sk_kind[ir.sk_len] = (u64)kind;
    ir.sk_a[ir.sk_len] = (u64)a;
    ir.sk_b[ir.sk_len] = (u64)b;
    ir.sk_len += 1;
}

int ir_bin_op_from_tok(int tok_op) {
    if (tok_op == 22) { return IR_ADD; }
    if (tok_op == 23) { return IR_SUB; }
    if (tok_op == 24) { return IR_MUL; }
    if (tok_op == 25) { return IR_DIV; }
    if (tok_op == 50) { return IR_MOD; }
    if (tok_op == 33) { return IR_AND; }
    if (tok_op == 34) { return IR_OR; }
    if (tok_op == 35) { return IR_XOR; }
    if (tok_op == 37) { return IR_SHL; }
    if (tok_op == 38) { return IR_SHR; }
    return IR_CMP;
}

void ir_lower_push_args(struct Ir* ir, int first_arg) {
    let cur = first_arg;
    let steps = 0;
    while (steps < limit_args()) {
        steps += 1;
        if (cur < 0) { return; }
        ir_wk_push(ir, 1, (int)ir.ast.arg_expr[cur]);
        cur = (int)ir.ast.arg_next[cur];
    }
    fail_steps("ir call args", limit_args());
}

void ir_visit_expr(struct Ir* ir, int id) {
    let ast = ir.ast;
    let k = (int)ast.expr_kind[id];
    ir_wk_push(ir, 2, id);
    if (k == 6 && (int)ast.expr_a[id] == 3) {
        let cid = (int)ast.expr_b[id];
        if ((int)ast.expr_kind[cid] == 5) { return; }
    }
    if (k == 6 || k == 7) {
        ir_wk_push(ir, 1, (int)ast.expr_b[id]);
        return;
    }
    if (k == 8) {
        ir_wk_push(ir, 1, (int)ast.expr_c[id]);
        ir_wk_push(ir, 1, (int)ast.expr_b[id]);
        return;
    }
    if (k == 9) { ir_lower_push_args(ir, (int)ast.expr_a[id]); return; }
    if (k == 10) {
        ir_wk_push(ir, 1, (int)ast.expr_b[id]);
        ir_wk_push(ir, 1, (int)ast.expr_a[id]);
        return;
    }
    if (k == 11) {
        let bid = (int)ast.expr_a[id];
        if ((int)ast.expr_kind[bid] == 5 && ty_is_ptr((int)ast.expr_type[bid]) == false) { return; }
        ir_wk_push(ir, 1, bid);
    }
}

int ir_finish_unary_bin(struct Ir* ir, int id, int k, int ty) {
    let ast = ir.ast;
    if (k == 6) {
        let op = (int)ast.expr_a[id];
        let bv = (int)ir.expr_val[(int)ast.expr_b[id]];
        if (op == 1) { return ir_emit(ir, IR_NEG, ty, bv, 0, 0); }
        if (op == 2 || op == 5) { return ir_emit(ir, IR_NOT, ty, bv, 0, 0); }
        if (op == 3) {
            let cid = (int)ast.expr_b[id];
            if ((int)ast.expr_kind[cid] == 5) {
                return ir_emit(ir, IR_ADDR_LOCAL, ty, (int)ast.expr_a[cid], 0, 0);
            }
            return ir_emit(ir, IR_ADDR_LOCAL, ty, bv, 0, 0);
        }
        return ir_emit(ir, IR_LOAD_MEM, ty, bv, 0, 0);
    }
    if (k == 7) {
        return ir_emit(ir, IR_COPY, ty, (int)ir.expr_val[(int)ast.expr_b[id]], 0, 0);
    }
    let op = (int)ast.expr_a[id];
    let lv = (int)ir.expr_val[(int)ast.expr_b[id]];
    let rv = (int)ir.expr_val[(int)ast.expr_c[id]];
    let irop = ir_bin_op_from_tok(op);
    if (irop == IR_CMP) { return ir_emit(ir, IR_CMP, ty, lv, rv, op); }
    return ir_emit(ir, irop, ty, lv, rv, 0);
}

void ir_emit_call_args(struct Ir* ir, int first_arg) {
    let cur = first_arg;
    let idx = 0;
    let steps = 0;
    while (steps < limit_args()) {
        steps += 1;
        if (cur < 0) { return; }
        let av = (int)ir.expr_val[(int)ir.ast.arg_expr[cur]];
        let a = ir_emit(ir, IR_ARG, 0, idx, av, 0);
        assert(a >= 0);
        idx += 1;
        cur = (int)ir.ast.arg_next[cur];
    }
    fail_steps("ir emit call args", limit_args());
}

void ir_finish_expr(struct Ir* ir, int id) {
    let ast = ir.ast;
    let k = (int)ast.expr_kind[id];
    let ty = (int)ast.expr_type[id];
    if (k == 1 || k == 2 || k == 4) {
        ir.expr_val[id] = (u64)ir_emit(ir, IR_CONST, ty, (int)ast.expr_a[id], 0, 0);
        return;
    }
    if (k == 3) {
        ir.expr_val[id] = (u64)ir_emit(ir, IR_STR, ty, (int)ast.expr_tok[id], 0, 0);
        return;
    }
    if (k == 5) {
        ir.expr_val[id] = (u64)ir_emit(ir, IR_LOAD_LOCAL, ty, (int)ast.expr_a[id], 0, 0);
        return;
    }
    if (k == 13) {
        ir.expr_val[id] = (u64)ir_emit(ir, IR_ADDR_GLOBAL, ty, (int)ast.expr_a[id], 0, 0);
        return;
    }
    if (k == 6 || k == 7 || k == 8) {
        ir.expr_val[id] = (u64)ir_finish_unary_bin(ir, id, k, ty);
        return;
    }
    if (k == 9) {
        ir_emit_call_args(ir, (int)ast.expr_a[id]);
        ir.expr_val[id] = (u64)ir_emit(ir, IR_CALL, ty, (int)ast.expr_c[id], 0, 0);
        return;
    }
    if (k == 10) {
        let bv = (int)ir.expr_val[(int)ast.expr_a[id]];
        let iv = (int)ir.expr_val[(int)ast.expr_b[id]];
        let sz = ast_type_size(ast, ty);
        if (sz > 1) {
            let szc = ir_emit(ir, IR_CONST, ty_int(), sz, 0, 0);
            iv = ir_emit(ir, IR_MUL, ty_int(), iv, szc, 0);
        }
        let addr = ir_emit(ir, IR_ADD, ty_addr_of(ty), bv, iv, 0);
        ir.expr_val[id] = (u64)ir_emit(ir, IR_LOAD_MEM, ty, addr, 0, 0);
        return;
    }
    let bid = (int)ast.expr_a[id];
    let bv = (int)ir.expr_val[bid];
    if ((int)ast.expr_kind[bid] == 5 && ty_is_ptr((int)ast.expr_type[bid]) == false) {
        bv = ir_emit(ir, IR_ADDR_LOCAL, ty_addr_of(ty), (int)ast.expr_a[bid], 0, 0);
    }
    let off = ir_emit(ir, IR_CONST, ty_int(), (int)ast.expr_b[id], 0, 0);
    let addr = ir_emit(ir, IR_ADD, ty_addr_of(ty), bv, off, 0);
    ir.expr_val[id] = (u64)ir_emit(ir, IR_LOAD_MEM, ty, addr, 0, 0);
}

int ir_lower_expr(struct Ir* ir, int root) {
    if (root < 0) { return -1; }
    ir.wk_len = 0;
    ir_wk_push(ir, 1, root);
    let steps = 0;
    while (steps < limit_eval_stack()) {
        steps += 1;
        if (ir.wk_len == 0) { return (int)ir.expr_val[root]; }
        ir.wk_len -= 1;
        let kind = (int)ir.wk_kind[ir.wk_len];
        let id = (int)ir.wk_id[ir.wk_len];
        if (kind == 1) { ir_visit_expr(ir, id); }
        else { ir_finish_expr(ir, id); }
    }
    fail_steps("ir lower expr", limit_eval_stack());
    return -1;
}

int ir_lower_lvalue(struct Ir* ir, int lhs) {
    let ast = ir.ast;
    let k = (int)ast.expr_kind[lhs];
    let ty = (int)ast.expr_type[lhs];
    if (k == 6) {
        return ir_lower_expr(ir, (int)ast.expr_b[lhs]);
    }
    if (k == 10) {
        let bv = ir_lower_expr(ir, (int)ast.expr_a[lhs]);
        let iv = ir_lower_expr(ir, (int)ast.expr_b[lhs]);
        let sz = ast_type_size(ast, ty);
        if (sz > 1) {
            let szc = ir_emit(ir, IR_CONST, ty_int(), sz, 0, 0);
            iv = ir_emit(ir, IR_MUL, ty_int(), iv, szc, 0);
        }
        return ir_emit(ir, IR_ADD, ty_addr_of(ty), bv, iv, 0);
    }
    let bid = (int)ast.expr_a[lhs];
    let bv = -1;
    if ((int)ast.expr_kind[bid] == 5 && ty_is_ptr((int)ast.expr_type[bid]) == false) {
        bv = ir_emit(ir, IR_ADDR_LOCAL, ty_addr_of(ty), (int)ast.expr_a[bid], 0, 0);
    } else {
        bv = ir_lower_expr(ir, bid);
    }
    let off = ir_emit(ir, IR_CONST, ty_int(), (int)ast.expr_b[lhs], 0, 0);
    return ir_emit(ir, IR_ADD, ty_addr_of(ty), bv, off, 0);
}

int ir_lower_switch_cases(struct Ir* ir, int sv, int body, int b_end) {
    let ast = ir.ast;
    let cur = body;
    let b_def = -1;
    let steps = 0;
    while (steps < limit_stmts()) {
        steps += 1;
        if (cur < 0) {
            if (b_def >= 0) { return b_def; }
            return b_end;
        }
        if ((int)ast.stmt_kind[cur] == 13) {
            let bc = ir_new_blk(ir);
            ast.stmt_c[cur] = (u64)bc;
            if ((int)ast.stmt_b[cur] != 0) {
                b_def = bc;
            } else {
                let cv = ir_lower_expr(ir, (int)ast.stmt_a[cur]);
                let eq = ir_emit(ir, IR_CMP, ty_bool(), sv, cv, 27);
                let bn = ir_new_blk(ir);
                let br = ir_emit(ir, IR_BR, 0, eq, bc, bn);
                assert(br >= 0);
                ir.cur_blk = bn;
            }
        }
        cur = (int)ast.stmt_next[cur];
    }
    fail_steps("ir switch cases", limit_stmts());
    return b_end;
}

void ir_lower_if(struct Ir* ir, int sid) {
    let ast = ir.ast;
    let cv = ir_lower_expr(ir, (int)ast.stmt_a[sid]);
    let bt = ir_new_blk(ir);
    let bj = ir_new_blk(ir);
    let has_else = (int)ast.stmt_c[sid] >= 0;
    let bf = bj;
    if (has_else) { bf = ir_new_blk(ir); }
    let br = ir_emit(ir, IR_BR, 0, cv, bt, bf);
    assert(br >= 0);
    ir_sk_push(ir, 2, bj, 0);
    if (has_else) {
        ir_sk_push(ir, 3, bj, 0);
        ir_sk_push(ir, 1, (int)ast.stmt_c[sid], 0);
        ir_sk_push(ir, 2, bf, 0);
    }
    ir_sk_push(ir, 3, bj, 0);
    if ((int)ast.stmt_b[sid] >= 0) { ir_sk_push(ir, 1, (int)ast.stmt_b[sid], 0); }
    ir_sk_push(ir, 2, bt, 0);
}

void ir_lower_stmt_cf(struct Ir* ir, int sid, int k) {
    let ast = ir.ast;
    if (k == 4) { ir_lower_if(ir, sid); return; }
    if (k == 5) {
        let bh = ir_new_blk(ir);
        let bb = ir_new_blk(ir);
        let be = ir_new_blk(ir);
        let j1 = ir_emit(ir, IR_JMP, 0, bh, 0, 0);
        assert(j1 >= 0);
        ir.cur_blk = bh;
        let cv = ir_lower_expr(ir, (int)ast.stmt_a[sid]);
        let br = ir_emit(ir, IR_BR, 0, cv, bb, be);
        assert(br >= 0);
        ir_sk_push(ir, 2, be, 0);
        ir_sk_push(ir, 3, bh, 0);
        if ((int)ast.stmt_b[sid] >= 0) { ir_sk_push(ir, 1, (int)ast.stmt_b[sid], 0); }
        ir_sk_push(ir, 2, bb, 0);
        return;
    }
    if (k == 12) {
        let sv = ir_lower_expr(ir, (int)ast.stmt_a[sid]);
        let b_end = ir_new_blk(ir);
        let body = (int)ast.stmt_b[sid];
        let tgt = ir_lower_switch_cases(ir, sv, body, b_end);
        let j = ir_emit(ir, IR_JMP, 0, tgt, 0, 0);
        assert(j >= 0);
        ir_sk_push(ir, 2, b_end, 0);
        ir_sk_push(ir, 3, b_end, 0);
        if (body >= 0) { ir_sk_push(ir, 1, body, 0); }
        return;
    }
    if (k == 13 && (int)ast.stmt_c[sid] >= 0) {
        let j = ir_emit(ir, IR_JMP, 0, (int)ast.stmt_c[sid], 0, 0);
        assert(j >= 0);
        ir.cur_blk = (int)ast.stmt_c[sid];
        return;
    }
    if (k == 8 && (int)ast.stmt_a[sid] >= 0) {
        ir_sk_push(ir, 1, (int)ast.stmt_a[sid], 0);
    }
}

void ir_lower_stmt(struct Ir* ir, int sid) {
    let ast = ir.ast;
    let k = (int)ast.stmt_kind[sid];
    if (k == 1) {
        let v = ir_lower_expr(ir, (int)ast.stmt_a[sid]);
        let lid = (int)ast.stmt_b[sid];
        let s = ir_emit(ir, IR_STORE_LOCAL, (int)ast.local_type[lid], lid, v, 0);
        assert(s >= 0);
        return;
    }
    if (k == 3) {
        let rv = ir_lower_expr(ir, (int)ast.stmt_b[sid]);
        let lhs = (int)ast.stmt_a[sid];
        if ((int)ast.expr_kind[lhs] == 5) {
            let lid = (int)ast.expr_a[lhs];
            let s = ir_emit(ir, IR_STORE_LOCAL, (int)ast.local_type[lid], lid, rv, 0);
            assert(s >= 0);
            return;
        }
        let lv = ir_lower_lvalue(ir, lhs);
        let s = ir_emit(ir, IR_STORE_MEM, (int)ast.expr_type[lhs], lv, rv, 0);
        assert(s >= 0);
        return;
    }
    if (k == 6) {
        let v = ir_lower_expr(ir, (int)ast.stmt_a[sid]);
        let s = ir_emit(ir, IR_RET, 0, v, 0, 0);
        assert(s >= 0);
        return;
    }
    if (k == 7) {
        let v = ir_lower_expr(ir, (int)ast.stmt_a[sid]);
        assert(v >= -1);
        return;
    }
    ir_lower_stmt_cf(ir, sid, k);
}

void ir_step_stmt_stack(struct Ir* ir, int kind, int a) {
    if (kind == 2) {
        ir.cur_blk = a;
        return;
    }
    if (kind == 3) {
        let j = ir_emit(ir, IR_JMP, 0, a, 0, 0);
        assert(j >= 0);
        return;
    }
    let nxt = (int)ir.ast.stmt_next[a];
    if (nxt >= 0) { ir_sk_push(ir, 1, nxt, 0); }
    ir_lower_stmt(ir, a);
}

void ir_lower_fn(struct Ir* ir, int fid) {
    let ast = ir.ast;
    ir.fn_blk_start[fid] = (u64)ir.blk_len;
    ir.fn_inst_start[fid] = (u64)ir.inst_len;
    ir.cur_blk = ir_new_blk(ir);
    ir.sk_len = 0;
    let first = (int)ast.fn_body_first[fid];
    if (first >= 0) { ir_sk_push(ir, 1, first, 0); }
    let steps = 0;
    while (steps < limit_stmts()) {
        steps += 1;
        if (ir.sk_len == 0) {
            ir.fn_blk_len[fid] = (u64)(ir.blk_len - (int)ir.fn_blk_start[fid]);
            ir.fn_inst_len[fid] = (u64)(ir.inst_len - (int)ir.fn_inst_start[fid]);
            return;
        }
        ir.sk_len -= 1;
        let kind = (int)ir.sk_kind[ir.sk_len];
        let a = (int)ir.sk_a[ir.sk_len];
        ir_step_stmt_stack(ir, kind, a);
    }
    fail_steps("ir lower fn", limit_stmts());
}

void ir_lower_all(struct Ir* ir) {
    let i = 0;
    let steps = 0;
    while (steps < limit_functions()) {
        steps += 1;
        if (i >= ir.ast.fn_len) { return; }
        if ((int)ir.ast.fn_is_extern[i] == 0) {
            ir_lower_fn(ir, i);
        }
        i += 1;
    }
    fail_steps("ir lower all", limit_functions());
}
