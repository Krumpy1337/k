int x_ir_rt_id_for_fn(struct X64* x, int fid) {
    let ff = (int)x.ast.fn_file[fid];
    let fs = (int)x.ast.fn_start[fid];
    let fe = (int)x.ast.fn_end[fid];
    if (span_is_text(x.files, ff, fs, fe, "k_rt_reserve")) { return 0; }
    if (span_is_text(x.files, ff, fs, fe, "k_rt_argc")) { return 1; }
    if (span_is_text(x.files, ff, fs, fe, "k_rt_argv")) { return 2; }
    if (span_is_text(x.files, ff, fs, fe, "k_rt_read_file")) { return 3; }
    if (span_is_text(x.files, ff, fs, fe, "k_rt_write_file")) { return 4; }
    if (span_is_text(x.files, ff, fs, fe, "k_rt_write")) { return 5; }
    if (span_is_text(x.files, ff, fs, fe, "k_rt_exit")) { return 6; }
    if (span_is_text(x.files, ff, fs, fe, "k_rt_panic")) { return 7; }
    if (span_is_text(x.files, ff, fs, fe, "k_rt_dlopen")) { return 8; }
    if (span_is_text(x.files, ff, fs, fe, "k_rt_dlsym")) { return 9; }
    if (span_is_text(x.files, ff, fs, fe, "k_rt_syscall")) { return 10; }
    return -1;
}

void x_ir_load_val(struct X64* x, int id, int reg) {
    let ir = x.ir;
    let op = (int)ir.inst_op[id];
    let vr = (int)x.val_reg[id];
    if (vr == 254) { x_mov_rr(x, reg, 0); return; }
    if (vr == 253) { x_mov_rr(x, reg, 11); return; }
    if (vr >= 3 && vr <= 15) { x_mov_rr(x, reg, vr); return; }
    if (vr >= 230 && vr <= 245) { x_mov_rr(x, reg, vr - 230); return; }
    if (vr >= 202 && vr <= 213) { x_movq_r_xmm(x, reg, vr - 200); return; }
    if (op == IR_CONST && (int)x.val_skip[id] == 2) {
        x_mov_ri64(x, reg, (int)ir.inst_a[id]);
        return;
    }
    if (op == IR_LOAD_LOCAL && (int)x.val_skip[id] == 1) {
        let lid = (int)ir.inst_a[id];
        if ((int)x.local_reg[lid] != 0) { x_mov_rr(x, reg, (int)x.local_reg[lid]); return; }
        if ((int)x.local_xmm[lid] != 0) { x_movq_r_xmm(x, reg, (int)x.local_xmm[lid]); return; }
    }
    let slot = (int)x.val_slot[id];
    if (x.slot_in_rax_end == x.code_len && x.slot_in_rax == slot) { x_mov_rr(x, reg, 0); return; }
    x_mov_rbp_load_r(x, reg, 8, false, 0 - slot);
}

int x_ir_store_rax(struct X64* x, int id) {
    let vr = (int)x.val_reg[id];
    if (vr == 254 || vr == 252) { return 1; }
    if (vr == 253) { x_mov_rr(x, 11, 0); return 1; }
    if (vr >= 202 && vr <= 213) { x_movapd_xx(x, vr - 200, 0); return 2; }
    if (vr > 0) {
        x_mov_rr(x, vr, 0);
        return 2;
    }
    if ((int)x.val_use[id] > 0) {
        x_mov_rbp_store(x, 8, 0 - (int)x.val_slot[id]);
        x.slot_in_rax = (int)x.val_slot[id];
        x.slot_in_rax_end = x.code_len;
    }
    return 1;
}

int x_ir_val_phys_reg(struct X64* x, int id) {
    let vr = (int)x.val_reg[id];
    if (vr == 253) { return 11; }
    if (vr >= 3 && vr <= 15) { return vr; }
    if (vr >= 230 && vr <= 245) { return vr - 230; }
    if ((int)x.ir.inst_op[id] == IR_LOAD_LOCAL && (int)x.val_skip[id] == 1) {
        let lr = (int)x.local_reg[(int)x.ir.inst_a[id]];
        if (lr != 0) { return lr; }
    }
    return -1;
}

int x_ir_rhs_slot_opcode(int op) {
    if (op == IR_ADD) { return 3; }
    if (op == IR_SUB) { return 43; }
    if (op == IR_AND) { return 35; }
    if (op == IR_OR) { return 11; }
    if (op == IR_XOR) { return 51; }
    if (op == IR_CMP) { return 59; }
    return 0;
}

void x_ir_setcc_op(struct X64* x, int op, bool is_signed) {
    if (op == 27) { x_setcc_al(x, 148); return; }
    if (op == 28) { x_setcc_al(x, 149); return; }
    if (op == 29) { if (is_signed) { x_setcc_al(x, 156); } else { x_setcc_al(x, 146); } return; }
    if (op == 30) { if (is_signed) { x_setcc_al(x, 158); } else { x_setcc_al(x, 150); } return; }
    if (op == 31) { if (is_signed) { x_setcc_al(x, 159); } else { x_setcc_al(x, 151); } return; }
    if (is_signed) { x_setcc_al(x, 157); } else { x_setcc_al(x, 147); }
}

int x_ir_jcc_byte(int op, bool is_signed) {
    if (op == 27) { return 132; }
    if (op == 28) { return 133; }
    if (op == 29) { if (is_signed) { return 140; } return 130; }
    if (op == 30) { if (is_signed) { return 142; } return 134; }
    if (op == 31) { if (is_signed) { return 143; } return 135; }
    if (is_signed) { return 141; }
    return 131;
}

int x_ir_inv_jcc_byte(int op, bool is_signed) {
    if (op == 27) { return 133; }
    if (op == 28) { return 132; }
    if (op == 29) { if (is_signed) { return 141; } return 131; }
    if (op == 30) { if (is_signed) { return 143; } return 135; }
    if (op == 31) { if (is_signed) { return 142; } return 134; }
    if (is_signed) { return 140; }
    return 130;
}

void x_ir_apply_binop_dst(struct X64* x, int op, bool is_signed, int dst, int src) {
    if (op == IR_ADD) { x_alu_rr(x, 1, dst, src); return; }
    if (op == IR_SUB) { x_alu_rr(x, 41, dst, src); return; }
    if (op == IR_MUL) { x_imul_rr(x, dst, src); return; }
    if (op == IR_DIV) { x_div_r(x, src, is_signed); return; }
    if (op == IR_MOD) { x_div_r(x, src, is_signed); x_mov_rr(x, 0, 2); return; }
    if (op == IR_AND) { x_alu_rr(x, 33, dst, src); return; }
    if (op == IR_OR) { x_alu_rr(x, 9, dst, src); return; }
    if (op == IR_XOR) { x_alu_rr(x, 49, dst, src); return; }
    x_mov_rr(x, 1, src);
    x_rex(x, 1, 0, dst);
    x_u8(x, 211);
    if (op == IR_SHL) { x_u8(x, 224 + (dst & 7)); return; }
    if (is_signed) { x_u8(x, 248 + (dst & 7)); } else { x_u8(x, 232 + (dst & 7)); }
}

