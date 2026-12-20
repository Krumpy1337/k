int ir_chase_copy(struct Ir* ir, int v) {
    let cur = v;
    let steps = 0;
    while (steps < limit_ptr_depth()) {
        steps += 1;
        if (cur < 0 || cur >= ir.inst_len) { return cur; }
        if ((int)ir.inst_op[cur] != IR_COPY) { return cur; }
        cur = (int)ir.inst_a[cur];
    }
    fail_steps("ir chase copy", limit_ptr_depth());
    return cur;
}

void ir_opt_fold_const(struct Ir* ir, int id, int op, int lv, int rv) {
    if (op == IR_ADD) { ir.inst_op[id] = (u8)IR_CONST; ir.inst_a[id] = (u64)(lv + rv); return; }
    if (op == IR_SUB) { ir.inst_op[id] = (u8)IR_CONST; ir.inst_a[id] = (u64)(lv - rv); return; }
    if (op == IR_MUL) { ir.inst_op[id] = (u8)IR_CONST; ir.inst_a[id] = (u64)(lv * rv); return; }
    if (op == IR_AND) { ir.inst_op[id] = (u8)IR_CONST; ir.inst_a[id] = (u64)(lv & rv); return; }
    if (op == IR_OR) { ir.inst_op[id] = (u8)IR_CONST; ir.inst_a[id] = (u64)(lv | rv); return; }
    if (op == IR_XOR) { ir.inst_op[id] = (u8)IR_CONST; ir.inst_a[id] = (u64)(lv ^ rv); return; }
    if (op == IR_SHL && rv >= 0 && rv <= 63) { ir.inst_op[id] = (u8)IR_CONST; ir.inst_a[id] = (u64)(lv << rv); return; }
    if (op == IR_SHR && rv >= 0 && rv <= 63 && ty_is_signed((int)ir.inst_ty[id])) {
        ir.inst_op[id] = (u8)IR_CONST;
        ir.inst_a[id] = (u64)(lv >> rv);
    }
}

void ir_opt_fold_cmp(struct Ir* ir, int id, int flags, int lv, int rv) {
    if ((flags & 512) != 0) { return; }
    let op = flags & 255;
    let is_s = (flags & 256) != 0;
    let res = 0;
    if (op == 27 && lv == rv) { res = 1; }
    if (op == 28 && lv != rv) { res = 1; }
    if (is_s) {
        if (op == 29 && lv < rv) { res = 1; }
        if (op == 30 && lv <= rv) { res = 1; }
        if (op == 31 && lv > rv) { res = 1; }
        if (op == 32 && lv >= rv) { res = 1; }
    } else {
        if (op == 29 && (u64)lv < (u64)rv) { res = 1; }
        if (op == 30 && (u64)lv <= (u64)rv) { res = 1; }
        if (op == 31 && (u64)lv > (u64)rv) { res = 1; }
        if (op == 32 && (u64)lv >= (u64)rv) { res = 1; }
    }
    ir.inst_op[id] = (u8)IR_CONST;
    ir.inst_a[id] = (u64)res;
    ir.inst_b[id] = (u64)0;
    ir.inst_c[id] = (u64)0;
}

int ir_log2_pow2(int v) {
    if (v <= 1 || v > 1073741824 || (v & (v - 1)) != 0) { return -1; }
    let t = v;
    let k = 0;
    for (_ in 0..31) {
        if (t == 1) { return k; }
        t = t >> 1;
        k += 1;
    }
    return -1;
}

bool ir_const_single_use(struct Ir* ir, int start, int count, int target) {
    let uses = 0;
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) { return uses == 1; }
        let id = start + i;
        let op = (int)ir.inst_op[id];
        let ia = (int)ir.inst_a[id];
        let ib = (int)ir.inst_b[id];
        if (op == IR_COPY || op == IR_NEG || op == IR_NOT || op == IR_LNOT || op == IR_CAST || op == IR_LOAD_MEM || op == IR_LOAD_VOL || op == IR_RET || op == IR_BR || op == IR_CALL_IND) {
            if (ia == target) { uses += 1; }
        }
        if (ir_op_is_bin(op) || op == IR_CMP || op == IR_STORE_MEM || op == IR_STORE_VOL) {
            if (ia == target) { uses += 1; }
            if (ib == target) { uses += 1; }
        }
        if ((op == IR_STORE_LOCAL || op == IR_ARG || op == IR_BLK_ARG) && ib == target) { uses += 1; }
        i += 1;
    }
    fail_steps("ir const uses", limit_ir_insts());
    return false;
}

