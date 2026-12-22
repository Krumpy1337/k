int a64_cond_from_flags(int flags) {
    let op = flags & 255;
    let is_f = (flags & 512) != 0;
    let is_s = (flags & 256) != 0;
    if (op == 27) { return 0; }
    if (op == 28) { return 1; }
    if (is_f) {
        if (op == 29) { return 4; }
        if (op == 30) { return 9; }
        if (op == 31) { return 12; }
        return 10;
    }
    if (is_s) {
        if (op == 29) { return 11; }
        if (op == 30) { return 13; }
        if (op == 31) { return 12; }
        return 10;
    }
    if (op == 29) { return 3; }
    if (op == 30) { return 9; }
    if (op == 31) { return 8; }
    return 2;
}

void a64_sub_sp_frame(struct Arm64* a, int frame) {
    let rem = frame;
    let steps = 0;
    while (steps < limit_structs()) {
        steps += 1;
        if (rem <= 0) { return; }
        let chunk = rem;
        if (chunk > 4080) { chunk = 4080; }
        a64_sub_imm(a, 31, 31, chunk);
        rem -= chunk;
    }
    fail_steps("a64 sub sp", limit_structs());
}

void a64_emit_prologue(struct Arm64* a) {
    if (a.cur_is_leaf != 0 && a.cur_frame == 0 && a.cur_saved == 0) { return; }
    a64_u32(a, (u32)0xA9BF7BFD);
    a64_u32(a, (u32)0x910003FD);
    if (a.cur_frame > 0) { a64_sub_sp_frame(a, a.cur_frame); }
    a64_emit_saved_d_regs(a, false);
    let p = 0;
    let steps = 0;
    while (steps < limit_ptr_depth()) {
        steps += 1;
        if (p >= a.cur_saved) { return; }
        let off = a.cur_out_bytes + p * 8;
        if (off <= 504) {
            a64_stp_sp(a, 19 + p, 20 + p, off);
        } else {
            a64_str_sp_any(a, 19 + p, off);
            a64_str_sp_any(a, 20 + p, off + 8);
        }
        p += 2;
    }
    fail_steps("a64 prologue save", limit_ptr_depth());
}

void a64_emit_epilogue(struct Arm64* a) {
    if (a.cur_is_leaf != 0 && a.cur_frame == 0 && a.cur_saved == 0) {
        a64_u32(a, (u32)0xD65F03C0);
        return;
    }
    a64_emit_saved_d_regs(a, true);
    let p = 0;
    let steps = 0;
    while (steps < limit_ptr_depth()) {
        steps += 1;
        if (p >= a.cur_saved) {
            a64_u32(a, (u32)0x910003BF);
            a64_u32(a, (u32)0xA8C17BFD);
            a64_u32(a, (u32)0xD65F03C0);
            return;
        }
        let off = a.cur_out_bytes + p * 8;
        if (off <= 504) {
            a64_ldp_sp(a, 19 + p, 20 + p, off);
        } else {
            a64_ldr_sp_any(a, 19 + p, off);
            a64_ldr_sp_any(a, 20 + p, off + 8);
        }
        p += 2;
    }
    fail_steps("a64 epilogue restore", limit_ptr_depth());
}

int a64_load_op(struct Arm64* a, int id, int scratch) {
    let ir = a.ir;
    let op = (int)ir.inst_op[id];
    let skip = (int)a.val_skip[id];
    if (op == IR_LOAD_LOCAL && skip == 1) {
        let lreg = (int)a.local_reg[(int)ir.inst_a[id]];
        if (!a64_loc_is_d(lreg)) { return lreg; }
        a64_fmov_xd(a, scratch, lreg - 64);
        return scratch;
    }
    if (op == IR_CONST && (skip == 2 || skip == 3)) {
        a64_mov_imm(a, scratch, (int)ir.inst_a[id]);
        return scratch;
    }
    let treg = (int)a.val_reg[id];
    if (a64_loc_is_d(treg)) { a64_fmov_xd(a, scratch, treg - 64); return scratch; }
    if (treg >= 9) { return treg; }
    a64_ldr_sp_any(a, scratch, (int)a.val_slot[id]);
    return scratch;
}

int a64_dst_reg(struct Arm64* a, int id, int fused) {
    let loc = (int)a.val_reg[id];
    if (fused >= 19) { loc = fused; }
    if (loc >= 9 && !a64_loc_is_d(loc)) { return loc; }
    return 0;
}

void a64_mov_loc_x(struct Arm64* a, int loc, int rn) {
    if (a64_loc_is_d(loc)) { a64_fmov_dx(a, loc - 64, rn); return; }
    a64_mov_rr(a, loc, rn);
}

int a64_finish_dst(struct Arm64* a, int id, int fused, int rd) {
    if (fused >= 19) { a64_mov_loc_x(a, fused, rd); return 2; }
    let loc = (int)a.val_reg[id];
    if (loc >= 9) { a64_mov_loc_x(a, loc, rd); return 1; }
    if ((int)a.val_use[id] == 0) { return 1; }
    a64_str_sp_any(a, rd, (int)a.val_slot[id]);
    return 1;
}