void x_ir_apply_binop_imm_dst(struct X64* x, int op, bool is_signed, int dst, int imm) {
    if (op == IR_ADD) { x_alu_ri(x, 0, dst, imm); return; }
    if (op == IR_SUB) { x_alu_ri(x, 5, dst, imm); return; }
    if (op == IR_MUL) { x_imul_ri32(x, dst, imm); return; }
    if (op == IR_AND) { x_alu_ri(x, 4, dst, imm); return; }
    if (op == IR_OR) { x_alu_ri(x, 1, dst, imm); return; }
    if (op == IR_XOR) { x_alu_ri(x, 6, dst, imm); return; }
    if (op == IR_SHL) { x_shift_ri8(x, 4, dst, imm); return; }
    if (is_signed) { x_shift_ri8(x, 7, dst, imm); } else { x_shift_ri8(x, 5, dst, imm); }
}

int x_ir_f64_op_byte(int op) {
    if (op == IR_ADD) { return 88; }
    if (op == IR_SUB) { return 92; }
    if (op == IR_MUL) { return 89; }
    return 94;
}

int x_ir_val_xmm_reg(struct X64* x, int id) {
    let vr = (int)x.val_reg[id];
    if (vr >= 202 && vr <= 213) { return vr - 200; }
    if ((int)x.ir.inst_op[id] == IR_LOAD_LOCAL && (int)x.val_skip[id] == 1) {
        return (int)x.local_xmm[(int)x.ir.inst_a[id]];
    }
    return 0;
}

void x_ir_load_xmm(struct X64* x, int id, int xmm) {
    let ir = x.ir;
    let lx = x_ir_val_xmm_reg(x, id);
    if (lx != 0) { x_movapd_xx(x, xmm, lx); return; }
    if ((int)ir.inst_op[id] == IR_CONST && (int)x.val_skip[id] == 2) {
        let bits = (int)ir.inst_a[id];
        if (bits == 0) { x_xorpd_xx(x, xmm, xmm); return; }
        x_sd_rip(x, 16, xmm, x_intern_ro_u64(x, bits));
        return;
    }
    if ((int)x.val_skip[id] == 0 && (int)x.val_reg[id] == 0) {
        x_sd_rbp(x, 16, xmm, 0 - (int)x.val_slot[id]);
        return;
    }
    x_ir_load_val(x, id, xmm);
    x_movq_xmm_r(x, xmm, xmm);
}

void x_ir_f64_bin_rhs(struct X64* x, int op_byte, int ib) {
    let ir = x.ir;
    let lx = x_ir_val_xmm_reg(x, ib);
    if (lx != 0) { x_sd_xx(x, op_byte, 0, lx); return; }
    if ((int)ir.inst_op[ib] == IR_CONST && (int)x.val_skip[ib] == 2) {
        let bits = (int)ir.inst_a[ib];
        if (bits == 0) { x_xorpd_xx(x, 1, 1); x_sd_xx(x, op_byte, 0, 1); return; }
        x_sd_rip(x, op_byte, 0, x_intern_ro_u64(x, bits));
        return;
    }
    if ((int)x.val_skip[ib] == 0 && (int)x.val_reg[ib] == 0) {
        x_sd_rbp(x, op_byte, 0, 0 - (int)x.val_slot[ib]);
        return;
    }
    x_ir_load_val(x, ib, 1);
    x_movq_xmm_r(x, 1, 1);
    x_sd_xx(x, op_byte, 0, 1);
}

void x_ir_f64_cmp_rhs(struct X64* x, int ib) {
    let ir = x.ir;
    let lx = x_ir_val_xmm_reg(x, ib);
    if (lx != 0) { x_ucomisd_xx(x, 0, lx); return; }
    if ((int)ir.inst_op[ib] == IR_CONST && (int)x.val_skip[ib] == 2) {
        let bits = (int)ir.inst_a[ib];
        if (bits == 0) { x_xorpd_xx(x, 1, 1); x_ucomisd_xx(x, 0, 1); return; }
        x_ucomisd_rip(x, 0, x_intern_ro_u64(x, bits));
        return;
    }
    if ((int)x.val_skip[ib] == 0 && (int)x.val_reg[ib] == 0) {
        x_ucomisd_rbp(x, 0, 0 - (int)x.val_slot[ib]);
        return;
    }
    x_ir_load_val(x, ib, 1);
    x_movq_xmm_r(x, 1, 1);
    x_ucomisd_xx(x, 0, 1);
}

void x_ir_f64_op(struct X64* x, int op, int ia, int ib, bool keep_xmm0) {
    let ob = x_ir_f64_op_byte(op);
    if ((int)x.val_reg[ib] == 252) {
        if (op == IR_ADD || op == IR_MUL) {
            x_ir_f64_bin_rhs(x, ob, ia);
        } else {
            x_movapd_xx(x, 1, 0);
            x_ir_load_xmm(x, ia, 0);
            x_sd_xx(x, ob, 0, 1);
        }
    } else {
        if ((int)x.val_reg[ia] != 252) { x_ir_load_xmm(x, ia, 0); }
        x_ir_f64_bin_rhs(x, ob, ib);
    }
    if (keep_xmm0 == false) { x_movq_r_xmm(x, 0, 0); }
}

void x_ir_cast_rax(struct X64* x, int ia, int from_ty, int to_ty, bool keep_xmm0) {
    let ff = ty_is_float(from_ty);
    let tf = ty_is_float(to_ty);
    if (tf && ff == false) {
        let pr = x_ir_val_phys_reg(x, ia);
        if (pr >= 0) { x_cvtsi2sd_xr(x, 0, pr); }
        else { x_ir_load_val(x, ia, 0); x_cvtsi2sd_xr(x, 0, 0); }
        if (keep_xmm0 == false) { x_movq_r_xmm(x, 0, 0); }
        return;
    }
    x_ir_load_val(x, ia, 0);
    if (ff && tf == false) {
        x_u8(x, 102); x_u8(x, 72); x_u8(x, 15); x_u8(x, 110); x_u8(x, 192);
        x_u8(x, 242); x_u8(x, 72); x_u8(x, 15); x_u8(x, 44); x_u8(x, 192);
        return;
    }
    if (ty_is_ptr(to_ty)) { return; }
    let b = ty_base(to_ty);
    if (b == 9) { x_u8(x, 72); x_u8(x, 131); x_u8(x, 248); x_u8(x, 0); x_setcc_al(x, 149); return; }
    if (b == 2 || b == 3) { x_norm_rax(x, 1, false); return; }
    if (b == 4) { x_norm_rax(x, 2, false); return; }
    if (b == 5) { x_norm_rax(x, 4, false); return; }
    if (b == 7) { x_norm_rax(x, 4, true); }
}

void x_ir_emit_binop_rhs_dst(struct X64* x, int op, bool is_signed, int dst, int rhs) {
    let ir = x.ir;
    if ((int)ir.inst_op[rhs] == IR_CONST && (int)x.val_skip[rhs] == 2) {
        x_ir_apply_binop_imm_dst(x, op, is_signed, dst, (int)ir.inst_a[rhs]);
        return;
    }
    let pr = x_ir_val_phys_reg(x, rhs);
    if (pr >= 0) { x_ir_apply_binop_dst(x, op, is_signed, dst, pr); return; }
    if ((int)x.val_reg[rhs] == 254) { x_ir_apply_binop_dst(x, op, is_signed, dst, 0); return; }
    let mop = x_ir_rhs_slot_opcode(op);
    if (mop != 0 && (int)x.val_skip[rhs] == 0 && (int)x.val_reg[rhs] == 0) {
        x_alu_r_rbp(x, mop, dst, 0 - (int)x.val_slot[rhs]);
        return;
    }
    x_ir_load_val(x, rhs, 10);
    x_ir_apply_binop_dst(x, op, is_signed, dst, 10);
}

