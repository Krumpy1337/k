void ir_wk_push(struct Ir* ir, int kind, int id, int flag) {
    if (ir.wk_len >= limit_eval_stack()) {
        fail_capacity("ir expr stack", limit_eval_stack());
    }
    ir.wk_kind[ir.wk_len] = (u64)kind;
    ir.wk_id[ir.wk_len] = (u64)id;
    ir.wk_flag[ir.wk_len] = (u64)flag;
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

bool ir_blk_is_term(struct Ir* ir, int bid) {
    if (bid < 0) { return false; }
    let last = (int)ir.blk_last[bid];
    if (last < 0) { return false; }
    let op = (int)ir.inst_op[last];
    return op == IR_RET || op == IR_JMP || op == IR_BR;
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

void ir_wk_reverse_ids(struct Ir* ir, int from_i) {
    let lo = from_i;
    let hi = ir.wk_len - 1;
    let steps = 0;
    while (steps < limit_args()) {
        steps += 1;
        if (lo >= hi) { return; }
        let t = ir.wk_id[lo];
        ir.wk_id[lo] = ir.wk_id[hi];
        ir.wk_id[hi] = t;
        lo += 1;
        hi -= 1;
    }
    fail_steps("ir reverse args", limit_args());
}

void ir_lower_push_args(struct Ir* ir, int first_arg) {
    let base = ir.wk_len;
    let cur = first_arg;
    let steps = 0;
    while (steps < limit_args()) {
        steps += 1;
        if (cur < 0) { ir_wk_reverse_ids(ir, base); return; }
        ir_wk_push(ir, 1, (int)ir.ast.arg_expr[cur], 0);
        cur = (int)ir.ast.arg_next[cur];
    }
    fail_steps("ir call args", limit_args());
}

void ir_visit_sc_binop(struct Ir* ir, int id) {
    let ast = ir.ast;
    let b_rhs = ir_new_blk(ir);
    let b_end = ir_new_blk(ir);
    ir.blk_succ0[b_rhs] = (u64)b_end;
    ir_wk_push(ir, 4, id, b_end);
    ir_wk_push(ir, 5, id, b_end);
    ir_wk_push(ir, 1, (int)ast.expr_c[id], 0);
    ir_wk_push(ir, 3, id, b_rhs);
    ir_wk_push(ir, 1, (int)ast.expr_b[id], 0);
}

void ir_visit_expr(struct Ir* ir, int id, int flag) {
    let ast = ir.ast;
    let k = (int)ast.expr_kind[id];
    if (k == 8 && ((int)ast.expr_a[id] == 52 || (int)ast.expr_a[id] == 53)) {
        ir_visit_sc_binop(ir, id);
        return;
    }
    ir_wk_push(ir, 2, id, flag);
    if (k == 6 && (int)ast.expr_a[id] == 3) {
        ir_wk_push(ir, 1, (int)ast.expr_b[id], 1);
        return;
    }
    if (k == 6 || k == 7) { ir_wk_push(ir, 1, (int)ast.expr_b[id], 0); return; }
    if (k == 8) {
        ir_wk_push(ir, 1, (int)ast.expr_c[id], 0);
        ir_wk_push(ir, 1, (int)ast.expr_b[id], 0);
        return;
    }
    if (k == 9) { ir_lower_push_args(ir, (int)ast.expr_a[id]); return; }
    if (k == 10) {
        ir_wk_push(ir, 1, (int)ast.expr_b[id], 0);
        ir_wk_push(ir, 1, (int)ast.expr_a[id], 0);
        return;
    }
    if (k == 11) {
        let bf = 0;
        if ((int)ast.expr_c[id] == 0) { bf = 1; }
        ir_wk_push(ir, 1, (int)ast.expr_a[id], bf);
    }
}

int ir_emit_load(struct Ir* ir, int ty, int addr, bool is_vol) {
    if (is_vol) {
        return ir_emit_io(ir, IR_LOAD_VOL, ty, addr, 0, 0, false);
    }
    let id = ir_emit(ir, IR_LOAD_MEM, ty, addr, 0, 0);
    ir.inst_mem[id] = (u32)ir.cur_mem;
    return id;
}

int ir_emit_store(struct Ir* ir, int ty, int addr, int val, bool is_vol) {
    if (is_vol) {
        return ir_emit_io(ir, IR_STORE_VOL, ty, addr, val, 0, true);
    }
    let id = ir_emit(ir, IR_STORE_MEM, ty, addr, val, 0);
    ir.cur_mem += 1;
    ir.inst_mem[id] = (u32)ir.cur_mem;
    return id;
}

int ir_cmp_flags(int tok_op, int lty) {
    let f = tok_op;
    if (ty_is_signed(lty)) { f = f | 256; }
    if (ty_is_float(lty)) { f = f | 512; }
    return f;
}

int ir_finish_unary_bin(struct Ir* ir, int id, int k, int ty, int flag) {
    let ast = ir.ast;
    let bid = (int)ast.expr_b[id];
    let bv = (int)ir.expr_val[bid];
    if (k == 6) {
        let op = (int)ast.expr_a[id];
        if (op == 1) { return ir_emit(ir, IR_NEG, ty, bv, 0, 0); }
        if (op == 2) { return ir_emit(ir, IR_NOT, ty, bv, 0, 0); }
        if (op == 5) { return ir_emit(ir, IR_LNOT, ty_bool(), bv, 0, 0); }
        if (op == 3) { return bv; }
        if (flag != 0) { return bv; }
        return ir_emit_load(ir, ty, bv, ty_is_volatile((int)ast.expr_type[bid]));
    }
    if (k == 7) {
        return ir_emit(ir, IR_CAST, ty, bv, (int)ast.expr_type[bid], 0);
    }
    let op = (int)ast.expr_a[id];
    let lv = bv;
    let rv = (int)ir.expr_val[(int)ast.expr_c[id]];
    let irop = ir_bin_op_from_tok(op);
    if (irop == IR_CMP) {
        return ir_emit(ir, IR_CMP, ty_bool(), lv, rv, ir_cmp_flags(op, (int)ast.expr_type[bid]));
    }
    return ir_emit(ir, irop, ty, lv, rv, 0);
}

void ir_emit_call_args(struct Ir* ir, int first_arg, int skip_first) {
    let cur = first_arg;
    if (skip_first != 0 && cur >= 0) { cur = (int)ir.ast.arg_next[cur]; }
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

int ir_finish_builtin(struct Ir* ir, int id, int ty, int bid, int argc) {
    let ast = ir.ast;
    let first = (int)ast.expr_a[id];
    if (bid == -35) {
        let fptr = (int)ir.expr_val[(int)ast.arg_expr[first]];
        ir_emit_call_args(ir, first, 1);
        return ir_emit_io(ir, IR_CALL_IND, ty, fptr, argc - 1, 0, true);
    }
    if (bid <= -45 && bid >= -48) {
        let addr = (int)ir.expr_val[(int)ast.arg_expr[first]];
        return ir_emit_io(ir, IR_LOAD_VOL, ty, addr, 0, 0, false);
    }
    if (bid <= -49 && bid >= -52) {
        let addr = (int)ir.expr_val[(int)ast.arg_expr[first]];
        let varg = (int)ast.arg_next[first];
        let val = (int)ir.expr_val[(int)ast.arg_expr[varg]];
        let vty = ty_u64();
        if (bid == -49) { vty = ty_u8(); }
        if (bid == -50) { vty = ty_u16(); }
        if (bid == -51) { vty = ty_u32(); }
        return ir_emit_io(ir, IR_STORE_VOL, vty, addr, val, 0, true);
    }
    ir_emit_call_args(ir, first, 0);
    if (bid == -10) { return ir_emit_io(ir, IR_CALL, ty, -10, (int)ast.arg_expr[first], 0, false); }
    if (bid == -28) { return ir_emit_io(ir, IR_CALL, ty, -28, (int)ast.expr_tok[id], 0, false); }
    return ir_emit_io(ir, IR_INTRINSIC, ty, bid, argc, 0, true);
}

int ir_finish_call(struct Ir* ir, int id, int ty) {
    let ast = ir.ast;
    let callee = (int)ast.expr_c[id];
    let argc = (int)ast.expr_b[id];
    if (callee < 0) {
        return ir_finish_builtin(ir, id, ty, callee, argc);
    }
    if (sema_fn_is_rt_target(ast, ir.files, callee)) { return ir_emit(ir, IR_CONST, ty, ir.target, 0, 0); }
    ir_emit_call_args(ir, (int)ast.expr_a[id], 0);
    if ((int)ast.fn_is_pure[callee] != 0) {
        return ir_emit(ir, IR_CALL, ty, callee, argc, 0);
    }
    return ir_emit_io(ir, IR_CALL, ty, callee, argc, 0, true);
}

void ir_finish_idx_field(struct Ir* ir, int id, int k, int ty, int flag) {
    let ast = ir.ast;
    if (k == 10) {
        let base_e = (int)ast.expr_a[id];
        let bv = (int)ir.expr_val[base_e];
        let iv = (int)ir.expr_val[(int)ast.expr_b[id]];
        let sz = ast_type_size(ast, ty);
        if (sz > 1) {
            let szc = ir_emit(ir, IR_CONST, ty_int(), sz, 0, 0);
            iv = ir_emit(ir, IR_MUL, ty_int(), iv, szc, 0);
        }
        let addr = ir_emit(ir, IR_ADD, ty_addr_of(ty), bv, iv, 0);
        if (flag != 0) { ir.expr_val[id] = (u64)addr; return; }
        ir.expr_val[id] = (u64)ir_emit_load(ir, ty, addr, ty_is_volatile((int)ast.expr_type[base_e]));
        return;
    }
    let bid = (int)ast.expr_a[id];
    let addr = (int)ir.expr_val[bid];
    let foff = (int)ast.expr_b[id];
    if (foff != 0) {
        let off = ir_emit(ir, IR_CONST, ty_int(), foff, 0, 0);
        addr = ir_emit(ir, IR_ADD, ty_addr_of(ty), addr, off, 0);
    }
    if (flag != 0) { ir.expr_val[id] = (u64)addr; return; }
    ir.expr_val[id] = (u64)ir_emit_load(ir, ty, addr, ty_is_volatile((int)ast.expr_type[bid]));
}

void ir_finish_expr(struct Ir* ir, int id, int flag) {
    let ast = ir.ast;
    let k = (int)ast.expr_kind[id];
    let ty = (int)ast.expr_type[id];
    if (k == 1 || k == 2 || k == 4) { ir.expr_val[id] = (u64)ir_emit(ir, IR_CONST, ty, (int)ast.expr_a[id], 0, 0); return; }
    if (k == 3) { ir.expr_val[id] = (u64)ir_emit(ir, IR_STR, ty, (int)ast.expr_tok[id], 0, 0); return; }
    if (k == 5) {
        if (flag != 0) { ir.expr_val[id] = (u64)ir_emit(ir, IR_ADDR_LOCAL, ty_addr_of(ty), (int)ast.expr_a[id], 0, 0); return; }
        ir.expr_val[id] = (u64)ir_emit(ir, IR_LOAD_LOCAL, ty, (int)ast.expr_a[id], 0, 0);
        return;
    }
    if (k == 13) {
        let gid = (int)ast.expr_a[id];
        let gty = (int)ast.global_type[gid];
        let ga = ir_emit(ir, IR_ADDR_GLOBAL, ty_addr_of(gty), gid, 0, 0);
        if (flag == 0 && (int)ast.global_count[gid] == 1 && ty_is_struct_base(gty) == false) {
            ir.expr_val[id] = (u64)ir_emit_load(ir, gty, ga, ty_is_volatile(gty));
            return;
        }
        ir.expr_val[id] = (u64)ga;
        return;
    }
    if (k == 14) { ir.expr_val[id] = (u64)ir_emit(ir, IR_ADDR_FN, ty_u64(), (int)ast.expr_a[id], 0, 0); return; }
    if (k == 6 || k == 7 || k == 8) { ir.expr_val[id] = (u64)ir_finish_unary_bin(ir, id, k, ty, flag); return; }
    if (k == 9) { ir.expr_val[id] = (u64)ir_finish_call(ir, id, ty); return; }
    ir_finish_idx_field(ir, id, k, ty, flag);
}

void ir_step_sc_expr(struct Ir* ir, int kind, int id, int flag) {
    let op = (int)ir.ast.expr_a[id];
    if (kind == 3) {
        let lv = (int)ir.expr_val[(int)ir.ast.expr_b[id]];
        let b_end = (int)ir.blk_succ0[flag];
        let cval = 0;
        if (op == 53) { cval = 1; }
        let cv = ir_emit(ir, IR_CONST, ty_bool(), cval, 0, 0);
        let ba = ir_emit(ir, IR_BLK_ARG, ty_bool(), b_end, cv, 0);
        assert(ba >= 0);
        if (op == 52) { let br = ir_emit(ir, IR_BR, 0, lv, flag, b_end); assert(br >= 0); }
        else { let br = ir_emit(ir, IR_BR, 0, lv, b_end, flag); assert(br >= 0); }
        ir.cur_blk = flag;
        return;
    }
    if (kind == 5) {
        let rv = (int)ir.expr_val[(int)ir.ast.expr_c[id]];
        let c0 = ir_emit(ir, IR_CONST, ty_bool(), 0, 0, 0);
        let rb = ir_emit(ir, IR_CMP, ty_bool(), rv, c0, 28);
        let ba = ir_emit(ir, IR_BLK_ARG, ty_bool(), flag, rb, 0);
        let j = ir_emit(ir, IR_JMP, 0, flag, 0, 0);
        assert(ba >= 0 && j >= 0);
        return;
    }
    ir.cur_blk = flag;
    ir.expr_val[id] = (u64)ir_emit(ir, IR_BLK_PARAM, ty_bool(), flag, 0, 0);
}

int ir_lower_expr_mode(struct Ir* ir, int root, int want_addr) {
    if (root < 0) { return -1; }
    ir.wk_len = 0;
    ir_wk_push(ir, 1, root, want_addr);
    let steps = 0;
    while (steps < limit_eval_stack()) {
        steps += 1;
        if (ir.wk_len == 0) { return (int)ir.expr_val[root]; }
        ir.wk_len -= 1;
        let kind = (int)ir.wk_kind[ir.wk_len];
        let id = (int)ir.wk_id[ir.wk_len];
        let flag = (int)ir.wk_flag[ir.wk_len];
        if (kind == 1) { ir_visit_expr(ir, id, flag); }
        else if (kind == 2) { ir_finish_expr(ir, id, flag); }
        else { ir_step_sc_expr(ir, kind, id, flag); }
    }
    fail_steps("ir lower expr", limit_eval_stack());
    return -1;
}

int ir_lower_expr(struct Ir* ir, int root) {
    return ir_lower_expr_mode(ir, root, 0);
}

int ir_narrow_local(struct Ir* ir, int lid, int v, int src_ty) {
    let lty = (int)ir.ast.local_type[lid];
    if (ty_is_struct_base(lty) || ast_type_size(ir.ast, lty) >= 8) { return v; }
    let from_call = (int)ir.inst_op[v] == IR_CALL || (int)ir.inst_op[v] == IR_CALL_IND;
    if (ty_base(lty) == 9 && ty_base(src_ty) == 9 && !from_call) { return v; }
    return ir_emit(ir, IR_CAST, ir_storage_ty(lty), v, ty_int(), 0);
}

int ir_lower_switch_cases(struct Ir* ir, int sv, int sty, int body, int b_end) {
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
                let eq = ir_emit(ir, IR_CMP, ty_bool(), sv, cv, ir_cmp_flags(27, sty));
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

void ir_lower_simple_stmt(struct Ir* ir, int sid) {
    let ast = ir.ast;
    let k = (int)ast.stmt_kind[sid];
    if (k == 1) {
        let ex = (int)ast.stmt_a[sid];
        let v = ir_lower_expr(ir, ex);
        let lid = (int)ast.stmt_b[sid];
        v = ir_narrow_local(ir, lid, v, (int)ast.expr_type[ex]);
        let s = ir_emit(ir, IR_STORE_LOCAL, (int)ast.local_type[lid], lid, v, 0);
        assert(s >= 0);
        return;
    }
    if (k == 3) {
        let rhs = (int)ast.stmt_b[sid];
        let lhs = (int)ast.stmt_a[sid];
        if ((int)ast.expr_kind[lhs] == 5) {
            let lid = (int)ast.expr_a[lhs];
            let rv = ir_narrow_local(ir, lid, ir_lower_expr(ir, rhs), (int)ast.expr_type[rhs]);
            let s = ir_emit(ir, IR_STORE_LOCAL, (int)ast.local_type[lid], lid, rv, 0);
            assert(s >= 0);
            return;
        }
        let lv = ir_lower_expr_mode(ir, lhs, 1);
        let rv = ir_lower_expr(ir, rhs);
        let s = ir_emit_store(ir, (int)ast.expr_type[lhs], lv, rv, ty_is_volatile((int)ast.expr_type[lhs]));
        assert(s >= 0);
        return;
    }
    if (k == 7) { let v = ir_lower_expr(ir, (int)ast.stmt_a[sid]); assert(v >= -1); }
}

void ir_lower_for(struct Ir* ir, int sid) {
    let ast = ir.ast;
    let init_s = (int)ast.stmt_a[sid];
    if (init_s >= 0) { ir_lower_simple_stmt(ir, init_s); }
    let bh = ir_new_blk(ir);
    let bb = ir_new_blk(ir);
    let bs = ir_new_blk(ir);
    let be = ir_new_blk(ir);
    let j1 = ir_emit(ir, IR_JMP, 0, bh, 0, 0);
    assert(j1 >= 0);
    ir.cur_blk = bh;
    if ((int)ast.stmt_b[sid] >= 0) {
        let cv = ir_lower_expr(ir, (int)ast.stmt_b[sid]);
        let br = ir_emit(ir, IR_BR, 0, cv, bb, be);
        assert(br >= 0);
    } else {
        let j2 = ir_emit(ir, IR_JMP, 0, bb, 0, 0);
        assert(j2 >= 0);
    }
    ir_sk_push(ir, 4, ir.loop_cont_blk, ir.loop_end_blk);
    ir.loop_cont_blk = bs;
    ir.loop_end_blk = be;
    ir_sk_push(ir, 2, be, 0);
    ir_sk_push(ir, 3, bh, 0);
    if ((int)ast.stmt_c[sid] >= 0) { ir_sk_push(ir, 1, (int)ast.stmt_c[sid], 0); }
    ir_sk_push(ir, 2, bs, 0);
    ir_sk_push(ir, 3, bs, 0);
    if ((int)ast.stmt_d[sid] >= 0) { ir_sk_push(ir, 1, (int)ast.stmt_d[sid], 0); }
    ir_sk_push(ir, 2, bb, 0);
}

void ir_lower_for_range(struct Ir* ir, int sid) {
    let ast = ir.ast;
    let re = (int)ast.stmt_a[sid];
    let vs = ir_lower_expr(ir, (int)ast.expr_a[re]);
    let vb = ir_lower_expr(ir, (int)ast.expr_b[re]);
    let lid = (int)ast.expr_c[re];
    let st = ir_emit(ir, IR_STORE_LOCAL, ty_int(), lid, vs, 0);
    let bh = ir_new_blk(ir);
    let bb = ir_new_blk(ir);
    let bs = ir_new_blk(ir);
    let be = ir_new_blk(ir);
    let has_else = (int)ast.stmt_c[sid] >= 0;
    let bf = be;
    if (has_else) { bf = ir_new_blk(ir); }
    let j1 = ir_emit(ir, IR_JMP, 0, bh, 0, 0);
    ir.cur_blk = bh;
    let vi = ir_emit(ir, IR_LOAD_LOCAL, ty_int(), lid, 0, 0);
    let cv = ir_emit(ir, IR_CMP, ty_bool(), vi, vb, ir_cmp_flags(29, ty_int()));
    let br = ir_emit(ir, IR_BR, 0, cv, bb, bf);
    assert(st >= 0 && j1 >= 0 && br >= 0);
    ir_sk_push(ir, 4, ir.loop_cont_blk, ir.loop_end_blk);
    ir.loop_cont_blk = bs;
    ir.loop_end_blk = be;
    ir_sk_push(ir, 2, be, 0);
    if (has_else) {
        ir_sk_push(ir, 3, be, 0);
        ir_sk_push(ir, 1, (int)ast.stmt_c[sid], 0);
        ir_sk_push(ir, 2, bf, 0);
    }
    ir_sk_push(ir, 5, lid, bh);
    ir_sk_push(ir, 2, bs, 0);
    ir_sk_push(ir, 3, bs, 0);
    if ((int)ast.stmt_b[sid] >= 0) { ir_sk_push(ir, 1, (int)ast.stmt_b[sid], 0); }
    ir_sk_push(ir, 2, bb, 0);
}

void ir_lower_stmt_cf(struct Ir* ir, int sid, int k) {
    let ast = ir.ast;
    if (k == 4) { ir_lower_if(ir, sid); return; }
    if (k == 11) { ir_lower_for(ir, sid); return; }
    if (k == 14) { ir_lower_for_range(ir, sid); return; }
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
        ir_sk_push(ir, 4, ir.loop_cont_blk, ir.loop_end_blk);
        ir.loop_cont_blk = bh;
        ir.loop_end_blk = be;
        ir_sk_push(ir, 2, be, 0);
        ir_sk_push(ir, 3, bh, 0);
        if ((int)ast.stmt_b[sid] >= 0) { ir_sk_push(ir, 1, (int)ast.stmt_b[sid], 0); }
        ir_sk_push(ir, 2, bb, 0);
        return;
    }
    if (k == 12) {
        let se = (int)ast.stmt_a[sid];
        let sv = ir_lower_expr(ir, se);
        let b_end = ir_new_blk(ir);
        let body = (int)ast.stmt_b[sid];
        let tgt = ir_lower_switch_cases(ir, sv, (int)ast.expr_type[se], body, b_end);
        let j = ir_emit(ir, IR_JMP, 0, tgt, 0, 0);
        assert(j >= 0);
        ir_sk_push(ir, 4, ir.loop_cont_blk, ir.loop_end_blk);
        ir.loop_end_blk = b_end;
        ir_sk_push(ir, 2, b_end, 0);
        ir_sk_push(ir, 3, b_end, 0);
        if (body >= 0) { ir_sk_push(ir, 1, body, 0); }
        return;
    }
    if (k == 13 && (int)ast.stmt_c[sid] >= 0) {
        if (ir_blk_is_term(ir, ir.cur_blk) == false) {
            let j = ir_emit(ir, IR_JMP, 0, (int)ast.stmt_c[sid], 0, 0);
            assert(j >= 0);
        }
        ir.cur_blk = (int)ast.stmt_c[sid];
        return;
    }
    if (k == 8 && (int)ast.stmt_a[sid] >= 0) { ir_sk_push(ir, 1, (int)ast.stmt_a[sid], 0); }
}

void ir_lower_stmt(struct Ir* ir, int sid) {
    let ast = ir.ast;
    let k = (int)ast.stmt_kind[sid];
    if (k == 1) {
        let ex = (int)ast.stmt_a[sid];
        let v = ir_lower_expr(ir, ex);
        let lid = (int)ast.stmt_b[sid];
        v = ir_narrow_local(ir, lid, v, (int)ast.expr_type[ex]);
        let s = ir_emit(ir, IR_STORE_LOCAL, (int)ast.local_type[lid], lid, v, 0);
        assert(s >= 0);
        return;
    }
    if (k == 2) { return; }
    if (k == 3) {
        let rhs = (int)ast.stmt_b[sid];
        let lhs = (int)ast.stmt_a[sid];
        if ((int)ast.expr_kind[lhs] == 5) {
            let lid = (int)ast.expr_a[lhs];
            let rv = ir_narrow_local(ir, lid, ir_lower_expr(ir, rhs), (int)ast.expr_type[rhs]);
            let s = ir_emit(ir, IR_STORE_LOCAL, (int)ast.local_type[lid], lid, rv, 0);
            assert(s >= 0);
            return;
        }
        let lv = ir_lower_expr_mode(ir, lhs, 1);
        let rv = ir_lower_expr(ir, rhs);
        let s = ir_emit_store(ir, (int)ast.expr_type[lhs], lv, rv, ty_is_volatile((int)ast.expr_type[lhs]));
        assert(s >= 0);
        return;
    }
    if (k == 6) {
        let v = ir_lower_expr(ir, (int)ast.stmt_a[sid]);
        let s = ir_emit(ir, IR_RET, 0, v, 0, 0);
        assert(s >= 0);
        return;
    }
    if (k == 7) { let v = ir_lower_expr(ir, (int)ast.stmt_a[sid]); assert(v >= -1); return; }
    if (k == 9) { let j = ir_emit(ir, IR_JMP, 0, ir.loop_end_blk, 0, 0); assert(j >= 0); ir.cur_blk = ir_new_blk(ir); return; }
    if (k == 10) { let j = ir_emit(ir, IR_JMP, 0, ir.loop_cont_blk, 0, 0); assert(j >= 0); ir.cur_blk = ir_new_blk(ir); return; }
    ir_lower_stmt_cf(ir, sid, k);
}

void ir_step_stmt_stack(struct Ir* ir, int kind, int a, int b) {
    if (kind == 5) {
        let vi = ir_emit(ir, IR_LOAD_LOCAL, ty_int(), a, 0, 0);
        let c1 = ir_emit(ir, IR_CONST, ty_int(), 1, 0, 0);
        let nx = ir_emit(ir, IR_ADD, ty_int(), vi, c1, 0);
        let st = ir_emit(ir, IR_STORE_LOCAL, ty_int(), a, nx, 0);
        let j = ir_emit(ir, IR_JMP, 0, b, 0, 0);
        assert(st >= 0 && j >= 0);
        return;
    }
    if (kind == 4) {
        ir.loop_cont_blk = a;
        ir.loop_end_blk = b;
        return;
    }
    if (kind == 2) {
        ir.cur_blk = a;
        return;
    }
    if (kind == 3) {
        if (ir_blk_is_term(ir, ir.cur_blk) == false) {
            let j = ir_emit(ir, IR_JMP, 0, a, 0, 0);
            assert(j >= 0);
        }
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
    ir.cur_io = 0;
    ir.cur_mem = 0;
    ir.loop_cont_blk = -1;
    ir.loop_end_blk = -1;
    ir.sk_len = 0;
    let first = (int)ast.fn_body_first[fid];
    if (first >= 0) { ir_sk_push(ir, 1, first, 0); }
    let steps = 0;
    while (steps < limit_stmts()) {
        steps += 1;
        if (ir.sk_len == 0) {
            if (ir_blk_is_term(ir, ir.cur_blk) == false) {
                let r = ir_emit(ir, IR_RET, 0, -1, 0, 0);
                assert(r >= 0);
            }
            ir.fn_blk_len[fid] = (u64)(ir.blk_len - (int)ir.fn_blk_start[fid]);
            ir.fn_inst_len[fid] = (u64)(ir.inst_len - (int)ir.fn_inst_start[fid]);
            return;
        }
        ir.sk_len -= 1;
        ir_step_stmt_stack(ir, (int)ir.sk_kind[ir.sk_len], (int)ir.sk_a[ir.sk_len], (int)ir.sk_b[ir.sk_len]);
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