int a64_fused_store_reg(struct Arm64* a, int start, int count, int id) {
    let ir = a.ir;
    if (id + 1 >= start + count) { return 0; }
    if ((int)a.val_use[id] != 1) { return 0; }
    if ((int)ir.inst_blk[id + 1] != (int)ir.inst_blk[id]) { return 0; }
    if ((int)ir.inst_op[id + 1] != IR_STORE_LOCAL) { return 0; }
    if ((int)ir.inst_b[id + 1] != id) { return 0; }
    return (int)a.local_reg[(int)ir.inst_a[id + 1]];
}

void a64_emit_bin_op(struct Arm64* a, int op, int rd, int rn, int rm, bool is_signed) {
    if (op == IR_ADD) { a64_alu_rr(a, (u32)0x8B000000, rd, rn, rm); return; }
    if (op == IR_SUB) { a64_alu_rr(a, (u32)0xCB000000, rd, rn, rm); return; }
    if (op == IR_MUL) { a64_alu_rr(a, (u32)0x9B007C00, rd, rn, rm); return; }
    if (op == IR_DIV) {
        if (is_signed) { a64_alu_rr(a, (u32)0x9AC00C00, rd, rn, rm); return; }
        a64_alu_rr(a, (u32)0x9AC00800, rd, rn, rm);
        return;
    }
    if (op == IR_MOD) {
        if (is_signed) { a64_alu_rr(a, (u32)0x9AC00C00, 2, rn, rm); }
        else { a64_alu_rr(a, (u32)0x9AC00800, 2, rn, rm); }
        a64_msub(a, rd, 2, rm, rn);
        return;
    }
    if (op == IR_AND) { a64_alu_rr(a, (u32)0x8A000000, rd, rn, rm); return; }
    if (op == IR_OR) { a64_alu_rr(a, (u32)0xAA000000, rd, rn, rm); return; }
    if (op == IR_XOR) { a64_alu_rr(a, (u32)0xCA000000, rd, rn, rm); return; }
    if (op == IR_SHL) { a64_alu_rr(a, (u32)0x9AC02000, rd, rn, rm); return; }
    if (op == IR_SHR) {
        if (is_signed) { a64_alu_rr(a, (u32)0x9AC02800, rd, rn, rm); return; }
        a64_alu_rr(a, (u32)0x9AC02400, rd, rn, rm);
    }
}

bool a64_try_emit_bin_imm(struct Arm64* a, int op, int rd, int rn, int ib, bool is_signed) {
    let ir = a.ir;
    if ((int)ir.inst_op[ib] != IR_CONST) { return false; }
    let sk = (int)a.val_skip[ib];
    let imm = (int)ir.inst_a[ib];
    if (sk == 2 && op == IR_ADD) { a64_add_imm(a, rd, rn, imm); return true; }
    if (sk == 2 && op == IR_SUB) { a64_sub_imm(a, rd, rn, imm); return true; }
    if (sk == 2 && op == IR_SHL && imm >= 0 && imm <= 63) { a64_lsl_imm(a, rd, rn, imm); return true; }
    if (sk == 2 && op == IR_SHR && imm >= 0 && imm <= 63) {
        if (is_signed) { a64_asr_imm(a, rd, rn, imm); return true; }
        a64_lsr_imm(a, rd, rn, imm);
        return true;
    }
    if ((sk == 2 || sk == 3) && op == IR_AND) { return a64_and_mask_imm(a, (u32)0x92400000, rd, rn, imm); }
    if (sk == 2 && op == IR_MUL) {
        if (imm == 3) { a64_add_lsl(a, rd, rn, rn, 1); return true; }
        if (imm == 5) { a64_add_lsl(a, rd, rn, rn, 2); return true; }
        if (imm == 9) { a64_add_lsl(a, rd, rn, rn, 3); return true; }
    }
    return false;
}

void a64_emit_int_bin(struct Arm64* a, int op, int id, int rd) {
    let ir = a.ir;
    let ib = (int)ir.inst_b[id];
    let rn = a64_load_op(a, (int)ir.inst_a[id], 0);
    let is_signed = ty_is_signed((int)ir.inst_ty[id]);
    if (a64_try_emit_bin_imm(a, op, rd, rn, ib, is_signed)) { return; }
    a64_emit_bin_op(a, op, rd, rn, a64_load_op(a, ib, 1), is_signed);
}

int a64_emit_bin_inst(struct Arm64* a, int op, int start, int count, int id) {
    let fused = a64_fused_store_reg(a, start, count, id);
    if (ty_is_float((int)a.ir.inst_ty[id])) { return a64_emit_f64_bin(a, op, id, fused); }
    let rd = a64_dst_reg(a, id, fused);
    a64_emit_int_bin(a, op, id, rd);
    return a64_finish_dst(a, id, fused, rd);
}

void a64_emit_tst(struct Arm64* a, int and_id) {
    let ir = a.ir;
    let ib = (int)ir.inst_b[and_id];
    let rn = a64_load_op(a, (int)ir.inst_a[and_id], 0);
    let sk = (int)a.val_skip[ib];
    if ((int)ir.inst_op[ib] == IR_CONST && (sk == 2 || sk == 3)) {
        if (a64_and_mask_imm(a, (u32)0xF2400000, 31, rn, (int)ir.inst_a[ib])) { return; }
    }
    a64_alu_rr(a, (u32)0xEA000000, 31, rn, a64_load_op(a, ib, 1));
}