void x_ir_emit_cmp_flags(struct X64* x, int id) {
    let ir = x.ir;
    let flags = (int)ir.inst_c[id];
    let ia = (int)ir.inst_a[id];
    let ib = (int)ir.inst_b[id];
    if ((flags & 512) != 0) {
        if ((int)x.val_reg[ib] == 252) {
            x_movapd_xx(x, 1, 0);
            x_ir_load_xmm(x, ia, 0);
            x_ucomisd_xx(x, 0, 1);
            return;
        }
        if ((int)x.val_reg[ia] != 252) { x_ir_load_xmm(x, ia, 0); }
        x_ir_f64_cmp_rhs(x, ib);
        return;
    }
    let la = x_ir_val_phys_reg(x, ia);
    if ((flags & 512) == 0 && (int)x.val_skip[ia] == 7) {
        let src = (int)ir.inst_a[ia];
        let mask = (int)ir.inst_a[(int)ir.inst_b[ia]];
        let pr = x_ir_val_phys_reg(x, src);
        if (pr < 0) { x_ir_load_val(x, src, 0); pr = 0; }
        x_test_ri(x, pr, mask);
        return;
    }
    if (la < 0) { x_ir_load_val(x, ia, 0); la = 0; }
    let pr = x_ir_val_phys_reg(x, ib);
    if ((int)ir.inst_op[ib] == IR_CONST && (int)x.val_skip[ib] == 2) {
        x_alu_ri(x, 7, la, (int)ir.inst_a[ib]);
        return;
    }
    if (pr >= 0) { x_alu_rr(x, 57, la, pr); return; }
    if ((int)x.val_skip[ib] == 0 && (int)x.val_reg[ib] == 0) {
        x_alu_r_rbp(x, 59, la, 0 - (int)x.val_slot[ib]);
        return;
    }
    x_ir_load_val(x, ib, 10);
    x_alu_rr(x, 57, la, 10);
}

int x_ir_try_cmov_if(struct X64* x, struct IrSelect* sel, int id, int op, bool is_s) {
    let ir = x.ir;
    if (sel.kind != 1) { return 0; }
    let lreg = (int)x.local_reg[sel.local];
    let ia = (int)ir.inst_a[sel.t_val];
    let ib = (int)ir.inst_b[sel.t_val];
    if (lreg < 3 || (int)x.val_skip[ia] != 1 || (int)x.val_skip[ib] != 2) { return 0; }
    let disp = (int)ir.inst_a[ib];
    if ((int)ir.inst_op[sel.t_val] == IR_SUB) { disp = 0 - disp; }
    if (!x_fits_i32(disp)) { return 0; }
    x_mark_label(x, (int)ir.inst_blk[sel.t_start]);
    x_lea_reg_disp(x, 0, lreg, disp);
    x_cmovcc_rr(x, x_ir_jcc_byte(op, is_s), lreg, 0);
    return sel.end_id - id;
}

bool x_ir_cmov_arm_ok(struct X64* x, int from_i, int st_id) {
    let ir = x.ir;
    for (step in 0..16) {
        let pos = from_i + step;
        if (pos >= st_id) { return true; }
        let op = (int)ir.inst_op[pos];
        if ((op == IR_LOAD_LOCAL || op == IR_CONST) && (int)x.val_skip[pos] == 0) { return false; }
        if (ir_op_is_bin(op) && (int)x.val_reg[pos] == 253) { return false; }
        if ((op == IR_SHL || op == IR_SHR) && (int)x.val_skip[(int)ir.inst_b[pos]] != 2) { return false; }
    }
    return false;
}

void x_ir_emit_cmov_arm(struct X64* x, int from_i, int st_id, int val_id, int target_reg) {
    let ir = x.ir;
    let saved_vr = (int)x.val_reg[val_id];
    let in_arm = val_id >= from_i && (int)x.val_skip[val_id] == 0 && ir_op_is_bin((int)ir.inst_op[val_id]);
    if (in_arm) { x.val_reg[val_id] = (u8)target_reg; }
    for (step in 0..16) {
        let k = from_i + step;
        if (k >= st_id) { break; }
        let kop = (int)ir.inst_op[k];
        if (kop != IR_NOP && (int)x.val_skip[k] == 0 && ir_op_is_bin(kop)) {
            let _adv = x_ir_emit_int_bin(x, kop, k, (int)ir.inst_ty[k]);
        }
    }
    x.val_reg[val_id] = (u8)saved_vr;
    if (!in_arm) { x_ir_load_val(x, val_id, target_reg); }
}

int x_ir_try_cmov_ifelse(struct X64* x, struct IrSelect* sel, int id, int op, bool is_s) {
    let ir = x.ir;
    let c_ia = (int)ir.inst_a[id];
    if ((int)x.val_skip[c_ia] == 7) { c_ia = (int)ir.inst_a[c_ia]; }
    if ((int)x.val_reg[c_ia] == 254 || (int)x.val_reg[(int)ir.inst_b[id]] == 254) { return 0; }
    let lreg = (int)x.local_reg[sel.local];
    if (lreg < 3 || !x_ir_cmov_arm_ok(x, sel.t_start, sel.t_store) || !x_ir_cmov_arm_ok(x, sel.f_start, sel.f_store)) { return 0; }
    x_mark_label(x, (int)ir.inst_blk[sel.t_start]);
    x_ir_emit_cmov_arm(x, sel.t_start, sel.t_store, sel.t_val, 9);
    x_mark_label(x, (int)ir.inst_blk[sel.f_start]);
    x_ir_emit_cmov_arm(x, sel.f_start, sel.f_store, sel.f_val, 8);
    x_ir_emit_cmp_flags(x, id);
    x_mov_rr(x, lreg, 8);
    x_cmovcc_rr(x, x_ir_jcc_byte(op, is_s), lreg, 9);
    return sel.end_id - id;
}

int x_ir_emit_cmp_br(struct X64* x, int start, int count, int id, int op, bool is_s, struct IrSelect* sel) {
    let ir = x.ir;
    let fuse_br = id + 1 < start + count && (int)x.val_use[id] == 1;
    if (fuse_br && (int)ir.inst_blk[id + 1] == (int)ir.inst_blk[id] && (int)ir.inst_op[id + 1] == IR_BR && (int)ir.inst_a[id + 1] == id) {
        let c1 = x_ir_try_cmov_if(x, sel, id, op, is_s);
        if (c1 > 0) { return c1; }
        let bt = (int)ir.inst_b[id + 1];
        let bf = (int)ir.inst_c[id + 1];
        let nb = (int)x.blk_next[(int)ir.inst_blk[id]];
        if (bt == nb) { x_jcc_label(x, x_ir_inv_jcc_byte(op, is_s), bf); return 2; }
        if (bf == nb) { x_jcc_label(x, x_ir_jcc_byte(op, is_s), bt); return 2; }
        x_jcc_label(x, x_ir_inv_jcc_byte(op, is_s), bf);
        x_jmp_label(x, bt);
        return 2;
    }
    x_ir_setcc_op(x, op, is_s);
    return x_ir_store_rax(x, id);
}

