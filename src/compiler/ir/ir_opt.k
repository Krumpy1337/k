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

bool ir_i64_to_f64_bits(int v, u64* out_bits) {
    if (v == 0) { *out_bits = (u64)0; return true; }
    if (v == (int)((u64)1 << (u64)63)) { return false; }
    let sign = (u64)0;
    let mag = (u64)v;
    if (v < 0) { sign = (u64)1 << (u64)63; mag = (u64)(0 - v); }
    if (mag >= ((u64)1 << (u64)53)) { return false; }
    let msb = 0;
    for (bit in 0..53) {
        if (((mag >> (u64)bit) & (u64)1) != (u64)0) { msb = bit; }
    }
    let shifted = mag << (u64)(52 - msb);
    let mant = shifted & (((u64)1 << (u64)52) - (u64)1);
    let exp = (u64)(1023 + msb) << (u64)52;
    *out_bits = sign | exp | mant;
    return true;
}

u64 ir_narrow_const(int b, u64 raw) {
    if (b == 9) { if (raw != (u64)0) { return (u64)1; } return (u64)0; }
    if (b == 2 || b == 3) { return raw & (u64)255; }
    if (b == 4) { return raw & (u64)65535; }
    if (b == 5) { return raw & (u64)4294967295; }
    if (b == 7) {
        let lo = raw & (u64)4294967295;
        if ((lo & (u64)2147483648) != (u64)0) { return lo | ((u64)0 - (u64)4294967296); }
        return lo;
    }
    return raw;
}

void ir_fold_cast_const(struct Ir* ir, int id, int from_ty, int to_ty, u64 raw) {
    if (!ty_is_float(from_ty) && !ty_is_float(to_ty)) {
        if (!ty_is_ptr(to_ty)) { raw = ir_narrow_const(ty_base(to_ty), raw); }
        ir.inst_op[id] = (u8)IR_CONST; ir.inst_a[id] = raw; ir.inst_b[id] = (u64)0; ir.inst_c[id] = (u64)0;
        return;
    }
    if (!ty_is_float(from_ty) && ty_is_float(to_ty) && ty_is_signed(from_ty)) {
        let bits = (u64)0;
        if (ir_i64_to_f64_bits((int)raw, &bits)) {
            ir.inst_op[id] = (u8)IR_CONST; ir.inst_a[id] = bits; ir.inst_b[id] = (u64)0; ir.inst_c[id] = (u64)0;
        }
    }
}

bool ir_val_is_norm(struct Ir* ir, int v, int ty) {
    let op = (int)ir.inst_op[v];
    if (op == IR_CMP || op == IR_LNOT || op == IR_BLK_PARAM) { return true; }
    if (ty_strip_quals((int)ir.inst_ty[v]) != ty) { return false; }
    return op == IR_CAST || (ty_base(ty) != 9 && (op == IR_LOAD_LOCAL || op == IR_LOAD_MEM || op == IR_LOAD_VOL));
}

bool ir_can_elide_cast(struct Ir* ir, int a, int from_ty, int to_ty) {
    if (ty_is_float(from_ty) || ty_is_float(to_ty)) { return false; }
    let tb = ty_base(to_ty);
    if (ty_is_ptr(to_ty) || tb == 1 || tb == 6) { return true; }
    if ((int)ir.inst_op[a] != IR_AND) { return false; }
    let ab = ir_chase_copy(ir, (int)ir.inst_b[a]);
    if (ab < 0 || (int)ir.inst_op[ab] != IR_CONST) { return false; }
    let mask = ir.inst_a[ab];
    if (tb == 3 && (mask & (u64)255) == mask) { return true; }
    if (tb == 4 && (mask & (u64)65535) == mask) { return true; }
    return tb == 5 && (mask & (u64)4294967295) == mask;
}

void ir_opt_alg_unary(struct Ir* ir, int id, int op) {
    let a = ir_chase_copy(ir, (int)ir.inst_a[id]);
    ir.inst_a[id] = (u64)a;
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
        let same = to_ty == from_ty && (ast_type_size(ir.ast, to_ty) >= 8 || ir_val_is_norm(ir, a, to_ty));
        if (same || ir_can_elide_cast(ir, a, from_ty, to_ty)) {
            ir.inst_op[id] = (u8)IR_COPY;
            ir.inst_a[id] = (u64)a;
            return;
        }
        if ((int)ir.inst_op[a] == IR_CONST) {
            ir_fold_cast_const(ir, id, from_ty, to_ty, ir.inst_a[a]);
        }
    }
}

int ir_set_pow2_const(struct Ir* ir, int start, int count, int id, int b, int new_val) {
    if (ir_const_single_use(ir, start, count, b)) {
        ir.inst_a[b] = (u64)new_val;
        return b;
    }
    let j = id - 1;
    for (_ in 0..64) {
        if (j < start || (int)ir.inst_blk[j] != (int)ir.inst_blk[id]) { return -1; }
        if ((int)ir.inst_op[j] == IR_NOP) {
            ir.inst_op[j] = (u8)IR_CONST;
            ir.inst_ty[j] = ir.inst_ty[b];
            ir.inst_a[j] = (u64)new_val;
            ir.inst_b[j] = (u64)0;
            ir.inst_c[j] = (u64)0;
            ir.inst_live[j] = (u8)1;
            ir.inst_io[j] = (u32)0;
            ir.inst_mem[j] = (u32)0;
            return j;
        }
        j -= 1;
    }
    return -1;
}

void ir_opt_alg_f64(struct Ir* ir, int id, int op, int a, int b) {
    let one_bits = (u64)1023 << (u64)52;
    if ((op == IR_MUL || op == IR_DIV) && b >= 0 && (int)ir.inst_op[b] == IR_CONST && ir.inst_a[b] == one_bits) {
        ir.inst_op[id] = (u8)IR_COPY; ir.inst_a[id] = (u64)a; return;
    }
    if (op == IR_MUL && a >= 0 && (int)ir.inst_op[a] == IR_CONST && ir.inst_a[a] == one_bits) {
        ir.inst_op[id] = (u8)IR_COPY; ir.inst_a[id] = (u64)b;
    }
}