void a64_csel(struct Arm64* a, u32 base_op, int rd, int rn, int rm, int cond) {
    a64_alu_rr(a, base_op | ((u32)(cond & 15) << (u32)12), rd, rn, rm);
}

int a64_try_select_step(struct Arm64* a, struct IrSelect* sel, int id, int tcond) {
    let ir = a.ir;
    let lreg = (int)a.local_reg[sel.local];
    let ia = (int)ir.inst_a[sel.t_val];
    let ib = (int)ir.inst_b[sel.t_val];
    if ((int)a.val_skip[ia] != 1 || (int)a.val_skip[ib] != 2) { return 0; }
    let imm = (int)ir.inst_a[ib];
    let is_add = (int)ir.inst_op[sel.t_val] == IR_ADD;
    if (is_add && imm == 1) {
        a64_csel(a, (u32)0x9A800400, lreg, lreg, lreg, tcond ^ 1);
        return sel.end_id - id;
    }
    if (is_add) { a64_add_imm(a, 0, lreg, imm); } else { a64_sub_imm(a, 0, lreg, imm); }
    a64_csel(a, (u32)0x9A800000, lreg, 0, lreg, tcond);
    return sel.end_id - id;
}

bool a64_select_arm_ok(struct Arm64* a, int from_i, int st_id) {
    let ir = a.ir;
    for (step in 0..16) {
        let pos = from_i + step;
        if (pos >= st_id) { return true; }
        let op = (int)ir.inst_op[pos];
        let loc = (int)a.val_reg[pos];
        if (op != IR_NOP && (int)a.val_skip[pos] == 0) {
            if (!ir_op_is_bin(op) && op != IR_CONST) { return false; }
            if (pos != (int)ir.inst_b[st_id] && (loc < 9 || a64_loc_is_d(loc))) { return false; }
        }
    }
    return false;
}

int a64_emit_select_arm(struct Arm64* a, int from_i, int st_id, int target) {
    let ir = a.ir;
    let val = (int)ir.inst_b[st_id];
    for (step in 0..16) {
        let k = from_i + step;
        if (k >= st_id) { break; }
        let op = (int)ir.inst_op[k];
        if (op != IR_NOP && (int)a.val_skip[k] == 0) {
            let rd = target;
            if (k != val) { rd = (int)a.val_reg[k]; }
            if (op == IR_CONST) { a64_mov_imm(a, rd, (int)ir.inst_a[k]); }
            else { a64_emit_int_bin(a, op, k, rd); }
        }
    }
    if ((int)a.val_skip[val] == 0 && val >= from_i) { return target; }
    if ((int)ir.inst_op[val] == IR_CONST && (int)ir.inst_a[val] == 0) { return 31; }
    return a64_load_op(a, val, target);
}

int a64_select_const_delta(struct Arm64* a, struct IrSelect* sel) {
    let ir = a.ir;
    if ((int)ir.inst_op[sel.t_val] != IR_CONST || (int)ir.inst_op[sel.f_val] != IR_CONST) { return 0; }
    return (int)ir.inst_a[sel.t_val] - (int)ir.inst_a[sel.f_val];
}

int a64_try_select(struct Arm64* a, int start, int count, int id, int tcond) {
    struct IrSelect sel;
    if (!ir_match_select(a.ir, start, count, id, &sel)) { return 0; }
    let lreg = (int)a.local_reg[sel.local];
    if (lreg < 19 || a64_loc_is_d(lreg)) { return 0; }
    if (sel.kind == 1) { return a64_try_select_step(a, &sel, id, tcond); }
    if (!a64_select_arm_ok(a, sel.t_start, sel.t_store) || !a64_select_arm_ok(a, sel.f_start, sel.f_store)) { return 0; }
    let delta = a64_select_const_delta(a, &sel);
    if (delta == 1) {
        let rf = a64_emit_select_arm(a, sel.f_start, sel.f_store, 4);
        a64_csel(a, (u32)0x9A800400, lreg, rf, rf, tcond ^ 1);
        return sel.end_id - id;
    }
    let rt = a64_emit_select_arm(a, sel.t_start, sel.t_store, 3);
    if (delta == -1) {
        a64_csel(a, (u32)0x9A800400, lreg, rt, rt, tcond);
        return sel.end_id - id;
    }
    let rf = a64_emit_select_arm(a, sel.f_start, sel.f_store, 4);
    a64_csel(a, (u32)0x9A800000, lreg, rt, rf, tcond);
    return sel.end_id - id;
}

void a64_emit_cmp_flags(struct Arm64* a, int id) {
    let ir = a.ir;
    let ia = (int)ir.inst_a[id];
    let ib = (int)ir.inst_b[id];
    if (((int)ir.inst_c[id] & 512) != 0) { a64_emit_fcmp(a, id); return; }
    if ((int)a.val_skip[ia] == 7) { a64_emit_tst(a, ia); return; }
    let rn = a64_load_op(a, ia, 0);
    if ((int)ir.inst_op[ib] == IR_CONST && (int)a.val_skip[ib] == 2) {
        a64_cmp_imm(a, rn, (int)ir.inst_a[ib]);
        return;
    }
    a64_cmp_rr(a, rn, a64_load_op(a, ib, 1));
}