int x_ir_emit_cmp(struct X64* x, int start, int count, int id) {
    let ir = x.ir;
    let flags = (int)ir.inst_c[id];
    let op = flags & 255;
    let is_s = (flags & 256) != 0;
    struct IrSelect sel;
    sel.kind = 0;
    if (x.trace_enabled == 0 && (int)x.val_use[id] == 1 && ir_match_select(ir, start, count, id, &sel) && sel.kind == 2 && (flags & 512) == 0) {
        let c2 = x_ir_try_cmov_ifelse(x, &sel, id, op, is_s);
        if (c2 > 0) { return c2; }
    }
    x_ir_emit_cmp_flags(x, id);
    if ((flags & 512) != 0) {
        if (op >= 29 && op <= 32) { return x_ir_emit_cmp_br(x, start, count, id, op, false, &sel); }
        x_ir_setcc_op(x, op, false);
        return x_ir_store_rax(x, id);
    }
    return x_ir_emit_cmp_br(x, start, count, id, op, is_s, &sel);
}

void x_ir_emit_print(struct X64* x, int str_expr) {
    let stok = (int)x.ast.expr_tok[str_expr];
    let ro_off = x_add_str_tok(x, stok);
    let slen = x_str_len_tok(x, stok);
    if (x.target != 0 && x.target != 8) {
        x_mov_ri32(x, x_reg_arg(x.target, 0), 1);
        x_lea_rip(x, x_reg_arg(x.target, 1), 3, ro_off);
        x_mov_ri32(x, x_reg_arg(x.target, 2), slen);
        x_call_rel(x, 4, 5);
        return;
    }
    x_mov_ri32(x, 0, 1);
    x_mov_ri32(x, 7, 1);
    x_lea_rip(x, 6, 3, ro_off);
    x_mov_ri32(x, 2, slen);
    x_syscall(x);
}

void x_ir_emit_assert(struct X64* x, int tok) {
    let l_ok = x_fresh_label(x);
    let ro_off = x_ro_assert_msg(x, tok);
    let msg_len = x.rodata_len - ro_off - 1;
    x_ir_load_val(x, (int)x.arg_vals[0], 0);
    x_u8(x, 72); x_u8(x, 133); x_u8(x, 192);
    x_jne_label(x, l_ok);
    x_lea_rip(x, x_reg_arg(x.target, 0), 3, ro_off);
    x_mov_ri32(x, x_reg_arg(x.target, 1), msg_len);
    x_call_rel(x, 4, 7);
    x_mark_label(x, l_ok);
}

int x_ir_emit_intrinsic(struct X64* x, int id) {
    let ir = x.ir;
    let bid = (int)ir.inst_a[id];
    let argc = (int)ir.inst_b[id];
    if (bid == -53) { x_u8(x, 244); x_mov_ri32(x, 0, 0); return x_ir_store_rax(x, id); }
    if (bid == -54 || bid == -56) { x_mov_ri32(x, 0, 0); return x_ir_store_rax(x, id); }
    if (bid == -55) { x_mov_ri32(x, 0, 1000000000); return x_ir_store_rax(x, id); }
    let i = 0;
    let steps = 0;
    while (steps < limit_args()) {
        steps += 1;
        if (i >= argc) {
            x.stack_depth = argc;
            x_emit_kernel_builtin(x, bid);
            x_pop_r(x, 0);
            x.stack_depth = 0;
            return x_ir_store_rax(x, id);
        }
        x_ir_load_val(x, (int)x.arg_vals[i], 0);
        x_push_r(x, 0);
        i += 1;
    }
    fail_steps("x64 ir intrin", limit_args());
    return 1;
}

bool x_ir_blk_returns(struct X64* x, int blk) {
    let from_i = x.cur_fn_start + (int)x.blk_start[blk];
    let end_i = ir_blk_end(x.ir, x.cur_fn_start, x.cur_fn_count, from_i, blk);
    return end_i > from_i && (int)x.ir.inst_op[end_i - 1] == IR_RET;
}

bool x_ir_try_backedge_cmp(struct X64* x, int id, int bh) {
    let ir = x.ir;
    let none = (u64)0 - (u64)1;
    if (x.trace_enabled != 0 || x.label_pos[bh] == none) { return false; }
    let h0 = x.cur_fn_start + (int)x.blk_start[bh];
    let h_end = ir_blk_end(ir, x.cur_fn_start, x.cur_fn_count, h0, bh);
    let cmp_id = -1;
    let br_id = -1;
    for (k in 0..8) {
        let pos = h0 + k;
        if (pos >= h_end) { break; }
        let pop = (int)ir.inst_op[pos];
        if (pop == IR_CMP) { if (cmp_id >= 0) { return false; } cmp_id = pos; }
        if (pop == IR_BR) { br_id = pos; }
        if (pop != IR_CMP && pop != IR_BR && pop != IR_NOP && (int)x.val_skip[pos] != 1 && (int)x.val_skip[pos] != 2) { return false; }
    }
    if (cmp_id < 0 || br_id != cmp_id + 1 || br_id + 1 != h_end) { return false; }
    if ((int)x.val_use[cmp_id] != 1 || (int)ir.inst_a[br_id] != cmp_id) { return false; }
    let flags = (int)ir.inst_c[cmp_id];
    let op = flags & 255;
    if ((flags & 512) != 0 && (op < 29 || op > 32)) { return false; }
    if ((int)x.val_reg[(int)ir.inst_a[cmp_id]] >= 250 || (int)x.val_reg[(int)ir.inst_b[cmp_id]] >= 250) { return false; }
    x_ir_emit_cmp_flags(x, cmp_id);
    let is_s = (flags & 256) != 0 && (flags & 512) == 0;
    let bt = (int)ir.inst_b[br_id];
    let bf = (int)ir.inst_c[br_id];
    let nb = (int)x.blk_next[(int)ir.inst_blk[id]];
    if (bf == nb) { x_jcc_label(x, x_ir_jcc_byte(op, is_s), bt); return true; }
    if (bt == nb) { x_jcc_label(x, x_ir_inv_jcc_byte(op, is_s), bf); return true; }
    if (x_ir_blk_returns(x, bt)) {
        x_jcc_label(x, x_ir_inv_jcc_byte(op, is_s), bf);
        x_jmp_label(x, bt);
        return true;
    }
    x_jcc_label(x, x_ir_jcc_byte(op, is_s), bt);
    x_jmp_label(x, bf);
    return true;
}