void ir_opt_chase_ops(struct Ir* ir, int id) {
    let op = (int)ir.inst_op[id];
    if (op == IR_NEG || op == IR_NOT || op == IR_LNOT || op == IR_CAST || op == IR_LOAD_MEM || op == IR_LOAD_VOL || op == IR_RET || op == IR_BR || op == IR_CALL_IND) {
        if ((int)ir.inst_a[id] >= 0) {
            ir.inst_a[id] = (u64)ir_chase_copy(ir, (int)ir.inst_a[id]);
        }
    }
    if (op == IR_CMP || op == IR_STORE_MEM || op == IR_STORE_VOL) {
        ir.inst_a[id] = (u64)ir_chase_copy(ir, (int)ir.inst_a[id]);
        ir.inst_b[id] = (u64)ir_chase_copy(ir, (int)ir.inst_b[id]);
    }
    if (op == IR_STORE_LOCAL || op == IR_ARG || op == IR_BLK_ARG) {
        ir.inst_b[id] = (u64)ir_chase_copy(ir, (int)ir.inst_b[id]);
    }
}

bool ir_is_comm(int op) {
    if (op == IR_ADD || op == IR_MUL) { return true; }
    return op == IR_AND || op == IR_OR || op == IR_XOR;
}

void ir_opt_alg_unary(struct Ir* ir, int id, int op) {
    let a = (int)ir.inst_a[id];
    if (a < 0) { return; }
    if (op == IR_LNOT && (int)ir.inst_op[a] == IR_CONST) {
        let res = 0;
        if ((int)ir.inst_a[a] == 0) { res = 1; }
        ir.inst_op[id] = (u8)IR_CONST;
        ir.inst_a[id] = (u64)res;
        return;
    }
    if (op == IR_CAST) {
        let to_ty = ty_strip_quals((int)ir.inst_ty[id]);
        let from_ty = ty_strip_quals((int)ir.inst_b[id]);
        if (to_ty == from_ty) {
            ir.inst_op[id] = (u8)IR_COPY;
            ir.inst_a[id] = (u64)a;
        }
    }
}

void ir_opt_alg_one(struct Ir* ir, int start, int count, int id) {
    let op = (int)ir.inst_op[id];
    if (op == IR_LNOT || op == IR_CAST) { ir_opt_alg_unary(ir, id, op); return; }
    if (op == IR_CMP) {
        let ca = (int)ir.inst_a[id];
        let cb = (int)ir.inst_b[id];
        if (ca >= 0 && cb >= 0 && (int)ir.inst_op[ca] == IR_CONST && (int)ir.inst_op[cb] == IR_CONST) {
            ir_opt_fold_cmp(ir, id, (int)ir.inst_c[id], (int)ir.inst_a[ca], (int)ir.inst_a[cb]);
        }
        return;
    }
    if (ir_op_is_bin(op) == false || ty_is_float((int)ir.inst_ty[id])) { return; }
    let a = ir_chase_copy(ir, (int)ir.inst_a[id]);
    let b = ir_chase_copy(ir, (int)ir.inst_b[id]);
    if (ir_is_comm(op) && (int)ir.inst_op[a] == IR_CONST && (int)ir.inst_op[b] != IR_CONST) {
        let tmp = a; a = b; b = tmp;
    }
    ir.inst_a[id] = (u64)a;
    ir.inst_b[id] = (u64)b;
    if (a == b && (op == IR_SUB || op == IR_XOR)) { ir.inst_op[id] = (u8)IR_CONST; ir.inst_a[id] = (u64)0; return; }
    let a_const = a >= 0 && (int)ir.inst_op[a] == IR_CONST;
    let b_const = b >= 0 && (int)ir.inst_op[b] == IR_CONST;
    if (a_const && b_const) { ir_opt_fold_const(ir, id, op, (int)ir.inst_a[a], (int)ir.inst_a[b]); return; }
    if (b_const == false) { return; }
    let rv = (int)ir.inst_a[b];
    if (rv == 0 && (op == IR_ADD || op == IR_SUB || op == IR_OR || op == IR_XOR || op == IR_SHL || op == IR_SHR)) {
        ir.inst_op[id] = (u8)IR_COPY; ir.inst_a[id] = (u64)a; return;
    }
    if (rv == 0 && (op == IR_MUL || op == IR_AND)) { ir.inst_op[id] = (u8)IR_CONST; ir.inst_a[id] = (u64)0; return; }
    if (rv == 1 && (op == IR_MUL || op == IR_DIV)) { ir.inst_op[id] = (u8)IR_COPY; ir.inst_a[id] = (u64)a; return; }
    if (op == IR_MUL) {
        let sh = ir_log2_pow2(rv);
        if (sh > 0 && ir_const_single_use(ir, start, count, b)) { ir.inst_op[id] = (u8)IR_SHL; ir.inst_a[b] = (u64)sh; }
        return;
    }
    if (ty_is_signed((int)ir.inst_ty[id]) == false && (op == IR_DIV || op == IR_MOD)) {
        let sh = ir_log2_pow2(rv);
        if (sh > 0 && ir_const_single_use(ir, start, count, b)) {
            if (op == IR_DIV) { ir.inst_op[id] = (u8)IR_SHR; ir.inst_a[b] = (u64)sh; }
            else { ir.inst_op[id] = (u8)IR_AND; ir.inst_a[b] = (u64)(rv - 1); }
        }
    }
}