int a64_emit_cmp_inst(struct Arm64* a, int start, int count, int id) {
    let ir = a.ir;
    let tcond = a64_cond_from_flags((int)ir.inst_c[id]);
    a64_emit_cmp_flags(a, id);
    if ((int)a.val_use[id] == 1) {
        let sel = a64_try_select(a, start, count, id, tcond);
        if (sel > 0) { return sel; }
    }
    let fuse_br = id + 1 < start + count && (int)a.val_use[id] == 1;
    if (fuse_br && (int)ir.inst_blk[id + 1] == (int)ir.inst_blk[id] && (int)ir.inst_op[id + 1] == IR_BR && (int)ir.inst_a[id + 1] == id) {
        let bt = (int)ir.inst_b[id + 1];
        let bf = (int)ir.inst_c[id + 1];
        let next_b = (int)a.blk_next[(int)ir.inst_blk[id]];
        if (bt == next_b) { a64_b_cond(a, tcond ^ 1, bf); return 2; }
        if (bf == next_b) { a64_b_cond(a, tcond, bt); return 2; }
        a64_b_cond(a, tcond ^ 1, bf);
        a64_add_fix(a, a.code_len, 1, bt);
        a64_u32(a, (u32)0x14000000);
        return 2;
    }
    let fused = a64_fused_store_reg(a, start, count, id);
    let rd = a64_dst_reg(a, id, fused);
    a64_u32(a, (u32)0x9A9F07E0 | ((u32)((tcond ^ 1) & 15) << (u32)12) | (u32)(rd & 31));
    return a64_finish_dst(a, id, fused, rd);
}

void a64_emit_cast_inst(struct Arm64* a, int rd, int rn, int to_ty) {
    if (ty_is_ptr(to_ty)) { a64_mov_rr(a, rd, rn); return; }
    let b = ty_base(to_ty);
    if (b == 9) { a64_cmp_imm(a, rn, 0); a64_u32(a, (u32)0x9A9F07E0 | (u32)(rd & 31)); return; }
    if (b == 2 || b == 3) { let ok = a64_and_mask_imm(a, (u32)0x92400000, rd, rn, 255); assert(ok); return; }
    if (b == 4) { let ok = a64_and_mask_imm(a, (u32)0x92400000, rd, rn, 65535); assert(ok); return; }
    if (b == 5) { a64_u32(a, (u32)0x2A0003E0 | ((u32)(rn & 31) << (u32)16) | (u32)(rd & 31)); return; }
    if (b == 7) { a64_u32(a, (u32)0x93407C00 | ((u32)(rn & 31) << (u32)5) | (u32)(rd & 31)); return; }
    a64_mov_rr(a, rd, rn);
}

void a64_emit_intrinsic(struct Arm64* a, int bid) {
    if (bid == -53) { a64_u32(a, (u32)0xD503207F); return; }
    if (bid == -15 || bid == -16) { a64_u32(a, (u32)0xD503203F); return; }
    if (bid == -13) { a64_u32(a, (u32)0xD50342DF); return; }
    if (bid == -14) { a64_u32(a, (u32)0xD50342FF); return; }
    if (bid == -37 || bid == -38 || bid == -39) { a64_u32(a, (u32)0xD5033F9F); return; }
    if (bid == -54) {
        a64_u32(a, (u32)0xD508751F);
        a64_u32(a, (u32)0xD5033F9F);
        a64_u32(a, (u32)0xD5033FDF);
        return;
    }
    if (bid == -36) { a64_u32(a, (u32)0xD53BE040); return; }
    if (bid == -55) { a64_u32(a, (u32)0xD53BE000); return; }
    if (bid == -41) { a64_add_imm(a, 0, 31, 0); return; }
    if (bid == -44) { a64_u32(a, (u32)0xD5380000); return; }
    if (bid == -17) { a64_u32(a, (u32)0xD5381000); return; }
    if (bid == -19) { a64_u32(a, (u32)0xD5382000); return; }
    if (bid == -56) { a64_u32(a, (u32)0xD4000002); return; }
    a64_mov_imm(a, 0, 0);
}

void a64_emit_assert(struct Arm64* a, int tok) {
    let b_ok = a.code_len;
    a64_u32(a, (u32)0xB5000000);
    let ro = a64_ro_assert_msg(a, tok);
    let mlen = a.rodata_len - ro - 1;
    a64_adrp_add(a, 0, 5, ro);
    a64_mov_imm(a, 1, mlen);
    a64_add_fix(a, a.code_len, 7, 7);
    a64_u32(a, (u32)0x94000000);
    let rel = (a.code_len - b_ok) / 4;
    a64_patch_u32(a, b_ok, (u32)0xB5000000 | ((u32)(rel & 524287) << (u32)5));
}

int a64_emit_call_res(struct Arm64* a, int start, int count, int id) {
    let fused = a64_fused_store_reg(a, start, count, id);
    if (fused >= 19) { a64_mov_loc_x(a, fused, 0); return 2; }
    if ((int)a.val_reg[id] >= 9) { a64_mov_loc_x(a, (int)a.val_reg[id], 0); return 1; }
    if ((int)a.val_use[id] > 0) { a64_str_sp_any(a, 0, (int)a.val_slot[id]); }
    return 1;
}

bool a64_skip_is_reloadable(int skip) {
    return skip == 1 || skip == 2 || skip == 3 || skip == 7;
}