void x_ir_emit_ctrl(struct X64* x, int op, int id, bool is_last) {
    let ir = x.ir;
    if (op == IR_JMP) {
        let tgt = (int)ir.inst_a[id];
        if (x_ir_try_backedge_cmp(x, id, tgt)) { return; }
        if (tgt != (int)x.blk_next[(int)ir.inst_blk[id]]) { x_jmp_label(x, tgt); }
        return;
    }
    if (op == IR_BR) {
        x_ir_load_val(x, (int)ir.inst_a[id], 0);
        x_u8(x, 72); x_u8(x, 133); x_u8(x, 192);
        x_je_label(x, (int)ir.inst_c[id]);
        if ((int)ir.inst_b[id] != (int)x.blk_next[(int)ir.inst_blk[id]]) { x_jmp_label(x, (int)ir.inst_b[id]); }
        return;
    }
    if (op == IR_RET) {
        let rv = (int)ir.inst_a[id];
        if (rv >= 0) { x_ir_load_val(x, rv, 0); } else { x_mov_ri32(x, 0, 0); }
        if (is_last && x.trace_enabled == 0) { return; }
        if (x.frameless != 0 && x_count_saved(x.used_callee_mask) <= 2) {
            x_epilogue_saved(x, x.cur_frame, x.used_callee_mask, x.cur_out_bytes);
            return;
        }
        x_jmp_label(x, x.return_label);
        return;
    }
    if (op == IR_ARG) {
        let idx = (int)ir.inst_a[id];
        let val = (int)ir.inst_b[id];
        if (idx >= 0 && idx < 8) { x.arg_vals[idx] = (u64)val; }
        let regc = abi_reg_count(x.target);
        if (idx >= 0 && idx < regc) { x_ir_load_val(x, val, x_reg_arg(x.target, idx)); return; }
        if (idx >= regc) { x_ir_load_val(x, val, 0); x_store_rsp(x, abi_shadow(x.target) + (idx - regc) * 8, 0); }
    }
}

int x_ir_addr_reg(struct X64* x, int val_id, int scratch) {
    let pr = x_ir_val_phys_reg(x, val_id);
    if (pr >= 0 && pr != 4) { return pr; }
    x_ir_load_val(x, val_id, scratch);
    return scratch;
}

struct XMemOp {
    int base;
    int disp;
}

void x_ir_mem_operand(struct X64* x, int addr_id, struct XMemOp* out) {
    let ir = x.ir;
    let ask = (int)x.val_skip[addr_id];
    let at = addr_id;
    out.disp = 0;
    if (ask == 10) {
        out.disp = (int)ir.inst_a[(int)ir.inst_b[addr_id]];
        at = (int)ir.inst_a[addr_id];
        ask = (int)x.val_skip[at];
    }
    if (ask == 11 && (int)ir.inst_op[at] == IR_ADDR_GLOBAL) {
        out.base = -1;
        out.disp = 4096 + (int)x.ast.global_offset[(int)ir.inst_a[at]];
        return;
    }
    if (ask == 11) {
        out.base = 5;
        out.disp = out.disp - (int)x.local_slot[(int)ir.inst_a[at]];
        return;
    }
    if ((int)x.val_reg[at] == 254) { out.base = 0; return; }
    out.base = x_ir_addr_reg(x, at, 10);
}

int x_ir_emit_mem_load(struct X64* x, int id, int ty, int sz) {
    let ir = x.ir;
    let addr_id = (int)ir.inst_a[id];
    let ask = (int)x.val_skip[addr_id];
    if (ask == 4) {
        let breg = x_ir_addr_reg(x, (int)ir.inst_a[addr_id], 10);
        let ireg = x_ir_addr_reg(x, (int)ir.inst_b[addr_id], 1);
        x_mov_sib_load(x, 1, ty_is_signed(ty), breg, ireg);
        return x_ir_store_rax(x, id);
    }
    if (ask == 5) {
        let off = (int)ir.inst_b[addr_id];
        let breg = x_ir_addr_reg(x, (int)ir.inst_a[addr_id], 10);
        let ireg = x_ir_addr_reg(x, (int)ir.inst_a[off], 1);
        x_mov_sib_load(x, sz, ty_is_signed(ty), breg, ireg);
        return x_ir_store_rax(x, id);
    }
    struct XMemOp m;
    x_ir_mem_operand(x, addr_id, &m);
    let vr = (int)x.val_reg[id];
    let dst = 0;
    if (vr >= 3 && vr <= 15) { dst = vr; }
    if (vr == 253) { dst = 11; }
    x_mem_load(x, sz, ty_is_signed(ty), dst, m.base, m.disp);
    if (dst == 0) { return x_ir_store_rax(x, id); }
    if (vr == 253) { return 1; }
    return 2;
}

int x_ir_emit_mem_store(struct X64* x, int id, int sz) {
    let ir = x.ir;
    let addr_id = (int)ir.inst_a[id];
    let ask = (int)x.val_skip[addr_id];
    let vb = (int)ir.inst_b[id];
    if ((int)ir.inst_op[id] == IR_STORE_MEM && (int)x.val_skip[vb] == 9) { vb = (int)ir.inst_a[vb]; }
    let is_imm = (int)ir.inst_op[id] == IR_STORE_MEM && (int)ir.inst_op[vb] == IR_CONST && (int)x.val_skip[vb] == 2;
    let imm = (int)ir.inst_a[vb];
    let vreg = x_ir_val_phys_reg(x, vb);
    if (ask == 4) {
        let breg = x_ir_addr_reg(x, (int)ir.inst_a[addr_id], 10);
        let ireg = x_ir_addr_reg(x, (int)ir.inst_b[addr_id], 1);
        if (is_imm) { x_mov_sib_store_imm(x, 1, breg, ireg, imm); return 1; }
        if (vreg >= 0 && vreg != breg && vreg != ireg) { x_mov_sib_store_r(x, 1, breg, ireg, vreg); return 1; }
        x_ir_load_val(x, vb, 0);
        x_mov_sib_store(x, 1, breg, ireg);
        return 1;
    }
    if (ask == 5) {
        let off = (int)ir.inst_b[addr_id];
        let breg = x_ir_addr_reg(x, (int)ir.inst_a[addr_id], 10);
        let ireg = x_ir_addr_reg(x, (int)ir.inst_a[off], 1);
        if (is_imm) { x_mov_sib_store_imm(x, sz, breg, ireg, imm); return 1; }
        if (vreg >= 0 && vreg != breg && vreg != ireg) { x_mov_sib_store_r(x, sz, breg, ireg, vreg); return 1; }
        x_ir_load_val(x, vb, 0);
        x_mov_sib_store(x, sz, breg, ireg);
        return 1;
    }
    struct XMemOp m;
    x_ir_mem_operand(x, addr_id, &m);
    if (is_imm && m.base >= 0) { x_mem_store_imm(x, sz, imm, m.base, m.disp); return 1; }
    if (vreg < 0 && m.base == 0) { x_mov_rr(x, 10, 0); m.base = 10; }
    if (vreg < 0) { x_ir_load_val(x, vb, 0); vreg = 0; }
    x_mem_store(x, sz, vreg, m.base, m.disp);
    return 1;
}

int x_ir_emit_call_or_mem(struct X64* x, int op, int id, bool is_last) {
    let ir = x.ir;
    let ty = (int)ir.inst_ty[id];
    let sz = ast_type_size(x.ast, ty);
    if (op == IR_CALL_IND) {
        x_ir_load_val(x, (int)ir.inst_a[id], 0);
        x_u8(x, 255); x_u8(x, 208);
        return x_ir_store_rax(x, id);
    }
    if (op == IR_INTRINSIC) { return x_ir_emit_intrinsic(x, id); }
    if (op == IR_CALL) {
        let callee = (int)ir.inst_a[id];
        if (callee == -10) { x_ir_emit_print(x, (int)ir.inst_b[id]); return 1; }
        if (callee == -28) { x_ir_emit_assert(x, (int)ir.inst_b[id]); return 1; }
        if (callee < 0) { return 1; }
        if ((int)x.ast.fn_is_extern[callee] != 0) { x_call_rel(x, 4, x_ir_rt_id_for_fn(x, callee)); }
        else { x_call_rel(x, 2, callee); }
        return x_ir_store_rax(x, id);
    }
    if (op == IR_LOAD_MEM || op == IR_LOAD_VOL) { return x_ir_emit_mem_load(x, id, ty, sz); }
    if (op == IR_STORE_MEM || op == IR_STORE_VOL) { return x_ir_emit_mem_store(x, id, sz); }
    x_ir_emit_ctrl(x, op, id, is_last);
    return 1;
}