void ir_opt_alg_pow2(struct Ir* ir, int start, int count, int id, int op, int b, int rv) {
    let sh = ir_log2_pow2(rv);
    if (sh <= 0) { return; }
    if (op == IR_MUL) {
        let nb = ir_set_pow2_const(ir, start, count, id, b, sh);
        if (nb >= 0) { ir.inst_op[id] = (u8)IR_SHL; ir.inst_b[id] = (u64)nb; }
        return;
    }
    if (ty_is_signed((int)ir.inst_ty[id])) { return; }
    if (op != IR_DIV && op != IR_MOD) { return; }
    let nv = sh;
    if (op == IR_MOD) { nv = rv - 1; }
    let nb = ir_set_pow2_const(ir, start, count, id, b, nv);
    if (nb < 0) { return; }
    if (op == IR_DIV) { ir.inst_op[id] = (u8)IR_SHR; } else { ir.inst_op[id] = (u8)IR_AND; }
    ir.inst_b[id] = (u64)nb;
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
    if (ir_op_is_bin(op) == false) { return; }
    let a = ir_chase_copy(ir, (int)ir.inst_a[id]);
    let b = ir_chase_copy(ir, (int)ir.inst_b[id]);
    ir.inst_a[id] = (u64)a;
    ir.inst_b[id] = (u64)b;
    if (ty_is_float((int)ir.inst_ty[id])) { ir_opt_alg_f64(ir, id, op, a, b); return; }
    if (ir_is_comm(op) && (int)ir.inst_op[a] == IR_CONST && (int)ir.inst_op[b] != IR_CONST) {
        let tmp = a; a = b; b = tmp;
        ir.inst_a[id] = (u64)a; ir.inst_b[id] = (u64)b;
    }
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
    ir_opt_alg_pow2(ir, start, count, id, op, b, rv);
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
        if (op == IR_STORE_MEM || op == IR_STORE_VOL || ((op == IR_CALL || op == IR_CALL_IND || op == IR_INTRINSIC) && (int)ir.inst_io[j] != 0)) {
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

void ir_opt_fwd_mem(struct Ir* ir, int start, int count, int id) {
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
        if (op == IR_STORE_LOCAL && ir_addr_kind(ir, addr) != 2 && ir_local_addr_taken(ir, start, count, (int)ir.inst_a[j])) { return; }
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

int ir_callee_inline_ret(struct Ir* ir, int caller, int callee) {
    if (callee < 0 || callee == caller || (int)ir.ast.fn_is_extern[callee] != 0 || (int)ir.ast.fn_is_interrupt[callee] != 0) { return -1; }
    if ((int)ir.fn_blk_len[callee] != 1) { return -1; }
    let pcount = (int)ir.ast.fn_param_len[callee];
    if (pcount < 0 || pcount > 4 || (int)ir.ast.fn_local_len[callee] != pcount) { return -1; }
    let ccount = (int)ir.fn_inst_len[callee];
    if (ccount <= 0 || ccount > 16) { return -1; }
    let cstart = (int)ir.fn_inst_start[callee];
    let clstart = (int)ir.ast.fn_local_start[callee];
    let ret_id = -1;
    for (i in 0..16) {
        if (i >= ccount) { return ret_id; }
        let cid = cstart + i;
        let op = (int)ir.inst_op[cid];
        if ((int)ir.inst_io[cid] != 0) { return -1; }
        if (op == IR_RET) {
            let rv = (int)ir.inst_a[cid];
            if (rv >= 0 && (rv < cstart || rv >= cstart + ccount)) { return -1; }
            if (i + 1 != ccount) { return -1; }
            ret_id = cid;
        }
        if (op == IR_LOAD_LOCAL) {
            let lp = (int)ir.inst_a[cid] - clstart;
            if (lp < 0 || lp >= pcount) { return -1; }
        }
        if (op != IR_RET && op != IR_LOAD_LOCAL && op != IR_NOP && op != IR_LOAD_MEM && (ir_op_is_pure(op) == false || op == IR_ADDR_LOCAL)) {
            return -1;
        }
    }
    return -1;
}

int ir_match_inline_site(struct Ir* ir, int caller, int start, int count, int i) {
    let blk = (int)ir.inst_blk[start + i];
    for (k in 0..5) {
        let pos = i + k;
        if (pos >= count) { return -1; }
        let id = start + pos;
        if ((int)ir.inst_blk[id] != blk) { return -1; }
        let op = (int)ir.inst_op[id];
        if (op == IR_CALL) {
            if ((int)ir.inst_b[id] != k) { return -1; }
            let callee = (int)ir.inst_a[id];
            if (ir_callee_inline_ret(ir, caller, callee) >= 0 && (int)ir.ast.fn_param_len[callee] == k) { return id; }
            return -1;
        }
        if (op != IR_ARG || (int)ir.inst_a[id] != k || k >= 4) { return -1; }
    }
    return -1;
}

int ir_remap_ssa(struct Ir* ir, int lo, int hi, int v) {
    if (v >= lo && v < hi) { return (int)ir.expr_val[v]; }
    return v;
}

int ir_append_remapped(struct Ir* ir, int src, int blk, int lo, int hi) {
    let op = (int)ir.inst_op[src];
    let a = (int)ir.inst_a[src];
    let b = (int)ir.inst_b[src];
    if (op == IR_COPY || ir_op_is_bin(op) || op == IR_NEG || op == IR_NOT || op == IR_CMP || op == IR_LOAD_MEM || op == IR_STORE_MEM || op == IR_BR || op == IR_LNOT || op == IR_CAST || op == IR_CALL_IND || op == IR_LOAD_VOL || op == IR_STORE_VOL || (op == IR_RET && a >= 0)) {
        a = ir_remap_ssa(ir, lo, hi, a);
    }
    if (ir_op_is_bin(op) || op == IR_CMP || op == IR_STORE_LOCAL || op == IR_STORE_MEM || op == IR_ARG || op == IR_STORE_VOL || op == IR_BLK_ARG) {
        b = ir_remap_ssa(ir, lo, hi, b);
    }
    ir.cur_blk = blk;
    let nid = ir_emit(ir, op, (int)ir.inst_ty[src], a, b, (int)ir.inst_c[src]);
    ir.inst_io[nid] = ir.inst_io[src];
    ir.inst_mem[nid] = ir.inst_mem[src];
    return nid;
}

void ir_emit_inlined_call(struct Ir* ir, int start, int count, int i, int call_id) {
    let callee = (int)ir.inst_a[call_id];
    let pcount = (int)ir.ast.fn_param_len[callee];
    let cstart = (int)ir.fn_inst_start[callee];
    let ccount = (int)ir.fn_inst_len[callee];
    let clstart = (int)ir.ast.fn_local_start[callee];
    let blk = (int)ir.inst_blk[call_id];
    ir.cur_blk = blk;
    for (k in 0..4) {
        if (k < pcount) {
            let av = ir_remap_ssa(ir, start, start + count, (int)ir.inst_b[start + i + k]);
            let pty = (int)ir.ast.local_type[clstart + k];
            if (ast_type_size(ir.ast, pty) < 8) { av = ir_emit(ir, IR_CAST, ir_storage_ty(pty), av, ty_int(), 0); }
            ir.expr_val[start + i + k] = (u64)av;
        }
    }
    for (j in 0..16) {
        if (j >= ccount) { return; }
        let cid = cstart + j;
        let op = (int)ir.inst_op[cid];
        if (op == IR_RET) {
            let rv = (int)ir.inst_a[cid];
            if (rv >= 0) { ir.expr_val[call_id] = (u64)ir_remap_ssa(ir, cstart, cstart + ccount, rv); }
            else { ir.expr_val[call_id] = (u64)0 - (u64)1; }
            return;
        }
        if (op == IR_LOAD_LOCAL) {
            let lp = (int)ir.inst_a[cid] - clstart;
            ir.expr_val[cid] = ir.expr_val[start + i + lp];
        } else if (op != IR_NOP) {
            let nid = ir_append_remapped(ir, cid, blk, cstart, cstart + ccount);
            ir.expr_val[cid] = (u64)nid;
        }
    }
}

int ir_count_inline_sites(struct Ir* ir, int fid, int start, int count) {
    let sites = 0;
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) { return sites; }
        let call_id = ir_match_inline_site(ir, fid, start, count, i);
        if (call_id >= 0) {
            sites += 1;
            i = (call_id - start) + 1;
        } else {
            i += 1;
        }
    }
    fail_steps("ir count inline", limit_ir_insts());
    return 0;
}

bool ir_opt_inline_fn(struct Ir* ir, int fid) {
    let start = (int)ir.fn_inst_start[fid];
    let count = (int)ir.fn_inst_len[fid];
    let sites = ir_count_inline_sites(ir, fid, start, count);
    if (sites == 0 || ir.inst_len + count + sites * 20 + 64 >= limit_ir_insts()) { return false; }
    let new_start = ir.inst_len;
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) {
            ir.fn_inst_start[fid] = (u64)new_start;
            ir.fn_inst_len[fid] = (u64)(ir.inst_len - new_start);
            return true;
        }
        let call_id = ir_match_inline_site(ir, fid, start, count, i);
        if (call_id >= 0) {
            ir_emit_inlined_call(ir, start, count, i, call_id);
            i = (call_id - start) + 1;
        } else if ((int)ir.inst_op[start + i] != IR_NOP) {
            let nid = ir_append_remapped(ir, start + i, (int)ir.inst_blk[start + i], start, start + count);
            ir.expr_val[start + i] = (u64)nid;
            i += 1;
        } else {
            i += 1;
        }
    }
    fail_steps("ir inline fn", limit_ir_insts());
    return false;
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
        ir_opt_fwd_mem(ir, start, count, id);
        ir_opt_cse_blk(ir, start, id);
        i += 1;
    }
    fail_steps("ir opt fn", limit_ir_insts());
}