bool a64_try_backedge_cmp(struct Arm64* a, int start, int count, int id, int bh) {
    let ir = a.ir;
    let none = (u64)0 - (u64)1;
    if (a.blk_pos[bh] == none) { return false; }
    let h0 = start + (int)a.blk_start[bh];
    let cmp_id = -1;
    let br_id = -1;
    let pos = h0;
    for (k in 0..8) {
        if (pos >= start + count || (int)ir.inst_blk[pos] != bh) { break; }
        let pop = (int)ir.inst_op[pos];
        if (pop == IR_CMP) { if (cmp_id >= 0) { return false; } cmp_id = pos; }
        if (pop == IR_BR) { br_id = pos; }
        if (pop != IR_CMP && pop != IR_BR && pop != IR_NOP && !a64_skip_is_reloadable((int)a.val_skip[pos])) { return false; }
        pos += 1;
    }
    if (cmp_id < 0 || br_id != cmp_id + 1 || br_id + 1 != pos) { return false; }
    if ((int)a.val_use[cmp_id] != 1 || (int)ir.inst_a[br_id] != cmp_id) { return false; }
    a64_emit_cmp_flags(a, cmp_id);
    let tcond = a64_cond_from_flags((int)ir.inst_c[cmp_id]);
    let bt = (int)ir.inst_b[br_id];
    let bf = (int)ir.inst_c[br_id];
    let next_b = (int)a.blk_next[(int)ir.inst_blk[id]];
    if (bf == next_b) { a64_b_cond(a, tcond, bt); return true; }
    if (bt == next_b) { a64_b_cond(a, tcond ^ 1, bf); return true; }
    a64_b_cond(a, tcond, bt);
    a64_add_fix(a, a.code_len, 1, bf);
    a64_u32(a, (u32)0x14000000);
    return true;
}

int a64_emit_ctrl_inst(struct Arm64* a, int op, int start, int count, int id) {
    let ir = a.ir;
    if (op == IR_JMP) {
        let tgt = (int)ir.inst_a[id];
        if (a64_try_backedge_cmp(a, start, count, id, tgt)) { return 1; }
        if (tgt == (int)a.blk_next[(int)ir.inst_blk[id]]) { return 1; }
        a64_add_fix(a, a.code_len, 1, tgt);
        a64_u32(a, (u32)0x14000000);
        return 1;
    }
    if (op == IR_BR) {
        let rc = a64_load_op(a, (int)ir.inst_a[id], 0);
        a64_add_fix(a, a.code_len, 2, (int)ir.inst_c[id]);
        a64_u32(a, (u32)0xB4000000 | (u32)(rc & 31));
        if ((int)ir.inst_b[id] != (int)a.blk_next[(int)ir.inst_blk[id]]) {
            a64_add_fix(a, a.code_len, 1, (int)ir.inst_b[id]);
            a64_u32(a, (u32)0x14000000);
        }
        return 1;
    }
    if (op == IR_RET) {
        let rv = (int)ir.inst_a[id];
        if (rv >= start) { a64_mov_rr(a, 0, a64_load_op(a, rv, 0)); }
        a64_emit_epilogue(a);
        return 1;
    }
    if (op == IR_ARG) {
        let idx = (int)ir.inst_a[id];
        if (idx >= 0 && idx < 8) { a64_mov_rr(a, idx, a64_load_op(a, (int)ir.inst_b[id], idx)); }
        if (idx >= 8) { a64_str_sp_any(a, a64_load_op(a, (int)ir.inst_b[id], 16), (idx - 8) * 8); }
        return 1;
    }
    if (op == IR_CALL_IND) {
        a64_mov_rr(a, 16, a64_load_op(a, (int)ir.inst_a[id], 16));
        a64_blr(a, 16);
        return a64_emit_call_res(a, start, count, id);
    }
    if (op == IR_INTRINSIC) {
        a64_emit_intrinsic(a, (int)ir.inst_a[id]);
        return a64_emit_call_res(a, start, count, id);
    }
    if (op == IR_CALL) {
        let callee = (int)ir.inst_a[id];
        if (callee == -10) { a64_add_fix(a, a.code_len, 4, 0); a64_u32(a, (u32)0x94000000); return 1; }
        if (callee == -28) { a64_emit_assert(a, (int)ir.inst_b[id]); return 1; }
        if (callee < 0) { return 1; }
        let ek = a64_extern_kind(a, callee);
        if (ek >= 0) { a64_add_fix(a, a.code_len, 7, ek); }
        else { a64_add_fix(a, a.code_len, 3, callee); }
        a64_u32(a, (u32)0x94000000);
        return a64_emit_call_res(a, start, count, id);
    }
    return 1;
}

void a64_emit_load_mem(struct Arm64* a, int addr, int rd, int ty) {
    let ir = a.ir;
    let sz = ast_type_size(a.ast, ty);
    let is_s = ty_is_signed(ty);
    let ask = (int)a.val_skip[addr];
    if (ask == 4) {
        let rb = a64_load_op(a, (int)ir.inst_a[addr], 0);
        let ri = a64_load_op(a, (int)ir.inst_b[addr], 1);
        a64_ldr_idx_sz(a, rd, rb, ri, sz, 0, is_s);
        return;
    }
    if (ask == 5) {
        let rb = a64_load_op(a, (int)ir.inst_a[addr], 0);
        let ri = a64_load_op(a, (int)ir.inst_a[(int)ir.inst_b[addr]], 1);
        a64_ldr_idx_sz(a, rd, rb, ri, sz, 1, is_s);
        return;
    }
    let rp = a64_load_op(a, addr, 0);
    a64_ldr_mem_sz(a, rd, rp, sz, is_s);
}