void ir_opt_cse_blk(struct Ir* ir, int start, int id) {
    let op = (int)ir.inst_op[id];
    if (ir_op_is_pure(op) == false || op == IR_COPY || (int)ir.inst_io[id] != 0) { return; }
    let blk = (int)ir.inst_blk[id];
    let a = (int)ir.inst_a[id];
    let b = (int)ir.inst_b[id];
    let c = (int)ir.inst_c[id];
    let ty = (int)ir.inst_ty[id];
    let j = id - 1;
    let steps = 0;
    while (steps < limit_parse_stack()) {
        steps += 1;
        if (j < start) { return; }
        if ((int)ir.inst_blk[j] != blk) { return; }
        if ((int)ir.inst_op[j] == op && (int)ir.inst_ty[j] == ty && (int)ir.inst_a[j] == a && (int)ir.inst_b[j] == b && (int)ir.inst_c[j] == c) {
            ir.inst_op[id] = (u8)IR_COPY;
            ir.inst_a[id] = (u64)j;
            return;
        }
        j -= 1;
    }
    fail_steps("ir cse", limit_parse_stack());
}

void ir_mark_used(struct Ir* ir, int v) {
    if (v >= 0 && v < ir.inst_len) {
        ir.inst_live[v] = (u8)1;
    }
}

void ir_dce_seed(struct Ir* ir, int start, int count) {
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) { return; }
        let id = start + i;
        let op = (int)ir.inst_op[id];
        let can_drop = (ir_op_is_pure(op) || op == IR_LOAD_LOCAL || op == IR_LOAD_MEM || op == IR_CALL || op == IR_NOP) && (int)ir.inst_io[id] == 0;
        if (can_drop) { ir.inst_live[id] = (u8)0; }
        else { ir.inst_live[id] = (u8)1; }
        i += 1;
    }
    fail_steps("ir dce seed", limit_ir_insts());
}

void ir_opt_dce_fn(struct Ir* ir, int start, int count) {
    ir_dce_seed(ir, start, count);
    let j = count - 1;
    let bsteps = 0;
    while (bsteps < limit_ir_insts()) {
        bsteps += 1;
        if (j < 0) { return; }
        let id = start + j;
        if ((int)ir.inst_live[id] != 0) {
            let op = (int)ir.inst_op[id];
            if (op == IR_COPY || op == IR_NEG || op == IR_NOT || op == IR_LNOT || op == IR_CAST || op == IR_LOAD_MEM || op == IR_LOAD_VOL || op == IR_RET || op == IR_BR || op == IR_CALL_IND) {
                ir_mark_used(ir, (int)ir.inst_a[id]);
            }
            if (ir_op_is_bin(op) || op == IR_CMP || op == IR_STORE_MEM || op == IR_STORE_VOL) {
                ir_mark_used(ir, (int)ir.inst_a[id]);
                ir_mark_used(ir, (int)ir.inst_b[id]);
            }
            if (op == IR_STORE_LOCAL || op == IR_ARG || op == IR_BLK_ARG) {
                ir_mark_used(ir, (int)ir.inst_b[id]);
            }
        } else {
            ir.inst_op[id] = (u8)IR_NOP;
        }
        j -= 1;
    }
    fail_steps("ir dce", limit_ir_insts());
}