void ir_licm_index_blks(struct Ir* ir, int start, int count, int b0, int bn) {
    for (k in 0..limit_eval_stack()) {
        if (k >= bn) { break; }
        ir.wk_kind[k] = (u64)count;
        ir.wk_id[k] = (u64)0;
    }
    let cur = -1;
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) { return; }
        let b = (int)ir.inst_blk[start + i] - b0;
        if (b != cur) {
            cur = b;
            ir.wk_kind[b] = (u64)i;
        }
        i += 1;
    }
    fail_steps("ir licm index", limit_ir_insts());
}

int ir_licm_find_loop(struct Ir* ir, int start, int count, int b0, int* out_bh) {
    let last = -1;
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) { return last; }
        let id = start + i;
        if ((int)ir.inst_op[id] == IR_JMP) {
            let bh = (int)ir.inst_a[id];
            let back = (int)ir.wk_kind[bh - b0] <= i && bh != (int)ir.inst_blk[start];
            if (back && last < 0) { *out_bh = bh; }
            if (back && bh == *out_bh) { last = i; }
        }
        i += 1;
    }
    fail_steps("ir licm loop", limit_ir_insts());
    return -1;
}

void ir_licm_mark_loop_blks(struct Ir* ir, int start, int b0, int bh, int last) {
    let i = (int)ir.wk_kind[bh - b0];
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i > last) { return; }
        ir.wk_id[(int)ir.inst_blk[start + i] - b0] = (u64)1;
        i += 1;
    }
    fail_steps("ir licm blks", limit_ir_insts());
}

bool ir_licm_in_loop(struct Ir* ir, int b0, int b) {
    return (int)ir.wk_id[b - b0] != 0;
}

bool ir_licm_single_entry(struct Ir* ir, int start, int count, int b0, int bh) {
    let entries = 0;
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) { return entries == 1; }
        let id = start + i;
        let op = (int)ir.inst_op[id];
        let b = (int)ir.inst_blk[id];
        let outside = !ir_licm_in_loop(ir, b0, b);
        if (outside && op == IR_JMP && ir_licm_in_loop(ir, b0, (int)ir.inst_a[id])) {
            if (b != bh - 1 || (int)ir.inst_a[id] != bh) { return false; }
            entries += 1;
        }
        if (outside && op == IR_BR && (ir_licm_in_loop(ir, b0, (int)ir.inst_b[id]) || ir_licm_in_loop(ir, b0, (int)ir.inst_c[id]))) { return false; }
        i += 1;
    }
    fail_steps("ir licm entry", limit_ir_insts());
    return false;
}

bool ir_licm_val_inv(struct Ir* ir, int start, int b0, int v) {
    if (v < start) { return true; }
    if (!ir_licm_in_loop(ir, b0, (int)ir.inst_blk[v])) { return true; }
    return (int)ir.wk_flag[v - start] != 0;
}

bool ir_licm_local_inv(struct Ir* ir, int start, int count, int b0, int lid) {
    if (ir_local_addr_taken(ir, start, count, lid)) { return false; }
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) { return true; }
        let id = start + i;
        if ((int)ir.inst_op[id] == IR_STORE_LOCAL && (int)ir.inst_a[id] == lid && ir_licm_in_loop(ir, b0, (int)ir.inst_blk[id])) { return false; }
        i += 1;
    }
    fail_steps("ir licm loc", limit_ir_insts());
    return false;
}