void a64_emit_store_mem(struct Arm64* a, int id, int addr, int sz) {
    let ir = a.ir;
    let ask = (int)a.val_skip[addr];
    if (sz == 8 && a64_loc_is_d(a64_val_loc(a, (int)ir.inst_b[id]))) {
        a64_emit_f64_mem(a, addr, a64_load_d(a, (int)ir.inst_b[id], 0), false);
        return;
    }
    let rv = a64_load_op(a, (int)ir.inst_b[id], 2);
    if (ask == 4) {
        let rb = a64_load_op(a, (int)ir.inst_a[addr], 0);
        let ri = a64_load_op(a, (int)ir.inst_b[addr], 1);
        a64_str_idx(a, rv, rb, ri, sz, 0);
        return;
    }
    if (ask == 5) {
        let rb = a64_load_op(a, (int)ir.inst_a[addr], 0);
        let ri = a64_load_op(a, (int)ir.inst_a[(int)ir.inst_b[addr]], 1);
        a64_str_idx(a, rv, rb, ri, sz, 1);
        return;
    }
    let rp = a64_load_op(a, addr, 0);
    a64_str_reg(a, rv, rp, sz);
}

int a64_emit_mem_or_unary(struct Arm64* a, int op, int start, int count, int id) {
    let ir = a.ir;
    let ty = (int)ir.inst_ty[id];
    let sz = ast_type_size(a.ast, ty);
    let fused = a64_fused_store_reg(a, start, count, id);
    let rd = a64_dst_reg(a, id, fused);
    if (op == IR_NEG) { a64_alu_rr(a, (u32)0xCB000000, rd, 31, a64_load_op(a, (int)ir.inst_a[id], 0)); return a64_finish_dst(a, id, fused, rd); }
    if (op == IR_NOT) { a64_alu_rr(a, (u32)0xAA200000, rd, 31, a64_load_op(a, (int)ir.inst_a[id], 0)); return a64_finish_dst(a, id, fused, rd); }
    if (op == IR_LNOT) { a64_cmp_imm(a, a64_load_op(a, (int)ir.inst_a[id], 0), 0); a64_u32(a, (u32)0x9A9F17E0 | (u32)(rd & 31)); return a64_finish_dst(a, id, fused, rd); }
    if (op == IR_CAST && ty_is_float((int)ir.inst_b[id])) {
        a64_u32(a, (u32)0x9E780000 | ((u32)a64_load_d(a, (int)ir.inst_a[id], 0) << (u32)5) | (u32)rd);
        return a64_finish_dst(a, id, fused, rd);
    }
    if (op == IR_CAST) { a64_emit_cast_inst(a, rd, a64_load_op(a, (int)ir.inst_a[id], 0), ty); return a64_finish_dst(a, id, fused, rd); }
    if (op == IR_ADDR_LOCAL) { a64_add_sp_any(a, rd, (int)a.local_slot[(int)ir.inst_a[id]]); return a64_finish_dst(a, id, fused, rd); }
    if (op == IR_ADDR_GLOBAL) { a64_adrp_add(a, rd, 9, 16 + (int)a.ast.global_offset[(int)ir.inst_a[id]]); return a64_finish_dst(a, id, fused, rd); }
    if (op == IR_ADDR_FN) { a64_adrp_add(a, rd, 10, (int)ir.inst_a[id]); return a64_finish_dst(a, id, fused, rd); }
    if (op == IR_STR) { a64_adrp_add(a, rd, 5, a64_intern_str(a, (int)ir.inst_a[id])); return a64_finish_dst(a, id, fused, rd); }
    if (op == IR_LOAD_MEM || op == IR_LOAD_VOL) { a64_emit_load_mem(a, (int)ir.inst_a[id], rd, ty); return a64_finish_dst(a, id, fused, rd); }
    if (op == IR_STORE_MEM || op == IR_STORE_VOL) { a64_emit_store_mem(a, id, (int)ir.inst_a[id], sz); return 1; }
    if (op == IR_BLK_ARG) { a64_str_sp_any(a, a64_load_op(a, (int)ir.inst_b[id], 0), (int)a.blk_slot[(int)ir.inst_a[id]]); return 1; }
    if (op == IR_BLK_PARAM) { a64_ldr_sp_any(a, rd, (int)a.blk_slot[(int)ir.inst_a[id]]); return a64_finish_dst(a, id, fused, rd); }
    return a64_emit_ctrl_inst(a, op, start, count, id);
}

int a64_emit_load_local(struct Arm64* a, int id, int fused) {
    let lid = (int)a.ir.inst_a[id];
    let lreg = (int)a.local_reg[lid];
    if (a64_loc_is_d(lreg) || a64_loc_is_d((int)a.val_reg[id]) || a64_loc_is_d(fused)) {
        return a64_emit_f64_load_local(a, id, fused);
    }
    if (lreg >= 19) { return a64_finish_dst(a, id, fused, lreg); }
    let rd = a64_dst_reg(a, id, fused);
    a64_ldr_sp_any(a, rd, (int)a.local_slot[lid]);
    return a64_finish_dst(a, id, fused, rd);
}