int x_ir_emit_unary_addr(struct X64* x, int op, int id, bool is_last) {
    let ir = x.ir;
    let ty = (int)ir.inst_ty[id];
    if (op == IR_NEG) {
        x_ir_load_val(x, (int)ir.inst_a[id], 0);
        if (ty_is_float(ty)) { x_mov_ri64(x, 10, (int)((u64)1 << (u64)63)); x_alu_rr(x, 49, 0, 10); }
        else { x_u8(x, 72); x_u8(x, 247); x_u8(x, 216); }
        return x_ir_store_rax(x, id);
    }
    if (op == IR_NOT) { x_ir_load_val(x, (int)ir.inst_a[id], 0); x_u8(x, 72); x_u8(x, 247); x_u8(x, 208); return x_ir_store_rax(x, id); }
    if (op == IR_LNOT) {
        x_ir_load_val(x, (int)ir.inst_a[id], 0);
        x_u8(x, 72); x_u8(x, 133); x_u8(x, 192);
        x_setcc_al(x, 148);
        return x_ir_store_rax(x, id);
    }
    if (op == IR_CAST) {
        let vr = (int)x.val_reg[id];
        x_ir_cast_rax(x, (int)ir.inst_a[id], (int)ir.inst_b[id], ty, vr == 252 || (vr >= 202 && vr <= 213));
        return x_ir_store_rax(x, id);
    }
    if (op == IR_ADDR_LOCAL) { x_lea_rbp(x, 0, 0 - (int)x.local_slot[(int)ir.inst_a[id]]); return x_ir_store_rax(x, id); }
    if (op == IR_ADDR_GLOBAL) { x_lea_rip(x, 0, 6, 4096 + (int)x.ast.global_offset[(int)ir.inst_a[id]]); return x_ir_store_rax(x, id); }
    if (op == IR_ADDR_FN) { x_lea_rip(x, 0, 2, (int)ir.inst_a[id]); return x_ir_store_rax(x, id); }
    if (op == IR_STR) { x_lea_rip(x, 0, 3, x_add_str_tok(x, (int)ir.inst_a[id])); return x_ir_store_rax(x, id); }
    if (op == IR_BLK_ARG) { x_ir_load_val(x, (int)ir.inst_b[id], 0); x_mov_rbp_store(x, 8, 0 - (int)x.blk_slot[(int)ir.inst_a[id]]); return 1; }
    if (op == IR_BLK_PARAM) { x_mov_rbp_load(x, 8, false, 0 - (int)x.blk_slot[(int)ir.inst_a[id]]); return x_ir_store_rax(x, id); }
    return x_ir_emit_call_or_mem(x, op, id, is_last);
}

void x_ir_store_local_xmm(struct X64* x, int lx, int vb) {
    let ir = x.ir;
    if ((int)x.val_reg[vb] == 252) { x_movapd_xx(x, lx, 0); return; }
    let vop = (int)ir.inst_op[vb];
    if (vop == IR_LOAD_LOCAL && (int)x.val_skip[vb] == 1 && (int)x.local_xmm[(int)ir.inst_a[vb]] != 0) {
        x_movapd_xx(x, lx, (int)x.local_xmm[(int)ir.inst_a[vb]]);
        return;
    }
    if (vop == IR_CONST && (int)x.val_skip[vb] == 2) {
        let bits = (int)ir.inst_a[vb];
        if (bits == 0) { x_xorpd_xx(x, lx, lx); return; }
        x_sd_rip(x, 16, lx, x_intern_ro_u64(x, bits));
        return;
    }
    x_ir_load_val(x, vb, 0);
    x_movq_xmm_r(x, lx, 0);
}

bool x_ir_try_lea_bin(struct X64* x, int op, int ia, int ib, int dst) {
    let ir = x.ir;
    let pa = x_ir_val_phys_reg(x, ia);
    if (pa < 0 || pa == dst) { return false; }
    if ((int)ir.inst_op[ib] == IR_CONST && (int)x.val_skip[ib] == 2) {
        let disp = (int)ir.inst_a[ib];
        if (op == IR_SUB) { disp = 0 - disp; }
        if (!x_fits_i32(disp)) { return false; }
        x_lea_reg_disp(x, dst, pa, disp);
        return true;
    }
    let pb = x_ir_val_phys_reg(x, ib);
    if (op != IR_ADD || pb < 0 || pb == dst) { return false; }
    x_lea_sib_disp(x, dst, pa, pb, 1, 0);
    return true;
}

int x_ir_emit_int_bin(struct X64* x, int op, int id, int ty) {
    let ir = x.ir;
    let ia = (int)ir.inst_a[id];
    let ib = (int)ir.inst_b[id];
    let vr = (int)x.val_reg[id];
    let dst = 0;
    if (op != IR_DIV && op != IR_MOD) {
        if (vr >= 3 && vr <= 15) { dst = vr; }
        if (vr == 253) { dst = 11; }
        if (vr >= 230 && vr <= 245) { dst = vr - 230; }
    }
    if ((op == IR_ADD || op == IR_SUB) && (int)x.val_skip[ia] == 8) {
        let disp = (int)ir.inst_a[ib];
        if (op == IR_SUB) { disp = 0 - disp; }
        let src = (int)ir.inst_a[ia];
        let sreg = x_ir_val_phys_reg(x, src);
        if (sreg < 0 || sreg == 4) { x_ir_load_val(x, src, 10); sreg = 10; }
        let esz = 1;
        if ((int)ir.inst_op[ia] == IR_MUL) { esz = (int)ir.inst_a[(int)ir.inst_b[ia]] - 1; }
        x_lea_sib_disp(x, dst, sreg, sreg, esz, disp);
        if (vr >= 3 && vr <= 15) { return 2; }
        if (dst != 0) { return 1; }
        return x_ir_store_rax(x, id);
    }
    if ((op == IR_ADD || op == IR_SUB) && x_ir_try_lea_bin(x, op, ia, ib, dst)) {
        if (vr >= 3 && vr <= 15) { return 2; }
        if (dst != 0) { return 1; }
        return x_ir_store_rax(x, id);
    }
    if (dst != 0) {
        let pa = x_ir_val_phys_reg(x, ia);
        let pb = x_ir_val_phys_reg(x, ib);
        if (pa != dst && pb == dst) {
            if (ir_is_comm(op)) { let t = ia; ia = ib; ib = t; }
            else { dst = 0; }
        }
    }
    if (dst != 0) {
        x_ir_load_val(x, ia, dst);
        x_ir_emit_binop_rhs_dst(x, op, ty_is_signed(ty), dst, ib);
        if (vr >= 3 && vr <= 15) { return 2; }
        return 1;
    }
    if ((int)x.val_reg[ib] == 254 && (int)x.val_reg[ia] != 254) {
        x_ir_emit_binop_rhs_dst(x, op, ty_is_signed(ty), 0, ia);
    } else {
        x_ir_load_val(x, ia, 0);
        x_ir_emit_binop_rhs_dst(x, op, ty_is_signed(ty), 0, ib);
    }
    return x_ir_store_rax(x, id);
}