bool ir_licm_arg_ok(struct Ir* ir, int start, int count, int b0, int v) {
    if (ir_licm_val_inv(ir, start, b0, v)) { return true; }
    let vop = (int)ir.inst_op[v];
    if (vop == IR_CONST) { return true; }
    if (vop == IR_LOAD_LOCAL) { return ir_licm_local_inv(ir, start, count, b0, (int)ir.inst_a[v]); }
    return false;
}

bool ir_licm_is_inv_inst(struct Ir* ir, int start, int count, int b0, int id) {
    let op = (int)ir.inst_op[id];
    if (op == IR_ADDR_GLOBAL) { return true; }
    let ia = (int)ir.inst_a[id];
    let ib = (int)ir.inst_b[id];
    if (ty_is_float((int)ir.inst_ty[id]) && (op == IR_ADD || op == IR_SUB || op == IR_MUL || op == IR_DIV)) {
        return ir_licm_arg_ok(ir, start, count, b0, ia) && ir_licm_arg_ok(ir, start, count, b0, ib);
    }
    if ((op != IR_ADD && op != IR_SUB && op != IR_MUL && op != IR_SHL) || ty_is_float((int)ir.inst_ty[id])) { return false; }
    return ir_licm_arg_ok(ir, start, count, b0, ia) && ir_licm_arg_ok(ir, start, count, b0, ib);
}

int ir_licm_mark_inv(struct Ir* ir, int start, int count, int b0, int bh) {
    let moved = 0;
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) { return moved; }
        ir.wk_flag[i] = (u64)0;
        let id = start + i;
        let b = (int)ir.inst_blk[id];
        if (b != bh && ir_licm_in_loop(ir, b0, b) && moved < 16 && ir_licm_is_inv_inst(ir, start, count, b0, id)) {
            ir.wk_flag[i] = (u64)1;
            moved += 1;
        }
        i += 1;
    }
    fail_steps("ir licm mark", limit_ir_insts());
    return 0;
}

int ir_licm_clone_arg(struct Ir* ir, int pre, int start, int b0, int v) {
    if (v < start || !ir_licm_in_loop(ir, b0, (int)ir.inst_blk[v]) || (int)ir.wk_flag[v - start] != 0) { return -1; }
    ir.cur_blk = pre;
    let cv = ir_emit(ir, (int)ir.inst_op[v], (int)ir.inst_ty[v], (int)ir.inst_a[v], (int)ir.inst_b[v], (int)ir.inst_c[v]);
    ir.expr_val[v] = (u64)cv;
    return cv;
}

void ir_licm_emit_hoisted(struct Ir* ir, int start, int count, int b0, int pre) {
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) { return; }
        let src = start + i;
        if ((int)ir.wk_flag[i] != 0) {
            let ca = -1;
            let cb = -1;
            let op = (int)ir.inst_op[src];
            if (ir_op_is_bin(op)) {
                ca = ir_licm_clone_arg(ir, pre, start, b0, (int)ir.inst_a[src]);
                cb = ir_licm_clone_arg(ir, pre, start, b0, (int)ir.inst_b[src]);
            }
            let nid = ir_append_remapped(ir, src, pre, start, start + count);
            ir.expr_val[src] = (u64)nid;
            if (ca >= 0) { ir.expr_val[(int)ir.inst_a[src]] = ir.inst_a[src]; }
            if (cb >= 0) { ir.expr_val[(int)ir.inst_b[src]] = ir.inst_b[src]; }
        }
        i += 1;
    }
    fail_steps("ir licm hoist", limit_ir_insts());
}

void ir_opt_licm_fn(struct Ir* ir, int fid) {
    let start = (int)ir.fn_inst_start[fid];
    let count = (int)ir.fn_inst_len[fid];
    let b0 = (int)ir.fn_blk_start[fid];
    let bn = (int)ir.fn_blk_len[fid];
    if (count > limit_eval_stack() || bn > limit_eval_stack()) { return; }
    ir_licm_index_blks(ir, start, count, b0, bn);
    let bh = -1;
    let last = ir_licm_find_loop(ir, start, count, b0, &bh);
    if (last < 0) { return; }
    ir_licm_mark_loop_blks(ir, start, b0, bh, last);
    if (!ir_licm_single_entry(ir, start, count, b0, bh)) { return; }
    let moved = ir_licm_mark_inv(ir, start, count, b0, bh);
    if (moved == 0 || ir.inst_len + count + moved * 3 + 16 >= limit_ir_insts()) { return; }
    let pre = bh - 1;
    let new_start = ir.inst_len;
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) {
            ir.fn_inst_start[fid] = (u64)new_start;
            ir.fn_inst_len[fid] = (u64)(ir.inst_len - new_start);
            return;
        }
        let id = start + i;
        let b = (int)ir.inst_blk[id];
        let op = (int)ir.inst_op[id];
        if (b == pre && op == IR_JMP && (int)ir.inst_a[id] == bh) {
            ir_licm_emit_hoisted(ir, start, count, b0, pre);
        }
        if ((int)ir.wk_flag[i] == 0 && op != IR_NOP) {
            let nid = ir_append_remapped(ir, id, b, start, start + count);
            ir.expr_val[id] = (u64)nid;
        }
        i += 1;
    }
    fail_steps("ir licm fn", limit_ir_insts());
}

void ir_opt_inline_pass(struct Ir* ir) {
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
    fail_steps("ir inline pass", limit_functions());
}

void ir_opt_inline_all(struct Ir* ir) {
    for (_ in 0..2) {
        ir_opt_inline_pass(ir);
    }
}

bool ir_has_self_call(struct Ir* ir, int fid, int start, int count) {
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) { return false; }
        let id = start + i;
        if ((int)ir.inst_op[id] == IR_CALL && (int)ir.inst_a[id] == fid) { return true; }
        i += 1;
    }
    fail_steps("ir self call", limit_ir_insts());
    return false;
}