int a64_emit_inst(struct Arm64* a, int start, int count, int id) {
    let ir = a.ir;
    let op = (int)ir.inst_op[id];
    if (op == IR_NOP || (int)a.val_skip[id] != 0) { return 1; }
    if (a64_is_f64_unary(a, op, id)) {
        if ((int)a.val_use[id] == 0 && op != IR_LOAD_VOL) { return 1; }
        return a64_emit_f64_unary(a, op, id, a64_fused_store_reg(a, start, count, id));
    }
    if (op == IR_CONST) {
        if ((int)a.val_use[id] == 0) { return 1; }
        let fused = a64_fused_store_reg(a, start, count, id);
        let rd = a64_dst_reg(a, id, fused);
        a64_mov_imm(a, rd, (int)ir.inst_a[id]);
        return a64_finish_dst(a, id, fused, rd);
    }
    if (op == IR_COPY) {
        if ((int)a.val_use[id] == 0) { return 1; }
        let fused = a64_fused_store_reg(a, start, count, id);
        let rd = a64_dst_reg(a, id, fused);
        a64_mov_rr(a, rd, a64_load_op(a, (int)ir.inst_a[id], rd));
        return a64_finish_dst(a, id, fused, rd);
    }
    if (op == IR_LOAD_LOCAL) {
        if ((int)a.val_use[id] == 0) { return 1; }
        return a64_emit_load_local(a, id, a64_fused_store_reg(a, start, count, id));
    }
    if (op == IR_STORE_LOCAL) {
        let lid = (int)ir.inst_a[id];
        let lreg = (int)a.local_reg[lid];
        if (a64_loc_is_d(lreg) || a64_loc_is_d(a64_val_loc(a, (int)ir.inst_b[id]))) {
            a64_emit_f64_store_local(a, lid, (int)ir.inst_b[id]);
            return 1;
        }
        if (lreg >= 19) { a64_mov_rr(a, lreg, a64_load_op(a, (int)ir.inst_b[id], lreg)); return 1; }
        a64_str_sp_any(a, a64_load_op(a, (int)ir.inst_b[id], 0), (int)a.local_slot[lid]);
        return 1;
    }
    if (ir_op_is_bin(op)) { return a64_emit_bin_inst(a, op, start, count, id); }
    if (op == IR_CMP) { return a64_emit_cmp_inst(a, start, count, id); }
    return a64_emit_mem_or_unary(a, op, start, count, id);
}

void a64_truncate(struct Arm64* a, int rd, int rn, int ty) {
    let as_ty = ty;
    if (!ty_is_ptr(ty) && ty_base(ty) == ty_bool()) { as_ty = ty_u8(); }
    a64_emit_cast_inst(a, rd, rn, as_ty);
}

void a64_spill_one_param(struct Arm64* a, int lid, int rn) {
    let loc = (int)a.local_reg[lid];
    if (a64_loc_is_d(loc)) { a64_mov_loc_x(a, loc, rn); return; }
    let rd = rn;
    if (loc >= 19) { rd = loc; }
    a64_truncate(a, rd, rn, (int)a.ast.local_type[lid]);
    if (loc < 19) { a64_str_sp_any(a, rd, (int)a.local_slot[lid]); }
}

void a64_spill_params(struct Arm64* a, int fid) {
    let plen = (int)a.ast.fn_param_len[fid];
    let lstart = (int)a.ast.fn_local_start[fid];
    let i = 0;
    let steps = 0;
    while (steps < limit_params()) {
        steps += 1;
        if (i >= plen) { return; }
        let rn = i;
        if (i >= 8) {
            let fp_off = 16 + (i - 8) * 8;
            a64_u32(a, (u32)0xF94003A0 | ((u32)((fp_off / 8) & 4095) << (u32)10));
            rn = 0;
        }
        a64_spill_one_param(a, lstart + i, rn);
        i += 1;
    }
    fail_steps("a64 params", limit_params());
}

void a64_init_fn_blks(struct Arm64* a, int fid) {
    let b0 = (int)a.ir.fn_blk_start[fid];
    let bn = (int)a.ir.fn_blk_len[fid];
    let none = (u64)0 - (u64)1;
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_blocks()) {
        steps += 1;
        if (i >= bn) { return; }
        a.blk_pos[b0 + i] = none;
        i += 1;
    }
    fail_steps("a64 init blks", limit_ir_blocks());
}

void a64_finish_fn_blks(struct Arm64* a, int fid) {
    let b0 = (int)a.ir.fn_blk_start[fid];
    let bn = (int)a.ir.fn_blk_len[fid];
    let none = (u64)0 - (u64)1;
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_blocks()) {
        steps += 1;
        if (i >= bn) { return; }
        if (a.blk_pos[b0 + i] == none) { a.blk_pos[b0 + i] = (u64)a.code_len; }
        i += 1;
    }
    fail_steps("a64 finish blks", limit_ir_blocks());
}