bool ir_local_addr_taken(struct Ir* ir, int start, int count, int lid) {
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) { return false; }
        let id = start + i;
        if ((int)ir.inst_op[id] == IR_ADDR_LOCAL && (int)ir.inst_a[id] == lid) { return true; }
        i += 1;
    }
    fail_steps("ir addr taken", limit_ir_insts());
    return true;
}

void ir_opt_fwd_local(struct Ir* ir, int start, int count, int id) {
    if ((int)ir.inst_op[id] != IR_LOAD_LOCAL) { return; }
    let lid = (int)ir.inst_a[id];
    let blk = (int)ir.inst_blk[id];
    let j = id - 1;
    let steps = 0;
    while (steps < limit_parse_stack()) {
        steps += 1;
        if (j < start) { return; }
        if ((int)ir.inst_blk[j] != blk) { return; }
        let op = (int)ir.inst_op[j];
        if (op == IR_STORE_LOCAL && (int)ir.inst_a[j] == lid) {
            ir.inst_op[id] = (u8)IR_COPY;
            ir.inst_a[id] = (u64)ir_chase_copy(ir, (int)ir.inst_b[j]);
            return;
        }
        if (op == IR_STORE_MEM || op == IR_STORE_VOL || ((op == IR_CALL || op == IR_CALL_IND) && (int)ir.inst_io[j] != 0)) {
            if (ir_local_addr_taken(ir, start, count, lid)) { return; }
        }
        j -= 1;
    }
    fail_steps("ir fwd local", limit_parse_stack());
}

int ir_addr_kind(struct Ir* ir, int addr) {
    let cur = ir_chase_copy(ir, addr);
    let steps = 0;
    while (steps < limit_ptr_depth()) {
        steps += 1;
        if (cur < 0 || cur >= ir.inst_len) { return 3; }
        let op = (int)ir.inst_op[cur];
        if (op == IR_ADDR_LOCAL) { return 1; }
        if (op == IR_ADDR_GLOBAL) { return 2; }
        if (op != IR_ADD) { return 3; }
        let rhs = ir_chase_copy(ir, (int)ir.inst_b[cur]);
        if (rhs < 0 || (int)ir.inst_op[rhs] != IR_CONST) { return 3; }
        cur = ir_chase_copy(ir, (int)ir.inst_a[cur]);
    }
    fail_steps("ir addr kind", limit_ptr_depth());
    return 3;
}

int ir_addr_base(struct Ir* ir, int addr) {
    let cur = ir_chase_copy(ir, addr);
    let steps = 0;
    while (steps < limit_ptr_depth()) {
        steps += 1;
        if (cur < 0 || cur >= ir.inst_len) { return cur; }
        let op = (int)ir.inst_op[cur];
        if (op == IR_ADDR_LOCAL || op == IR_ADDR_GLOBAL) { return (int)ir.inst_a[cur]; }
        if (op != IR_ADD) { return cur; }
        let rhs = ir_chase_copy(ir, (int)ir.inst_b[cur]);
        if (rhs < 0 || (int)ir.inst_op[rhs] != IR_CONST) { return cur; }
        cur = ir_chase_copy(ir, (int)ir.inst_a[cur]);
    }
    fail_steps("ir addr base", limit_ptr_depth());
    return cur;
}

int ir_addr_off(struct Ir* ir, int addr) {
    let cur = ir_chase_copy(ir, addr);
    let off = 0;
    let steps = 0;
    while (steps < limit_ptr_depth()) {
        steps += 1;
        if (cur < 0 || cur >= ir.inst_len) { return off; }
        if ((int)ir.inst_op[cur] != IR_ADD) { return off; }
        let rhs = ir_chase_copy(ir, (int)ir.inst_b[cur]);
        if (rhs < 0 || (int)ir.inst_op[rhs] != IR_CONST) { return off; }
        off += (int)ir.inst_a[rhs];
        cur = ir_chase_copy(ir, (int)ir.inst_a[cur]);
    }
    fail_steps("ir addr off", limit_ptr_depth());
    return off;
}