int ir_tailrec_site_kind(struct Ir* ir, int start, int count, int id, int plen, int* out_other) {
    if (id - plen < start || (int)ir.inst_b[id] != plen) { return 0; }
    let blk = (int)ir.inst_blk[id];
    for (k in 0..4) {
        if (k < plen) {
            let aid = id - plen + k;
            if ((int)ir.inst_blk[aid] != blk || (int)ir.inst_op[aid] != IR_ARG || (int)ir.inst_a[aid] != k) { return 0; }
        }
    }
    if (id + 1 < start + count && (int)ir.inst_blk[id + 1] == blk && (int)ir.inst_op[id + 1] == IR_RET && (int)ir.inst_a[id + 1] == id) {
        *out_other = -1;
        return 1;
    }
    if (id + 2 >= start + count || (int)ir.inst_blk[id + 1] != blk || (int)ir.inst_blk[id + 2] != blk) { return 0; }
    if ((int)ir.inst_op[id + 1] != IR_ADD || (int)ir.inst_op[id + 2] != IR_RET || (int)ir.inst_a[id + 2] != id + 1) { return 0; }
    if (ty_is_float((int)ir.inst_ty[id + 1])) { return 0; }
    let aa = (int)ir.inst_a[id + 1];
    let ab = (int)ir.inst_b[id + 1];
    if (aa == id && ab < id - plen) { *out_other = ab; return 2; }
    if (ab == id && aa < id - plen) { *out_other = aa; return 2; }
    return 0;
}

bool ir_fn_pure_for_acc(struct Ir* ir, int fid, int start, int count) {
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) { return true; }
        let id = start + i;
        let op = (int)ir.inst_op[id];
        if (op == IR_STORE_MEM || op == IR_STORE_VOL || op == IR_LOAD_VOL || op == IR_INTRINSIC || op == IR_CALL_IND) { return false; }
        if (op == IR_CALL && (int)ir.inst_a[id] != fid && (int)ir.inst_io[id] != 0) { return false; }
        i += 1;
    }
    fail_steps("ir pure acc", limit_ir_insts());
    return false;
}

bool ir_tailrec_check(struct Ir* ir, int fid, int start, int count, int plen, int* out_acc) {
    *out_acc = 0;
    let tail_sites = 0;
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) { return tail_sites > 0 && (*out_acc == 0 || ir_fn_pure_for_acc(ir, fid, start, count)); }
        let id = start + i;
        let op = (int)ir.inst_op[id];
        if (op == IR_ADDR_LOCAL) { return false; }
        if (op == IR_CALL && (int)ir.inst_a[id] == fid) {
            let other = -1;
            let kind = ir_tailrec_site_kind(ir, start, count, id, plen, &other);
            if (kind == 1) { tail_sites += 1; i += 1; }
            if (kind == 2) { *out_acc = 1; tail_sites += 1; i += 2; }
        }
        i += 1;
    }
    fail_steps("ir tailrec chk", limit_ir_insts());
    return false;
}

int ir_tailrec_clone_locals(struct Ast* ast, int fid, int plen) {
    let l0 = (int)ast.fn_local_start[fid];
    let nloc = (int)ast.fn_local_len[fid];
    let nl0 = ast.local_len;
    for (i in 0..limit_locals()) {
        if (i >= nloc) { break; }
        let dst = ast.local_len;
        ast.local_file[dst] = ast.local_file[l0 + i];
        ast.local_start[dst] = ast.local_start[l0 + i];
        ast.local_end[dst] = ast.local_end[l0 + i];
        ast.local_type[dst] = ast.local_type[l0 + i];
        ast.local_offset[dst] = ast.local_offset[l0 + i];
        ast.local_scope[dst] = ast.local_scope[l0 + i];
        ast.local_len += 1;
    }
    let acc_lid = ast.local_len;
    ast.local_type[acc_lid] = (u64)ty_int();
    ast.local_len += 1;
    let pstart = (int)ast.fn_param_start[fid];
    for (pi in 0..4) {
        if (pi < plen) {
            let plid = nl0 + ((int)ast.param_local[pstart + pi] - l0);
            ast.param_local[pstart + pi] = (u64)plid;
            ast.local_type[ast.local_len] = ast.local_type[plid];
            ast.local_len += 1;
        }
    }
    ast.fn_local_start[fid] = (u64)nl0;
    ast.fn_local_len[fid] = (u64)(ast.local_len - nl0);
    return nl0;
}

int ir_tailrec_emit_call(struct Ir* ir, int fid, int start, int count, int id, int acc_lid, int b, int nb0) {
    let ast = ir.ast;
    let plen = (int)ast.fn_param_len[fid];
    let pstart = (int)ast.fn_param_start[fid];
    let other = -1;
    let kind = ir_tailrec_site_kind(ir, start, count, id, plen, &other);
    ir.cur_blk = b;
    let acc_first = kind == 2 && other >= start && (int)ir.inst_op[other] == IR_LOAD_LOCAL;
    if (acc_first) {
        let ac = ir_emit(ir, IR_LOAD_LOCAL, ty_int(), acc_lid, 0, 0);
        let ad = ir_emit(ir, IR_ADD, ty_int(), ac, ir_remap_ssa(ir, start, start + count, other), 0);
        let _sa = ir_emit(ir, IR_STORE_LOCAL, ty_int(), acc_lid, ad, 0);
    }
    for (k in 0..4) {
        if (k < plen) {
            let av = ir_remap_ssa(ir, start, start + count, (int)ir.inst_b[id - plen + k]);
            let tlid = acc_lid + 1 + k;
            if (plen == 1) { tlid = (int)ast.param_local[pstart]; }
            let pty = (int)ast.local_type[tlid];
            if (ast_type_size(ast, pty) < 8) { av = ir_emit(ir, IR_CAST, ir_storage_ty(pty), av, ty_int(), 0); }
            let _st = ir_emit(ir, IR_STORE_LOCAL, pty, tlid, av, 0);
        }
    }
    if (plen > 1) {
        for (k in 0..4) {
            if (k < plen) {
                let plid = (int)ast.param_local[pstart + k];
                let tv = ir_emit(ir, IR_LOAD_LOCAL, (int)ast.local_type[plid], acc_lid + 1 + k, 0, 0);
                let _sp = ir_emit(ir, IR_STORE_LOCAL, (int)ast.local_type[plid], plid, tv, 0);
            }
        }
    }
    if (kind == 2 && !acc_first) {
        let ac = ir_emit(ir, IR_LOAD_LOCAL, ty_int(), acc_lid, 0, 0);
        let ad = ir_emit(ir, IR_ADD, ty_int(), ac, ir_remap_ssa(ir, start, start + count, other), 0);
        let _sa = ir_emit(ir, IR_STORE_LOCAL, ty_int(), acc_lid, ad, 0);
    }
    let _j = ir_emit(ir, IR_JMP, 0, nb0 + 1, 0, 0);
    return kind + 1;
}