int x_ir_emit_inst(struct X64* x, int start, int count, int id) {
    let ir = x.ir;
    let op = (int)ir.inst_op[id];
    let is_last = (id + 1 == start + count);
    if (op == IR_NOP || (int)x.val_skip[id] != 0) { return 1; }
    if (op == IR_CONST) {
        if ((int)x.val_use[id] > 0) { x_mov_ri64(x, 0, (int)ir.inst_a[id]); return x_ir_store_rax(x, id); }
        return 1;
    }
    if (op == IR_COPY) {
        if ((int)x.val_use[id] > 0) { x_ir_load_val(x, (int)ir.inst_a[id], 0); return x_ir_store_rax(x, id); }
        return 1;
    }
    if (op == IR_LOAD_LOCAL) {
        if ((int)x.val_use[id] == 0) { return 1; }
        let lid = (int)ir.inst_a[id];
        let lreg = (int)x.local_reg[lid];
        let lx = (int)x.local_xmm[lid];
        if (lreg != 0) { x_mov_rr(x, 0, lreg); }
        else if (lx != 0) { x_movq_r_xmm(x, 0, lx); }
        else {
            let lty = (int)x.ast.local_type[lid];
            x_mov_rbp_load(x, ast_type_size(x.ast, lty), ty_is_signed(lty), 0 - (int)x.local_slot[lid]);
        }
        return x_ir_store_rax(x, id);
    }
    if (op == IR_STORE_LOCAL) {
        let lid = (int)ir.inst_a[id];
        let lreg = (int)x.local_reg[lid];
        let lx = (int)x.local_xmm[lid];
        if (lx != 0) { x_ir_store_local_xmm(x, lx, (int)ir.inst_b[id]); return 1; }
        if (lreg != 0) { x_ir_load_val(x, (int)ir.inst_b[id], lreg); return 1; }
        x_ir_load_val(x, (int)ir.inst_b[id], 0);
        x_mov_rbp_store(x, ast_type_size(x.ast, (int)x.ast.local_type[lid]), 0 - (int)x.local_slot[lid]);
        return 1;
    }
    if (ir_op_is_bin(op)) {
        let ia = (int)ir.inst_a[id];
        let ib = (int)ir.inst_b[id];
        let ty = (int)ir.inst_ty[id];
        if (ty_is_float(ty)) {
            let vr = (int)x.val_reg[id];
            x_ir_f64_op(x, op, ia, ib, vr == 252 || (vr >= 202 && vr <= 213));
            return x_ir_store_rax(x, id);
        }
        return x_ir_emit_int_bin(x, op, id, ty);
    }
    if (op == IR_CMP) { return x_ir_emit_cmp(x, start, count, id); }
    return x_ir_emit_unary_addr(x, op, id, is_last);
}

void x_ir_spill_one_param(struct X64* x, int fid, int i) {
    let ast = x.ast;
    let regc = abi_reg_count(x.target);
    let shadow = abi_shadow(x.target);
    let lid = (int)ast.param_local[(int)ast.fn_param_start[fid] + i];
    let lreg = (int)x.local_reg[lid];
    let lx = (int)x.local_xmm[lid];
    if (!x_ir_local_has_slot(x, lid)) { return; }
    let lty = (int)ast.local_type[lid];
    let sz = ast_type_size(ast, lty);
    if (lreg != 0 && i < regc) { x_norm_rr(x, lreg, x_reg_arg(x.target, i), sz, ty_is_signed(lty)); return; }
    if (lx != 0 && i < regc) { x_movq_xmm_r(x, lx, x_reg_arg(x.target, i)); return; }
    if (i < regc) { x_mov_rr(x, 0, x_reg_arg(x.target, i)); }
    else { x_mov_rbp_load(x, 8, false, 16 + shadow + (i - regc) * 8); }
    if (lreg != 0) { x_norm_rr(x, lreg, 0, sz, ty_is_signed(lty)); return; }
    if (lx != 0) { x_movq_xmm_r(x, lx, 0); return; }
    x_mov_rbp_store(x, sz, 0 - (int)x.local_slot[lid]);
}

void x_ir_spill_params(struct X64* x, int fid) {
    let plen = (int)x.ast.fn_param_len[fid];
    let i = 0;
    let steps = 0;
    while (steps < limit_params()) {
        steps += 1;
        if (i >= plen) { return; }
        x_ir_spill_one_param(x, fid, i);
        i += 1;
    }
    fail_steps("x64 ir params", limit_params());
}

void x_ir_init_fn_blks(struct X64* x, int fid) {
    let b0 = (int)x.ir.fn_blk_start[fid];
    let bn = (int)x.ir.fn_blk_len[fid];
    let none = (u64)0 - (u64)1;
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_blocks()) {
        steps += 1;
        if (i >= bn) { return; }
        x.label_pos[b0 + i] = none;
        i += 1;
    }
    fail_steps("x64 ir init blks", limit_ir_blocks());
}

void x_ir_finish_fn_blks(struct X64* x, int fid) {
    let b0 = (int)x.ir.fn_blk_start[fid];
    let bn = (int)x.ir.fn_blk_len[fid];
    let none = (u64)0 - (u64)1;
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_blocks()) {
        steps += 1;
        if (i >= bn) { return; }
        if (x.label_pos[b0 + i] == none) { x.label_pos[b0 + i] = (u64)x.code_len; }
        i += 1;
    }
    fail_steps("x64 ir finish blks", limit_ir_blocks());
}

void x_ir_emit_trace(struct X64* x, int fid, char* prefix, int save_rax) {
    if (x.trace_enabled == 0) { return; }
    if (save_rax != 0) { x_push_r(x, 0); x_sub_ri32(x, 4, 8); }
    let ro_off = x_ro_trace_msg(x, prefix, (int)x.ast.fn_file[fid], (int)x.ast.fn_start[fid], (int)x.ast.fn_end[fid]);
    let mlen = x.rodata_len - ro_off - 1;
    if (x.target != 0 && x.target != 8) {
        x_mov_ri32(x, x_reg_arg(x.target, 0), 2);
        x_lea_rip(x, x_reg_arg(x.target, 1), 3, ro_off);
        x_mov_ri32(x, x_reg_arg(x.target, 2), mlen);
        x_call_rel(x, 4, 5);
    } else {
        x_mov_ri32(x, 0, 1); x_mov_ri32(x, 7, 2);
        x_lea_rip(x, 6, 3, ro_off); x_mov_ri32(x, 2, mlen);
        x_syscall(x);
    }
    if (save_rax != 0) { x_add_ri32(x, 4, 8); x_pop_r(x, 0); }
}