void a64_emit_fn(struct Arm64* a, int fid) {
    let ir = a.ir;
    a64_analyze_fn(a, fid);
    a64_init_fn_blks(a, fid);
    a.fn_pos[fid] = (u64)a.code_len;
    let start = (int)ir.fn_inst_start[fid];
    let count = (int)ir.fn_inst_len[fid];
    a64_emit_prologue(a);
    a64_spill_params(a, fid);
    let cur_b = -1;
    let last_op = IR_NOP;
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) {
            a64_finish_fn_blks(a, fid);
            if (last_op != IR_RET) { a64_emit_epilogue(a); }
            return;
        }
        let id = start + i;
        let b = (int)ir.inst_blk[id];
        let adv = 0;
        if (b != cur_b) {
            cur_b = b;
            a.blk_pos[b] = (u64)a.code_len;
            adv = a64_try_emit_loop(a, start, count, id);
        }
        let op = (int)ir.inst_op[id];
        if (op != IR_NOP) { last_op = op; }
        if (adv == 0) { adv = a64_emit_inst(a, start, count, id); }
        i += adv;
    }
    fail_steps("a64 emit fn", limit_ir_insts());
}

void a64_patch_adrp_add(struct Arm64* a, int pos, int pc_addr, int dst_addr) {
    let rd = (int)a.code[pos] & 31;
    let page_dst = dst_addr & (~4095);
    let page_pc = pc_addr & (~4095);
    let pg_diff = (page_dst - page_pc) >> 12;
    let immlo = pg_diff & 3;
    let immhi = (pg_diff >> 2) & 524287;
    a64_patch_u32(a, pos, (u32)0x90000000 | ((u32)immlo << (u32)29) | ((u32)immhi << (u32)5) | (u32)rd);
    let page_off = dst_addr & 4095;
    a64_patch_u32(a, pos + 4, (u32)0x91000000 | ((u32)page_off << (u32)10) | ((u32)rd << (u32)5) | (u32)rd);
}

void a64_patch_fixups(struct Arm64* a, int text_vaddr, int ro_vaddr, int bss_vaddr) {
    let i = 0;
    let steps = 0;
    while (steps < limit_fixups()) {
        steps += 1;
        if (i >= a.fix_len) { return; }
        let pos = (int)a.fix_pos[i];
        let kind = (int)a.fix_kind[i];
        let tgt = (int)a.fix_target[i];
        if (kind == 5 || kind == 9 || kind == 10) {
            let dst_addr = ro_vaddr + tgt;
            if (kind == 9) { dst_addr = bss_vaddr + tgt; }
            if (kind == 10) { dst_addr = text_vaddr + (int)a.fn_pos[tgt]; }
            a64_patch_adrp_add(a, pos, text_vaddr + pos, dst_addr);
        } else {
            let dst = (int)a.blk_pos[tgt];
            if (kind == 3) { dst = (int)a.fn_pos[tgt]; }
            if (kind == 4) { dst = a.rt_print_off; }
            if (kind == 7) { dst = (int)a.rt_pos[tgt]; }
            let rel = (dst - pos) / 4;
            if (kind == 1) { a64_patch_u32(a, pos, (u32)0x14000000 | (u32)(rel & 67108863)); }
            if (kind == 2) { a64_patch_u32(a, pos, (u32)0xB4000000 | ((u32)(rel & 524287) << (u32)5) | (u32)((int)a.code[pos] & 31)); }
            let is_br = ((int)a.code[pos + 3] & 252) == 20;
            if ((kind == 3 || kind == 4 || kind == 7) && is_br) { a64_patch_u32(a, pos, (u32)0x14000000 | (u32)(rel & 67108863)); }
            if ((kind == 3 || kind == 4 || kind == 7) && is_br == false) { a64_patch_u32(a, pos, (u32)0x94000000 | (u32)(rel & 67108863)); }
            if (kind == 6) { a64_patch_u32(a, pos, (u32)0x54000000 | ((u32)(rel & 524287) << (u32)5) | (u32)((int)a.code[pos] & 15)); }
        }
        i += 1;
    }
    fail_steps("a64 fixups", limit_fixups());
}

void a64_find_main(struct Arm64* a) {
    let ast = a.ast;
    let i = 0;
    let steps = 0;
    while (steps < limit_functions()) {
        steps += 1;
        if (i >= ast.fn_len) { return; }
        let ff = (int)ast.fn_file[i];
        let fs = (int)ast.fn_start[i];
        let fe = (int)ast.fn_end[i];
        if (span_is_text(a.files, ff, fs, fe, "main")) { a.main_fn = i; }
        if (span_is_text(a.files, ff, fs, fe, "kmain") && a.main_fn < 0) { a.main_fn = i; }
        i += 1;
    }
    fail_steps("a64 find main", limit_functions());
}

void a64_emit_all(struct Arm64* a) {
    let ast = a.ast;
    a64_find_main(a);
    a64_mark_reachable(a);
    let i = 0;
    let steps = 0;
    while (steps < limit_functions()) {
        steps += 1;
        if (i >= ast.fn_len) {
            a64_emit_all_runtime(a);
            return;
        }
        if ((int)ast.fn_is_extern[i] == 0 && (int)a.fn_reach[i] != 0) { a64_emit_fn(a, i); }
        i += 1;
    }
    fail_steps("a64 emit all", limit_functions());
}