int ir_tailrec_emit_step(struct Ir* ir, int fid, int start, int count, int i, int l0, int nl0, int acc_lid, int uses_acc, int b0, int nb0) {
    let id = start + i;
    let op = (int)ir.inst_op[id];
    let b = nb0 + 1 + ((int)ir.inst_blk[id] - b0);
    let ast = ir.ast;
    let plen = (int)ast.fn_param_len[fid];
    if (op == IR_ARG) {
        let k = plen - (int)ir.inst_a[id];
        let cid = id + k;
        if (k >= 1 && k <= 4 && i + k < count && (int)ir.inst_blk[cid] == (int)ir.inst_blk[id] && (int)ir.inst_op[cid] == IR_CALL && (int)ir.inst_a[cid] == fid) {
            let d = -1;
            if (ir_tailrec_site_kind(ir, start, count, cid, plen, &d) > 0) { return 1; }
        }
    }
    if (op == IR_CALL && (int)ir.inst_a[id] == fid) {
        let d = -1;
        if (ir_tailrec_site_kind(ir, start, count, id, plen, &d) > 0) {
            return ir_tailrec_emit_call(ir, fid, start, count, id, acc_lid, b, nb0);
        }
    }
    if (op == IR_RET && uses_acc != 0 && (int)ir.inst_a[id] >= 0) {
        ir.cur_blk = b;
        let ac = ir_emit(ir, IR_LOAD_LOCAL, ty_int(), acc_lid, 0, 0);
        let sum = ir_emit(ir, IR_ADD, ty_int(), ac, ir_remap_ssa(ir, start, start + count, (int)ir.inst_a[id]), 0);
        let nid = ir_emit(ir, IR_RET, 0, sum, 0, 0);
        ir.expr_val[id] = (u64)nid;
        return 1;
    }
    if (op == IR_NOP) { return 1; }
    let nid = ir_append_remapped(ir, id, b, start, start + count);
    if (op == IR_LOAD_LOCAL || op == IR_STORE_LOCAL) { ir.inst_a[nid] = (u64)(nl0 + ((int)ir.inst_a[nid] - l0)); }
    if (op == IR_JMP) { ir.inst_a[nid] = (u64)(nb0 + 1 + ((int)ir.inst_a[nid] - b0)); }
    if (op == IR_BR) {
        ir.inst_b[nid] = (u64)(nb0 + 1 + ((int)ir.inst_b[nid] - b0));
        ir.inst_c[nid] = (u64)(nb0 + 1 + ((int)ir.inst_c[nid] - b0));
    }
    ir.expr_val[id] = (u64)nid;
    return 1;
}

void ir_opt_tailrec_fn(struct Ir* ir, int fid) {
    let ast = ir.ast;
    let plen = (int)ast.fn_param_len[fid];
    let ret_ty = (int)ast.fn_ret[fid];
    if (plen < 1 || plen > 4 || ty_base(ret_ty) == 10 || ty_is_float(ret_ty)) { return; }
    let start = (int)ir.fn_inst_start[fid];
    let count = (int)ir.fn_inst_len[fid];
    if (!ir_has_self_call(ir, fid, start, count)) { return; }
    let uses_acc = 0;
    if (!ir_tailrec_check(ir, fid, start, count, plen, &uses_acc)) { return; }
    let l0 = (int)ast.fn_local_start[fid];
    let nloc = (int)ast.fn_local_len[fid];
    let b0 = (int)ir.fn_blk_start[fid];
    let bn = (int)ir.fn_blk_len[fid];
    if (ast.local_len + nloc + 6 >= limit_locals() || ir.blk_len + bn + 2 >= limit_ir_blocks() || ir.inst_len + count * 2 + 32 >= limit_ir_insts()) { return; }
    let nl0 = ir_tailrec_clone_locals(ast, fid, plen);
    let acc_lid = nl0 + nloc;
    let nb0 = ir.blk_len;
    ir.blk_len += bn + 1;
    let new_start = ir.inst_len;
    ir.cur_blk = nb0;
    let zc = ir_emit(ir, IR_CONST, ty_int(), 0, 0, 0);
    let _zs = ir_emit(ir, IR_STORE_LOCAL, ty_int(), acc_lid, zc, 0);
    let _zj = ir_emit(ir, IR_JMP, 0, nb0 + 1, 0, 0);
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) {
            ir.fn_blk_start[fid] = (u64)nb0;
            ir.fn_blk_len[fid] = (u64)(bn + 1);
            ir.fn_inst_start[fid] = (u64)new_start;
            ir.fn_inst_len[fid] = (u64)(ir.inst_len - new_start);
            ir_opt_fn(ir, fid);
            return;
        }
        i += ir_tailrec_emit_step(ir, fid, start, count, i, l0, nl0, acc_lid, uses_acc, b0, nb0);
    }
    fail_steps("ir tailrec fn", limit_ir_insts());
}

bool ir_entry_has_pred(struct Ir* ir, int start, int count, int b_entry) {
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) { return false; }
        let id = start + i;
        let op = (int)ir.inst_op[id];
        if (op == IR_JMP && (int)ir.inst_a[id] == b_entry) { return true; }
        if (op == IR_BR && ((int)ir.inst_b[id] == b_entry || (int)ir.inst_c[id] == b_entry)) { return true; }
        i += 1;
    }
    fail_steps("ir entry pred", limit_ir_insts());
    return true;
}

void ir_const_locals_init(struct Ir* ir, int fid, int l0, int nloc) {
    let ast = ir.ast;
    for (s in 0..limit_eval_stack()) {
        if (s >= nloc) { break; }
        ir.wk_kind[s] = (u64)0;
        ir.wk_id[s] = (u64)0;
        let lty = (int)ast.local_type[l0 + s];
        if (ty_is_float(lty) || ast_type_size(ast, lty) > 8) { ir.wk_flag[s] = (u64)1; }
        else { ir.wk_flag[s] = (u64)0; }
    }
    let pstart = (int)ast.fn_param_start[fid];
    let plen = (int)ast.fn_param_len[fid];
    for (pi in 0..16) {
        if (pi < plen) {
            let ps = (int)ast.param_local[pstart + pi] - l0;
            if (ps >= 0 && ps < nloc) { ir.wk_flag[ps] = (u64)1; }
        }
    }
}

void ir_const_locals_scan_one(struct Ir* ir, int id, int l0, int nloc, int b_entry) {
    let op = (int)ir.inst_op[id];
    let s = (int)ir.inst_a[id] - l0;
    if (s < 0 || s >= nloc) { return; }
    if (op == IR_ADDR_LOCAL) { ir.wk_flag[s] = (u64)1; }
    if (op == IR_LOAD_LOCAL && (int)ir.wk_kind[s] == 0) { ir.wk_flag[s] = (u64)1; }
    if (op == IR_STORE_LOCAL) {
        ir.wk_kind[s] = ir.wk_kind[s] + (u64)1;
        ir.wk_id[s] = (u64)id;
        if ((int)ir.inst_blk[id] != b_entry) { ir.wk_flag[s] = (u64)1; }
    }
}