bool ir_addr_disjoint(struct Ir* ir, int a1, int sz1, int a2, int sz2) {
    let k1 = ir_addr_kind(ir, a1);
    let k2 = ir_addr_kind(ir, a2);
    let b1 = ir_addr_base(ir, a1);
    let b2 = ir_addr_base(ir, a2);
    if (k1 == 1 && k2 == 1 && b1 != b2) { return true; }
    if (k1 == 2 && k2 == 2 && b1 != b2) { return true; }
    if ((k1 == 1 && k2 == 2) || (k1 == 2 && k2 == 1)) { return true; }
    if (k1 == k2 && b1 == b2) {
        let o1 = ir_addr_off(ir, a1);
        let o2 = ir_addr_off(ir, a2);
        return (o1 + sz1 <= o2) || (o2 + sz2 <= o1);
    }
    return false;
}

bool ir_same_mem_addr(struct Ir* ir, int a1, int a2) {
    if (a1 == a2) { return true; }
    let op1 = (int)ir.inst_op[a1];
    let op2 = (int)ir.inst_op[a2];
    if (op1 != op2) { return false; }
    if (op1 == IR_ADDR_LOCAL || op1 == IR_ADDR_GLOBAL) { return (int)ir.inst_a[a1] == (int)ir.inst_a[a2]; }
    return false;
}

void ir_opt_fwd_mem(struct Ir* ir, int start, int id) {
    if ((int)ir.inst_op[id] != IR_LOAD_MEM) { return; }
    let addr = ir_chase_copy(ir, (int)ir.inst_a[id]);
    let ty = (int)ir.inst_ty[id];
    let sz = ast_type_size(ir.ast, ty);
    let blk = (int)ir.inst_blk[id];
    let j = id - 1;
    let steps = 0;
    while (steps < limit_parse_stack()) {
        steps += 1;
        if (j < start || (int)ir.inst_blk[j] != blk) { return; }
        let op = (int)ir.inst_op[j];
        if (op == IR_STORE_VOL || op == IR_INTRINSIC || op == IR_CALL_IND) { return; }
        if (op == IR_CALL && (int)ir.inst_io[j] != 0 && ty_is_const(ty) == false) { return; }
        if (op == IR_STORE_MEM) {
            let sa = ir_chase_copy(ir, (int)ir.inst_a[j]);
            let sty = (int)ir.inst_ty[j];
            if (ir_same_mem_addr(ir, addr, sa) && ty_strip_quals(ty) == ty_strip_quals(sty) && sz == 8) {
                ir.inst_op[id] = (u8)IR_COPY; ir.inst_a[id] = (u64)ir_chase_copy(ir, (int)ir.inst_b[j]); return;
            }
            if (ir_addr_disjoint(ir, addr, sz, sa, ast_type_size(ir.ast, sty)) == false) { return; }
        }
        if (op == IR_LOAD_MEM && ir_same_mem_addr(ir, addr, ir_chase_copy(ir, (int)ir.inst_a[j])) && ty_strip_quals(ty) == ty_strip_quals((int)ir.inst_ty[j])) {
            ir.inst_op[id] = (u8)IR_COPY; ir.inst_a[id] = (u64)j; return;
        }
        j -= 1;
    }
    fail_steps("ir fwd mem", limit_parse_stack());
}

int ir_inline_bin_rv(struct Ir* ir, int caller, int callee) {
    if (callee < 0 || callee == caller || (int)ir.ast.fn_is_extern[callee] != 0) { return -1; }
    if ((int)ir.ast.fn_param_len[callee] != 2 || (int)ir.fn_blk_len[callee] != 1) { return -1; }
    let cstart = (int)ir.fn_inst_start[callee];
    let ccount = (int)ir.fn_inst_len[callee];
    let clstart = (int)ir.ast.fn_local_start[callee];
    let rv = -1;
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= ccount) { return rv; }
        let cid = cstart + i;
        let op = (int)ir.inst_op[cid];
        if (op == IR_NOP || op == IR_LOAD_LOCAL || (ir_op_is_bin(op) && ty_is_float((int)ir.inst_ty[cid]) == false)) {
            i += 1;
        } else {
            if (op != IR_RET) { return -1; }
            let r = (int)ir.inst_a[cid];
            if (r < cstart || ir_op_is_bin((int)ir.inst_op[r]) == false) { return -1; }
            let ra = (int)ir.inst_a[r];
            let rb = (int)ir.inst_b[r];
            if ((int)ir.inst_op[ra] != IR_LOAD_LOCAL || (int)ir.inst_op[rb] != IR_LOAD_LOCAL) { return -1; }
            let la = (int)ir.inst_a[ra] - clstart;
            let lb = (int)ir.inst_a[rb] - clstart;
            if (la < 0 || la > 1 || lb < 0 || lb > 1) { return -1; }
            rv = r;
            i += 1;
        }
    }
    fail_steps("ir inline check", limit_ir_insts());
    return -1;
}