int x_ir_entry_ret_val(struct Ir* ir, int start, int pos, int t_end, int p0_lid, bool* out_p0, int* out_imm) {
    let ret_id = t_end - 1;
    if ((int)ir.inst_op[ret_id] != IR_RET) { return 0; }
    let rv = (int)ir.inst_a[ret_id];
    if ((int)ir.inst_op[rv] == IR_ADD && pos > start && (int)ir.inst_op[start + 1] == IR_STORE_LOCAL) {
        let acc_lid = (int)ir.inst_a[start + 1];
        let ra = (int)ir.inst_a[rv];
        let rb = (int)ir.inst_b[rv];
        if ((int)ir.inst_op[ra] == IR_LOAD_LOCAL && (int)ir.inst_a[ra] == acc_lid) { rv = rb; }
        else if ((int)ir.inst_op[rb] == IR_LOAD_LOCAL && (int)ir.inst_a[rb] == acc_lid) { rv = ra; }
    }
    if ((int)ir.inst_op[rv] == IR_LOAD_LOCAL && (int)ir.inst_a[rv] == p0_lid) { *out_p0 = true; return 1; }
    if ((int)ir.inst_op[rv] == IR_CONST && x_fits_i32((int)ir.inst_a[rv])) {
        *out_p0 = false;
        *out_imm = (int)ir.inst_a[rv];
        return 1;
    }
    return 0;
}

void x_ir_try_entry_guard(struct X64* x, int fid) {
    if (x.trace_enabled != 0 || (int)x.ast.fn_param_len[fid] != 1) { return; }
    let ir = x.ir;
    let start = (int)ir.fn_inst_start[fid];
    let count = (int)ir.fn_inst_len[fid];
    if (count < 4) { return; }
    let p0_lid = (int)x.ast.param_local[(int)x.ast.fn_param_start[fid]];
    if (ast_type_size(x.ast, (int)x.ast.local_type[p0_lid]) != 8) { return; }
    let b_chk = (int)ir.inst_blk[start];
    let pos = start;
    if ((int)ir.inst_op[pos] == IR_CONST && (int)ir.inst_a[pos] == 0 && (int)ir.inst_op[pos + 1] == IR_STORE_LOCAL && (int)ir.inst_op[pos + 2] == IR_JMP) {
        b_chk = (int)ir.inst_a[pos + 2];
        pos += 3;
    }
    let b_end = ir_blk_end(ir, start, count, pos, b_chk);
    let cmp_id = -1;
    let br_id = -1;
    for (k in 0..6) {
        let p = pos + k;
        if (p >= b_end) { break; }
        let pop = (int)ir.inst_op[p];
        if (pop == IR_CMP) { cmp_id = p; }
        if (pop == IR_BR) { br_id = p; }
        if (pop != IR_CMP && pop != IR_BR && pop != IR_NOP && (int)x.val_skip[p] != 1 && (int)x.val_skip[p] != 2) { return; }
    }
    if (cmp_id < 0 || br_id != cmp_id + 1 || br_id + 1 != b_end || (int)ir.inst_a[br_id] != cmp_id) { return; }
    let flags = (int)ir.inst_c[cmp_id];
    let ia = (int)ir.inst_a[cmp_id];
    let ib = (int)ir.inst_b[cmp_id];
    if ((flags & 512) != 0 || (int)ir.inst_op[ia] != IR_LOAD_LOCAL || (int)ir.inst_a[ia] != p0_lid || (int)ir.inst_op[ib] != IR_CONST) { return; }
    let imm = (int)ir.inst_a[ib];
    let bt = (int)ir.inst_b[br_id];
    if (!x_fits_i32(imm) || b_end >= start + count || (int)ir.inst_blk[b_end] != bt) { return; }
    let t_end = ir_blk_end(ir, start, count, b_end, bt);
    let ret_p0 = false; let ret_imm = 0;
    if (x_ir_entry_ret_val(ir, start, pos, t_end, p0_lid, &ret_p0, &ret_imm) == 0) { return; }
    let arg0 = x_reg_arg(x.target, 0);
    x_alu_ri(x, 7, arg0, imm);
    let l_pro = x_fresh_label(x);
    x_jcc_label(x, x_ir_inv_jcc_byte(flags & 255, (flags & 256) != 0), l_pro);
    if (ret_p0) { x_mov_rr(x, 0, arg0); } else { x_mov_ri64(x, 0, ret_imm); }
    x_u8(x, 195);
    x_mark_label(x, l_pro);
}

void x_ir_emit_fn(struct X64* x, int fid) {
    let ir = x.ir;
    let rank = x_ir_fn_entry_rank(x, fid);
    if (rank == 2 || (rank == 1 && x.main_fn < 0)) { x.main_fn = fid; }
    x.fn_pos[fid] = (u64)x.code_len;
    x.last_push_rax = -1;
    x.return_label = x_fresh_label(x);
    let is_isr = (int)x.ast.fn_is_interrupt[fid];
    x_ir_analyze_fn(x, fid);
    x_ir_init_fn_blks(x, fid);
    let start = (int)ir.fn_inst_start[fid];
    let count = (int)ir.fn_inst_len[fid];
    x.cur_fn_start = start;
    x.cur_fn_count = count;
    x.frameless = 0;
    if (is_isr != 0) { x_isr_prologue(x, x.cur_frame); }
    else {
        let in_regs = (int)x.ast.fn_param_len[fid] <= abi_reg_count(x.target);
        if (in_regs && x.cur_frame == 0 && x.used_xmm_mask == 0 && x.trace_enabled == 0 && x.fn_has_intrin == 0) { x.frameless = 1; }
        if (x.frameless == 0 || x.used_callee_mask != 0 || x.fn_has_call != 0) { x_ir_try_entry_guard(x, fid); }
        x_prologue_saved(x, x.cur_frame, x.used_callee_mask, x.cur_out_bytes);
        x_save_xmm_regs(x, x.used_xmm_mask, x.xmm_save_off);
        x_ir_spill_params(x, fid);
        x_ir_emit_trace(x, fid, "-> ", 0);
    }
    let cur_b = -1;
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) {
            x_ir_finish_fn_blks(x, fid);
            x_mark_label(x, x.return_label);
            if (is_isr == 0) { x_ir_emit_trace(x, fid, "<- ", 1); }
            if (is_isr != 0) { x_isr_epilogue(x); }
            else { x_restore_xmm_regs(x, x.used_xmm_mask, x.xmm_save_off); x_epilogue_saved(x, x.cur_frame, x.used_callee_mask, x.cur_out_bytes); }
            return;
        }
        let id = start + i;
        let b = (int)ir.inst_blk[id];
        if (b != cur_b) {
            cur_b = b;
            x_mark_label(x, b);
            let lskip = x_ir_try_emit_loop(x, start, count, id);
            if (lskip > 0) { cur_b = (int)ir.inst_blk[id + lskip - 1]; i += lskip; }
            else { i += x_ir_emit_inst(x, start, count, id); }
        } else {
            i += x_ir_emit_inst(x, start, count, id);
        }
    }
    fail_steps("x64 ir emit fn", limit_ir_insts());
}

void x_ir_emit_all_fns(struct X64* x) {
    let ast = x.ast;
    x.next_label = x.ir.blk_len;
    x_ir_mark_reachable(x);
    let i = 0;
    let steps = 0;
    while (steps < limit_functions()) {
        steps += 1;
        if (i >= ast.fn_len) { return; }
        if ((int)ast.fn_is_extern[i] == 0 && (int)x.fn_reach[i] != 0) {
            x_ir_emit_fn(x, i);
            x.fn_emitted[i] = (u8)1;
        }
        i += 1;
    }
    fail_steps("x64 ir emit all", limit_functions());
}