void ir_const_locals_scan(struct Ir* ir, int start, int count, int l0, int nloc, int b_entry) {
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) { return; }
        ir_const_locals_scan_one(ir, start + i, l0, nloc, b_entry);
        i += 1;
    }
    fail_steps("ir const loc scan", limit_ir_insts());
}

void ir_const_locals_rw_one(struct Ir* ir, int id, int l0, int nloc) {
    if ((int)ir.inst_op[id] != IR_LOAD_LOCAL) { return; }
    let lid = (int)ir.inst_a[id];
    let s = lid - l0;
    if (s < 0 || s >= nloc || (int)ir.wk_flag[s] != 0 || (int)ir.wk_kind[s] != 1) { return; }
    let st = (int)ir.wk_id[s];
    let v = ir_chase_copy(ir, (int)ir.inst_b[st]);
    if (v < 0 || (int)ir.inst_op[v] != IR_CONST) { return; }
    let raw = ir.inst_a[v];
    let lty = (int)ir.ast.local_type[lid];
    if (!ty_is_ptr(lty)) { raw = ir_narrow_const(ty_base(ir_storage_ty(lty)), raw); }
    ir.inst_op[id] = (u8)IR_CONST;
    ir.inst_a[id] = raw;
    ir.inst_b[id] = (u64)0;
    ir.inst_c[id] = (u64)0;
}

void ir_const_locals_rewrite(struct Ir* ir, int start, int count, int l0, int nloc) {
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) { return; }
        ir_const_locals_rw_one(ir, start + i, l0, nloc);
        i += 1;
    }
    fail_steps("ir const loc rw", limit_ir_insts());
}

void ir_opt_const_locals_fn(struct Ir* ir, int fid) {
    let ast = ir.ast;
    let start = (int)ir.fn_inst_start[fid];
    let count = (int)ir.fn_inst_len[fid];
    let l0 = (int)ast.fn_local_start[fid];
    let nloc = (int)ast.fn_local_len[fid];
    if (count == 0 || nloc <= 0 || nloc >= limit_eval_stack()) { return; }
    let b_entry = (int)ir.inst_blk[start];
    if (ir_entry_has_pred(ir, start, count, b_entry)) { return; }
    ir_const_locals_init(ir, fid, l0, nloc);
    ir_const_locals_scan(ir, start, count, l0, nloc, b_entry);
    ir_const_locals_rewrite(ir, start, count, l0, nloc);
    for (s in 0..limit_eval_stack()) {
        if (s >= nloc) { return; }
        if ((int)ir.wk_flag[s] == 0 && (int)ir.wk_kind[s] == 1) {
            let st = (int)ir.wk_id[s];
            let v = ir_chase_copy(ir, (int)ir.inst_b[st]);
            if (v >= 0 && (int)ir.inst_op[v] == IR_CONST) { ir.inst_op[st] = (u8)IR_NOP; }
        }
    }
}

int ir_next_in_blk(struct Ir* ir, int end_i, int id) {
    let blk = (int)ir.inst_blk[id];
    let j = id + 1;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (j >= end_i || (int)ir.inst_blk[j] != blk) { return -1; }
        if ((int)ir.inst_op[j] != IR_NOP) { return j; }
        j += 1;
    }
    fail_steps("ir next in blk", limit_ir_insts());
    return -1;
}

bool ir_bool_join_arg_ok(struct Ir* ir, int end_i, int id, int join) {
    let t = ir_next_in_blk(ir, end_i, id);
    if (t < 0) { return false; }
    let op = (int)ir.inst_op[t];
    if (op == IR_JMP) { return (int)ir.inst_a[t] == join; }
    if (op != IR_BR || (int)ir.inst_op[(int)ir.inst_b[id]] != IR_CONST) { return false; }
    return ((int)ir.inst_b[t] == join) != ((int)ir.inst_c[t] == join);
}

bool ir_bool_join_edges_ok(struct Ir* ir, int start, int count, int join) {
    let args = 0;
    let edges = 0;
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) { return args > 0 && args == edges; }
        let id = start + i;
        let op = (int)ir.inst_op[id];
        if (op == IR_BLK_ARG && (int)ir.inst_a[id] == join) {
            if (!ir_bool_join_arg_ok(ir, start + count, id, join)) { return false; }
            args += 1;
        }
        if (op == IR_JMP && (int)ir.inst_a[id] == join) { edges += 1; }
        if (op == IR_BR && ((int)ir.inst_b[id] == join || (int)ir.inst_c[id] == join)) { edges += 1; }
        i += 1;
    }
    fail_steps("ir bool edges", limit_ir_insts());
    return false;
}

int ir_bool_join_br(struct Ir* ir, int start, int count, int param_id) {
    let join = (int)ir.inst_blk[param_id];
    if (param_id > start && (int)ir.inst_blk[param_id - 1] == join) { return -1; }
    let br = ir_next_in_blk(ir, start + count, param_id);
    if (br < 0 || (int)ir.inst_op[br] != IR_BR || (int)ir.inst_a[br] != param_id) { return -1; }
    if ((int)ir.inst_b[br] == join || (int)ir.inst_c[br] == join || !ir_const_single_use(ir, start, count, param_id)) { return -1; }
    if (!ir_bool_join_edges_ok(ir, start, count, join)) { return -1; }
    return br;
}

int ir_bool_cond_source(struct Ir* ir, int v) {
    if ((int)ir.inst_op[v] != IR_CMP || (int)ir.inst_c[v] != 28) { return v; }
    let rhs = (int)ir.inst_b[v];
    if ((int)ir.inst_op[rhs] != IR_CONST || (int)ir.inst_a[rhs] != 0) { return v; }
    return (int)ir.inst_a[v];
}

void ir_thread_bool_arg(struct Ir* ir, int end_i, int id, int join, int bt, int bf) {
    let v = (int)ir.inst_b[id];
    let t = ir_next_in_blk(ir, end_i, id);
    let known = (int)ir.inst_op[v] == IR_CONST;
    let dest = bf;
    if (known && (int)ir.inst_a[v] != 0) { dest = bt; }
    ir.inst_op[id] = (u8)IR_NOP;
    if ((int)ir.inst_op[t] == IR_BR) {
        if ((int)ir.inst_b[t] == join) { ir.inst_b[t] = (u64)dest; } else { ir.inst_c[t] = (u64)dest; }
        return;
    }
    if (known) { ir.inst_a[t] = (u64)dest; return; }
    ir.inst_op[t] = (u8)IR_BR;
    ir.inst_a[t] = (u64)ir_bool_cond_source(ir, v);
    ir.inst_b[t] = (u64)bt;
    ir.inst_c[t] = (u64)bf;
}