int ir_inline_const0_rv(struct Ir* ir, int caller, int callee) {
    if (callee < 0 || callee == caller || (int)ir.ast.fn_is_extern[callee] != 0) { return -1; }
    if ((int)ir.ast.fn_param_len[callee] != 0 || (int)ir.fn_blk_len[callee] != 1) { return -1; }
    let cstart = (int)ir.fn_inst_start[callee];
    let ccount = (int)ir.fn_inst_len[callee];
    let rv = -1;
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= ccount) { return rv; }
        let cid = cstart + i;
        let op = (int)ir.inst_op[cid];
        if (op == IR_NOP || op == IR_CONST || op == IR_STR) {
            i += 1;
        } else {
            if (op != IR_RET) { return -1; }
            let r = (int)ir.inst_a[cid];
            if (r < cstart) { return -1; }
            let rop = (int)ir.inst_op[r];
            if (rop != IR_CONST && rop != IR_STR) { return -1; }
            rv = r;
            i += 1;
        }
    }
    fail_steps("ir inline const0", limit_ir_insts());
    return -1;
}

int ir_inline_unary1_rv(struct Ir* ir, int caller, int callee) {
    if (callee < 0 || callee == caller || (int)ir.ast.fn_is_extern[callee] != 0) { return -1; }
    if ((int)ir.ast.fn_param_len[callee] != 1 || (int)ir.fn_blk_len[callee] != 1) { return -1; }
    let cstart = (int)ir.fn_inst_start[callee];
    let ccount = (int)ir.fn_inst_len[callee];
    let p0 = (int)ir.ast.fn_local_start[callee];
    let rv = -1;
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= ccount) { return rv; }
        let cid = cstart + i;
        let op = (int)ir.inst_op[cid];
        if (op == IR_NOP || op == IR_CONST || op == IR_LOAD_LOCAL || (ir_op_is_bin(op) && ty_is_float((int)ir.inst_ty[cid]) == false)) {
            i += 1;
        } else {
            if (op != IR_RET) { return -1; }
            let r = (int)ir.inst_a[cid];
            if (r < cstart || ir_op_is_bin((int)ir.inst_op[r]) == false) { return -1; }
            let ra = (int)ir.inst_a[r];
            let rb = (int)ir.inst_b[r];
            if (ra < cstart || rb < cstart || (int)ir.inst_op[ra] != IR_LOAD_LOCAL || (int)ir.inst_a[ra] != p0 || (int)ir.inst_op[rb] != IR_CONST) { return -1; }
            rv = r;
            i += 1;
        }
    }
    fail_steps("ir inline unary1", limit_ir_insts());
    return -1;
}

