bool a64_loc_is_d(int loc) {
    return loc >= 64 && loc < 96;
}

int a64_val_loc(struct Arm64* a, int id) {
    let ir = a.ir;
    if ((int)ir.inst_op[id] == IR_LOAD_LOCAL && (int)a.val_skip[id] == 1) {
        return (int)a.local_reg[(int)ir.inst_a[id]];
    }
    return (int)a.val_reg[id];
}

void a64_fmov_dd(struct Arm64* a, int dd, int dn) {
    if (dd == dn) { return; }
    a64_u32(a, (u32)0x1E604000 | ((u32)(dn & 31) << (u32)5) | (u32)(dd & 31));
}

void a64_ldr_d(struct Arm64* a, int dt, int rn) {
    a64_u32(a, (u32)0xFD400000 | ((u32)(rn & 31) << (u32)5) | (u32)(dt & 31));
}

void a64_str_d(struct Arm64* a, int dt, int rn) {
    a64_u32(a, (u32)0xFD000000 | ((u32)(rn & 31) << (u32)5) | (u32)(dt & 31));
}

void a64_ldr_d_sp_any(struct Arm64* a, int dt, int off) {
    if (off >= 0 && off < 32760 && (off & 7) == 0) {
        a64_u32(a, (u32)0xFD4003E0 | ((u32)(off / 8) << (u32)10) | (u32)(dt & 31));
        return;
    }
    a64_add_sp_any(a, 16, off);
    a64_ldr_d(a, dt, 16);
}

void a64_str_d_sp_any(struct Arm64* a, int dt, int off) {
    if (off >= 0 && off < 32760 && (off & 7) == 0) {
        a64_u32(a, (u32)0xFD0003E0 | ((u32)(off / 8) << (u32)10) | (u32)(dt & 31));
        return;
    }
    a64_add_sp_any(a, 16, off);
    a64_str_d(a, dt, 16);
}

void a64_emit_saved_d_regs(struct Arm64* a, bool is_load) {
    for (k in 0..4) {
        let p = k * 2;
        if (p >= a.cur_fsaved) { return; }
        let off = a.cur_out_bytes + (a.cur_saved + p) * 8;
        if (off <= 504) {
            let base = (u32)0x6D0003E0;
            if (is_load) { base = (u32)0x6D4003E0; }
            a64_u32(a, base | ((u32)(off / 8) << (u32)15) | ((u32)(9 + p) << (u32)10) | (u32)(8 + p));
        } else if (is_load) {
            a64_ldr_d_sp_any(a, 8 + p, off);
            a64_ldr_d_sp_any(a, 9 + p, off + 8);
        } else {
            a64_str_d_sp_any(a, 8 + p, off);
            a64_str_d_sp_any(a, 9 + p, off + 8);
        }
    }
}

int a64_f64_imm8(int bits) {
    if ((bits & 281474976710655) != 0) { return -1; }
    let top = (bits >> 48) & 65535;
    let mid = (top >> 6) & 255;
    let hi = (top >> 14) & 1;
    if (mid == 255 && hi == 0) { return ((top >> 8) & 128) | 64 | (top & 63); }
    if (mid == 0 && hi == 1) { return ((top >> 8) & 128) | (top & 63); }
    return -1;
}

void a64_load_const_d(struct Arm64* a, int dd, int bits) {
    if (bits == 0) { a64_fmov_dx(a, dd, 31); return; }
    let imm8 = a64_f64_imm8(bits);
    if (imm8 >= 0) {
        a64_u32(a, (u32)0x1E601000 | ((u32)imm8 << (u32)13) | (u32)(dd & 31));
        return;
    }
    a64_mov_imm(a, 16, bits);
    a64_fmov_dx(a, dd, 16);
}

int a64_load_d(struct Arm64* a, int id, int scratch) {
    let skip = (int)a.val_skip[id];
    if ((int)a.ir.inst_op[id] == IR_CONST && (skip == 2 || skip == 3)) {
        a64_load_const_d(a, scratch, (int)a.ir.inst_a[id]);
        return scratch;
    }
    let loc = a64_val_loc(a, id);
    if (a64_loc_is_d(loc)) { return loc - 64; }
    if (loc >= 9) { a64_fmov_dx(a, scratch, loc); return scratch; }
    a64_ldr_d_sp_any(a, scratch, (int)a.val_slot[id]);
    return scratch;
}

int a64_dst_d(struct Arm64* a, int id, int fused) {
    if (fused >= 19) {
        if (a64_loc_is_d(fused)) { return fused - 64; }
        return 0;
    }
    let loc = (int)a.val_reg[id];
    if (a64_loc_is_d(loc)) { return loc - 64; }
    return 0;
}

void a64_mov_loc_d(struct Arm64* a, int loc, int dn) {
    if (a64_loc_is_d(loc)) { a64_fmov_dd(a, loc - 64, dn); return; }
    a64_fmov_xd(a, loc, dn);
}