void ir_thread_bool_args(struct Ir* ir, int start, int count, int join, int br) {
    let bt = (int)ir.inst_b[br];
    let bf = (int)ir.inst_c[br];
    for (i in 0..count) {
        let id = start + i;
        if ((int)ir.inst_op[id] == IR_BLK_ARG && (int)ir.inst_a[id] == join) { ir_thread_bool_arg(ir, start + count, id, join, bt, bf); }
    }
}

bool ir_thread_bool_joins(struct Ir* ir, int start, int count) {
    let changed = false;
    let p = count - 1;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (p < 0) { return changed; }
        let br = -1;
        if ((int)ir.inst_op[start + p] == IR_BLK_PARAM) { br = ir_bool_join_br(ir, start, count, start + p); }
        if (br >= 0) {
            ir_thread_bool_args(ir, start, count, (int)ir.inst_blk[start + p], br);
            ir.inst_op[start + p] = (u8)IR_NOP;
            ir.inst_op[br] = (u8)IR_NOP;
            changed = true;
        }
        p -= 1;
    }
    fail_steps("ir thread bool", limit_ir_insts());
    return changed;
}

bool ir_all_nops(struct Ir* ir, int from_i, int end_i) {
    let j = from_i;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (j >= end_i) { return true; }
        if ((int)ir.inst_op[j] != IR_NOP) { return false; }
        j += 1;
    }
    fail_steps("ir all nops", limit_ir_insts());
    return false;
}

void ir_hoist_br_to_cmp(struct Ir* ir, int start, int id) {
    let cmp = (int)ir.inst_a[id];
    if (cmp < start || cmp + 1 >= id || (int)ir.inst_op[cmp] != IR_CMP || (int)ir.inst_blk[cmp] != (int)ir.inst_blk[id]) { return; }
    let to = cmp + 1;
    if (!ir_all_nops(ir, to, id)) { return; }
    ir.inst_op[to] = (u8)IR_BR;
    ir.inst_ty[to] = ir.inst_ty[id];
    ir.inst_a[to] = ir.inst_a[id];
    ir.inst_b[to] = ir.inst_b[id];
    ir.inst_c[to] = ir.inst_c[id];
    ir.inst_io[to] = (u32)0;
    ir.inst_mem[to] = (u32)0;
    ir.inst_op[id] = (u8)IR_NOP;
}

void ir_opt_tidy_fn(struct Ir* ir, int fid) {
    let start = (int)ir.fn_inst_start[fid];
    let count = (int)ir.fn_inst_len[fid];
    let i = count - 1;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i < 0) { return; }
        let id = start + i;
        if ((int)ir.inst_op[id] == IR_BR) { ir_hoist_br_to_cmp(ir, start, id); }
        if ((int)ir.inst_op[id] == IR_NOP && i + 1 < count) { ir.inst_blk[id] = ir.inst_blk[id + 1]; }
        i -= 1;
    }
    fail_steps("ir tidy fn", limit_ir_insts());
}

void ir_opt_thread_fn(struct Ir* ir, int fid) {
    let start = (int)ir.fn_inst_start[fid];
    let count = (int)ir.fn_inst_len[fid];
    if (ir_thread_bool_joins(ir, start, count)) {
        ir_opt_dce_fn(ir, start, count);
        ir_opt_tidy_fn(ir, fid);
    }
}

void ir_mark_read_locals(struct Ir* ir, int start, int count, int l0, int nloc) {
    for (k in 0..nloc) { ir.wk_flag[k] = (u64)0; }
    for (i in 0..count) {
        let op = (int)ir.inst_op[start + i];
        if (op == IR_LOAD_LOCAL || op == IR_ADDR_LOCAL) { ir.wk_flag[(int)ir.inst_a[start + i] - l0] = (u64)1; }
    }
}

int ir_drop_dead_stores(struct Ir* ir, int start, int count, int l0) {
    let dead = 0;
    for (i in 0..count) {
        let id = start + i;
        if ((int)ir.inst_op[id] == IR_STORE_LOCAL && (int)ir.wk_flag[(int)ir.inst_a[id] - l0] == 0) {
            ir.inst_op[id] = (u8)IR_NOP;
            dead += 1;
        }
    }
    return dead;
}

void ir_opt_dead_stores_fn(struct Ir* ir, int fid) {
    let start = (int)ir.fn_inst_start[fid];
    let count = (int)ir.fn_inst_len[fid];
    let l0 = (int)ir.ast.fn_local_start[fid];
    let nloc = (int)ir.ast.fn_local_len[fid];
    if (nloc > limit_eval_stack()) { return; }
    ir_mark_read_locals(ir, start, count, l0, nloc);
    if (ir_drop_dead_stores(ir, start, count, l0) > 0) { ir_opt_dce_fn(ir, start, count); }
}

void ir_opt_all_pass2(struct Ir* ir) {
    let i = 0;
    let steps = 0;
    while (steps < limit_functions()) {
        steps += 1;
        if (i >= ir.ast.fn_len) { return; }
        if ((int)ir.ast.fn_is_extern[i] == 0) {
            ir_opt_thread_fn(ir, i);
            ir_opt_const_locals_fn(ir, i);
            ir_opt_fn(ir, i);
            ir_opt_licm_fn(ir, i);
            ir_opt_fn(ir, i);
            ir_opt_tailrec_fn(ir, i);
            ir_opt_dead_stores_fn(ir, i);
            ir_opt_tidy_fn(ir, i);
        }
        i += 1;
    }
    fail_steps("ir opt all p2", limit_functions());
}

void ir_opt_all(struct Ir* ir) {
    let i = 0;
    let steps = 0;
    while (steps < limit_functions()) {
        steps += 1;
        if (i >= ir.ast.fn_len) {
            ir_opt_inline_all(ir);
            ir_opt_all_pass2(ir);
            return;
        }
        if ((int)ir.ast.fn_is_extern[i] == 0) {
            ir_opt_fn(ir, i);
        }
        i += 1;
    }
    fail_steps("ir opt all", limit_functions());
}