bool ir_try_inline_call(struct Ir* ir, int fid, int start, int id) {
    if ((int)ir.inst_op[id] != IR_CALL) { return false; }
    let callee = (int)ir.inst_a[id];
    let blk = (int)ir.inst_blk[id];
    let r0 = ir_inline_const0_rv(ir, fid, callee);
    if (r0 >= 0) {
        ir.inst_op[id] = ir.inst_op[r0];
        ir.inst_a[id] = ir.inst_a[r0];
        ir.inst_b[id] = (u64)0; ir.inst_c[id] = (u64)0;
        ir.inst_io[id] = (u32)0; ir.inst_mem[id] = (u32)0;
        return true;
    }
    if (id >= start + 1 && (int)ir.inst_blk[id - 1] == blk && (int)ir.inst_op[id - 1] == IR_ARG && (int)ir.inst_a[id - 1] == 0) {
        let r1 = ir_inline_unary1_rv(ir, fid, callee);
        if (r1 >= 0) {
            let arg0 = (int)ir.inst_b[id - 1];
            let rc = (int)ir.inst_b[r1];
            ir.inst_op[id - 1] = (u8)IR_CONST; ir.inst_ty[id - 1] = ir.inst_ty[rc];
            ir.inst_a[id - 1] = ir.inst_a[rc]; ir.inst_b[id - 1] = (u64)0; ir.inst_c[id - 1] = (u64)0;
            ir.inst_op[id] = ir.inst_op[r1]; ir.inst_a[id] = (u64)arg0; ir.inst_b[id] = (u64)(id - 1);
            ir.inst_c[id] = (u64)0; ir.inst_io[id] = (u32)0; ir.inst_mem[id] = (u32)0;
            return true;
        }
    }
    if (id < start + 2) { return false; }
    let rv = ir_inline_bin_rv(ir, fid, callee);
    if (rv < 0) { return false; }
    if ((int)ir.inst_blk[id - 1] != blk || (int)ir.inst_blk[id - 2] != blk) { return false; }
    if ((int)ir.inst_op[id - 2] != IR_ARG || (int)ir.inst_a[id - 2] != 0) { return false; }
    if ((int)ir.inst_op[id - 1] != IR_ARG || (int)ir.inst_a[id - 1] != 1) { return false; }
    let clstart = (int)ir.ast.fn_local_start[callee];
    let a0 = (int)ir.inst_b[id - 2];
    let a1 = (int)ir.inst_b[id - 1];
    let la = (int)ir.inst_a[(int)ir.inst_a[rv]] - clstart;
    let lb = (int)ir.inst_a[(int)ir.inst_b[rv]] - clstart;
    let ma = a0;
    if (la == 1) { ma = a1; }
    let mb = a0;
    if (lb == 1) { mb = a1; }
    ir.inst_op[id] = ir.inst_op[rv];
    ir.inst_a[id] = (u64)ma;
    ir.inst_b[id] = (u64)mb;
    ir.inst_c[id] = (u64)0;
    ir.inst_io[id] = (u32)0;
    ir.inst_mem[id] = (u32)0;
    ir.inst_op[id - 2] = (u8)IR_NOP;
    ir.inst_op[id - 1] = (u8)IR_NOP;
    return true;
}

bool ir_opt_inline_fn(struct Ir* ir, int fid) {
    let start = (int)ir.fn_inst_start[fid];
    let count = (int)ir.fn_inst_len[fid];
    let changed = false;
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) { return changed; }
        if (ir_try_inline_call(ir, fid, start, start + i)) { changed = true; }
        i += 1;
    }
    fail_steps("ir inline fn", limit_ir_insts());
    return changed;
}

void ir_opt_fn(struct Ir* ir, int fid) {
    let start = (int)ir.fn_inst_start[fid];
    let count = (int)ir.fn_inst_len[fid];
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) {
            ir_opt_dce_fn(ir, start, count);
            return;
        }
        let id = start + i;
        ir_opt_fwd_local(ir, start, count, id);
        ir_opt_chase_ops(ir, id);
        ir_opt_alg_one(ir, start, count, id);
        ir_opt_fwd_mem(ir, start, id);
        ir_opt_cse_blk(ir, start, id);
        i += 1;
    }
    fail_steps("ir opt fn", limit_ir_insts());
}

void ir_opt_inline_all(struct Ir* ir) {
    let i = 0;
    let steps = 0;
    while (steps < limit_functions()) {
        steps += 1;
        if (i >= ir.ast.fn_len) { return; }
        if ((int)ir.ast.fn_is_extern[i] == 0 && ir_opt_inline_fn(ir, i)) {
            ir_opt_fn(ir, i);
        }
        i += 1;
    }
    fail_steps("ir inline all", limit_functions());
}

void ir_opt_all(struct Ir* ir) {
    let i = 0;
    let steps = 0;
    while (steps < limit_functions()) {
        steps += 1;
        if (i >= ir.ast.fn_len) {
            ir_opt_inline_all(ir);
            return;
        }
        if ((int)ir.ast.fn_is_extern[i] == 0) {
            ir_opt_fn(ir, i);
        }
        i += 1;
    }
    fail_steps("ir opt all", limit_functions());
}