int a64_finish_dst_d(struct Arm64* a, int id, int fused, int dn) {
    if (fused >= 19) { a64_mov_loc_d(a, fused, dn); return 2; }
    let loc = (int)a.val_reg[id];
    if (loc >= 9) { a64_mov_loc_d(a, loc, dn); return 1; }
    if ((int)a.val_use[id] == 0) { return 1; }
    a64_str_d_sp_any(a, dn, (int)a.val_slot[id]);
    return 1;
}

void a64_emit_fcmp(struct Arm64* a, int id) {
    let dn = a64_load_d(a, (int)a.ir.inst_a[id], 0);
    a64_fcmp(a, dn, a64_load_d(a, (int)a.ir.inst_b[id], 1));
}

void a64_emit_f64_mem(struct Arm64* a, int addr, int dt, bool is_load) {
    let ir = a.ir;
    let ask = (int)a.val_skip[addr];
    if (ask != 4 && ask != 5) {
        let rp = a64_load_op(a, addr, 0);
        if (is_load) { a64_ldr_d(a, dt, rp); } else { a64_str_d(a, dt, rp); }
        return;
    }
    let idx = (int)ir.inst_b[addr];
    let base = (u32)0xFC206800;
    if (ask == 5) { idx = (int)ir.inst_a[idx]; base = (u32)0xFC207800; }
    if (is_load) { base = base | (u32)0x00400000; }
    let rn = a64_load_op(a, (int)ir.inst_a[addr], 0);
    a64_fop_dd(a, base, dt, rn, a64_load_op(a, idx, 1));
}

int a64_emit_f64_load_local(struct Arm64* a, int id, int fused) {
    let lid = (int)a.ir.inst_a[id];
    let lreg = (int)a.local_reg[lid];
    if (a64_loc_is_d(lreg)) { return a64_finish_dst_d(a, id, fused, lreg - 64); }
    let dd = a64_dst_d(a, id, fused);
    if (lreg >= 19) { a64_fmov_dx(a, dd, lreg); }
    else { a64_ldr_d_sp_any(a, dd, (int)a.local_slot[lid]); }
    return a64_finish_dst_d(a, id, fused, dd);
}

void a64_emit_f64_store_local(struct Arm64* a, int lid, int val) {
    let lreg = (int)a.local_reg[lid];
    if (lreg >= 19) { a64_mov_loc_d(a, lreg, a64_load_d(a, val, a64_dst_d(a, val, lreg))); return; }
    a64_str_d_sp_any(a, a64_load_d(a, val, 0), (int)a.local_slot[lid]);
}

int a64_emit_f64_bin(struct Arm64* a, int op, int id, int fused) {
    let dn = a64_load_d(a, (int)a.ir.inst_a[id], 0);
    let dm = a64_load_d(a, (int)a.ir.inst_b[id], 1);
    let dd = a64_dst_d(a, id, fused);
    if (op == IR_ADD) { a64_fop_dd(a, (u32)0x1E602800, dd, dn, dm); }
    if (op == IR_SUB) { a64_fop_dd(a, (u32)0x1E603800, dd, dn, dm); }
    if (op == IR_MUL) { a64_fop_dd(a, (u32)0x1E600800, dd, dn, dm); }
    if (op == IR_DIV) { a64_fop_dd(a, (u32)0x1E601800, dd, dn, dm); }
    return a64_finish_dst_d(a, id, fused, dd);
}

int a64_emit_f64_unary(struct Arm64* a, int op, int id, int fused) {
    let ir = a.ir;
    let ia = (int)ir.inst_a[id];
    let dd = a64_dst_d(a, id, fused);
    if (op == IR_LOAD_MEM || op == IR_LOAD_VOL) {
        a64_emit_f64_mem(a, ia, dd, true);
        return a64_finish_dst_d(a, id, fused, dd);
    }
    if (op == IR_CONST) {
        a64_load_const_d(a, dd, ia);
        return a64_finish_dst_d(a, id, fused, dd);
    }
    if (op == IR_CAST && !ty_is_float((int)ir.inst_b[id])) {
        let cvt = (u32)0x9E630000;
        if (ty_is_signed((int)ir.inst_b[id])) { cvt = (u32)0x9E620000; }
        a64_u32(a, cvt | ((u32)(a64_load_op(a, ia, 0) & 31) << (u32)5) | (u32)dd);
        return a64_finish_dst_d(a, id, fused, dd);
    }
    let dn = a64_load_d(a, ia, dd);
    if (op == IR_NEG) {
        a64_u32(a, (u32)0x1E614000 | ((u32)dn << (u32)5) | (u32)dd);
        dn = dd;
    }
    return a64_finish_dst_d(a, id, fused, dn);
}

bool a64_is_f64_unary(struct Arm64* a, int op, int id) {
    if (!ty_is_float((int)a.ir.inst_ty[id])) { return false; }
    return op == IR_NEG || op == IR_COPY || op == IR_CONST || op == IR_CAST || op == IR_LOAD_MEM || op == IR_LOAD_VOL;
}
