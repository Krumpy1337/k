bool x_ir_loop_edge_ok(struct Ir* ir, int p, int id, int end_id, int bh, int b_hi) {
    let op = (int)ir.inst_op[p];
    if (p < id || p >= end_id) {
        if (op == IR_JMP && (int)ir.inst_a[p] > bh && (int)ir.inst_a[p] <= b_hi) { return false; }
        if (op == IR_BR && (((int)ir.inst_b[p] > bh && (int)ir.inst_b[p] <= b_hi) || ((int)ir.inst_c[p] > bh && (int)ir.inst_c[p] <= b_hi))) { return false; }
        return true;
    }
    if (p < end_id - 1 && (int)ir.inst_blk[p] > bh) {
        if (op == IR_JMP && ((int)ir.inst_a[p] <= bh || (int)ir.inst_a[p] > b_hi)) { return false; }
        if (op == IR_BR && ((int)ir.inst_b[p] <= bh || (int)ir.inst_b[p] > b_hi || (int)ir.inst_c[p] <= bh || (int)ir.inst_c[p] > b_hi)) { return false; }
    }
    return true;
}

bool x_ir_loop_single_entry(struct X64* x, int start, int count, int id, int end_id, int bh) {
    let ir = x.ir;
    let b_hi = (int)ir.inst_blk[end_id - 1];
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) { return true; }
        if (!x_ir_loop_edge_ok(ir, start + i, id, end_id, bh, b_hi)) { return false; }
        i += 1;
    }
    fail_steps("x64 ir loop entry", limit_ir_insts());
    return false;
}

bool x_ir_loop_no_ssa_escape(struct X64* x, int id, int end_id, int fn_end) {
    let ir = x.ir;
    let p = end_id;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (p >= fn_end) { return true; }
        let op = (int)ir.inst_op[p];
        let ia = (int)ir.inst_a[p];
        let ib = (int)ir.inst_b[p];
        if (op == IR_COPY || op == IR_NEG || op == IR_NOT || op == IR_LNOT || op == IR_CAST || op == IR_LOAD_MEM || op == IR_LOAD_VOL || op == IR_RET || op == IR_BR || op == IR_CALL_IND) {
            if (ia >= id && ia < end_id) { return false; }
        }
        if (ir_op_is_bin(op) || op == IR_CMP || op == IR_STORE_MEM || op == IR_STORE_VOL) {
            if ((ia >= id && ia < end_id) || (ib >= id && ib < end_id)) { return false; }
        }
        if ((op == IR_STORE_LOCAL || op == IR_ARG || op == IR_BLK_ARG) && ib >= id && ib < end_id) { return false; }
        p += 1;
    }
    fail_steps("x64 ir loop escape", limit_ir_insts());
    return false;
}

bool x_ir_match_hdr(struct X64* x, int start, int count, int id, int* out_end, int* out_h_end, int* out_i_lid, int* out_lim_imm, int* out_lim_val, int* out_lim_lid) {
    let ir = x.ir;
    let bh = (int)ir.inst_blk[id];
    let h_end = id;
    for (_ in 0..8) {
        if (h_end >= start + count || (int)ir.inst_blk[h_end] != bh) { break; }
        h_end += 1;
    }
    if (h_end - id < 2 || h_end >= start + count) { return false; }
    let cmp_id = h_end - 2;
    let br_id = h_end - 1;
    if ((int)ir.inst_op[cmp_id] != IR_CMP || (int)ir.inst_c[cmp_id] != 285 || (int)ir.inst_op[br_id] != IR_BR || (int)ir.inst_a[br_id] != cmp_id) { return false; }
    for (p in 0..6) {
        if (id + p < cmp_id) {
            let pop = (int)ir.inst_op[id + p];
            if (pop != IR_NOP && pop != IR_LOAD_LOCAL && pop != IR_CONST) { return false; }
        }
    }
    let ia = (int)ir.inst_a[cmp_id];
    let ib = (int)ir.inst_b[cmp_id];
    if ((int)ir.inst_op[ia] != IR_LOAD_LOCAL) { return false; }
    *out_i_lid = (int)ir.inst_a[ia];
    if ((int)x.local_reg[*out_i_lid] < 3) { return false; }
    if ((int)ir.inst_op[ib] == IR_CONST && x_fits_i32((int)ir.inst_a[ib])) {
        *out_lim_imm = 1; *out_lim_val = (int)ir.inst_a[ib]; *out_lim_lid = -1;
    } else if ((int)ir.inst_op[ib] == IR_LOAD_LOCAL && (int)ir.inst_a[ib] != *out_i_lid && (int)x.local_reg[(int)ir.inst_a[ib]] >= 3) {
        *out_lim_imm = 0; *out_lim_lid = (int)ir.inst_a[ib]; *out_lim_val = (int)x.local_reg[*out_lim_lid];
    } else { return false; }
    let b_body = (int)ir.inst_b[br_id];
    let b_exit = (int)ir.inst_c[br_id];
    if ((int)ir.inst_blk[h_end] != b_body) { return false; }
    let end_id = start + (int)x.blk_start[b_exit];
    if (end_id <= h_end + 2 || end_id - id > 48 || (int)ir.inst_op[end_id - 1] != IR_JMP || (int)ir.inst_a[end_id - 1] != bh) { return false; }
    *out_end = end_id;
    *out_h_end = h_end;
    return x_ir_loop_single_entry(x, start, count, id, end_id, bh) && x_ir_loop_no_ssa_escape(x, id, end_id, start + count);
}

bool x_ir_is_add_base_idx(struct Ir* ir, int addr, int* out_base, int i_lid) {
    if ((int)ir.inst_op[addr] != IR_ADD) { return false; }
    let a = (int)ir.inst_a[addr];
    let b = (int)ir.inst_b[addr];
    if ((int)ir.inst_op[a] != IR_LOAD_LOCAL || (int)ir.inst_op[b] != IR_LOAD_LOCAL) { return false; }
    let la = (int)ir.inst_a[a];
    let lb = (int)ir.inst_a[b];
    if (lb == i_lid && la != i_lid) { *out_base = la; return true; }
    if (la == i_lid && lb != i_lid) { *out_base = lb; return true; }
    return false;
}

bool x_ir_is_scaled_idx(struct Ir* ir, int addr, int* out_base, int i_lid, int sh) {
    if ((int)ir.inst_op[addr] != IR_ADD) { return false; }
    let a = (int)ir.inst_a[addr];
    let b = (int)ir.inst_b[addr];
    if ((int)ir.inst_op[a] == IR_LOAD_LOCAL && (int)ir.inst_op[b] == IR_SHL) {
        let idx = (int)ir.inst_a[b];
        let k = (int)ir.inst_b[b];
        if ((int)ir.inst_op[idx] == IR_LOAD_LOCAL && (int)ir.inst_a[idx] == i_lid && (int)ir.inst_op[k] == IR_CONST && (int)ir.inst_a[k] == sh) {
            *out_base = (int)ir.inst_a[a];
            return *out_base != i_lid;
        }
    }
    return false;
}

bool x_ir_is_inc_i(struct Ir* ir, int st_id, int i_lid, int* out_step_imm, int* out_step_lid) {
    if ((int)ir.inst_op[st_id] != IR_STORE_LOCAL || (int)ir.inst_a[st_id] != i_lid) { return false; }
    let add_id = (int)ir.inst_b[st_id];
    if ((int)ir.inst_op[add_id] != IR_ADD) { return false; }
    let aa = (int)ir.inst_a[add_id];
    let ab = (int)ir.inst_b[add_id];
    if ((int)ir.inst_op[aa] != IR_LOAD_LOCAL || (int)ir.inst_a[aa] != i_lid) { return false; }
    if ((int)ir.inst_op[ab] == IR_CONST && (int)ir.inst_a[ab] == 1) { *out_step_imm = 1; *out_step_lid = -1; return true; }
    if ((int)ir.inst_op[ab] == IR_LOAD_LOCAL) { *out_step_imm = 0; *out_step_lid = (int)ir.inst_a[ab]; return true; }
    return false;
}

void x_ir_emit_rep_stosb(struct X64* x, int breg, int i_reg, int lim_imm, int lim_val, int fill) {
    if (lim_imm != 0) { x_mov_ri64(x, 8, lim_val); } else { x_mov_rr(x, 8, lim_val); }
    x_mov_rr(x, 1, 8);
    x_alu_rr(x, 41, 1, i_reg);
    let l_done = x_fresh_label(x);
    x_jcc_label(x, 142, l_done);
    x_lea_sib_disp(x, 9, breg, i_reg, 1, 0);
    x_mov_ri32(x, 0, fill & 255);
    x_mov_rr(x, 10, 7);
    x_mov_rr(x, 7, 9);
    x_rep_stosb(x);
    x_mov_rr(x, 7, 10);
    x_mov_rr(x, i_reg, 8);
    x_mark_label(x, l_done);
}

void x_ir_emit_stride4_bytes(struct X64* x, int breg, int i_reg, int s_reg, int lim_imm, int lim_val, int fill) {
    if (lim_imm != 0) { x_mov_ri64(x, 8, lim_val); } else { x_mov_rr(x, 8, lim_val); }
    let l_tail = x_fresh_label(x);
    let l_done = x_fresh_label(x);
    x_alu_ri(x, 7, s_reg, 0);
    x_jcc_label(x, 142, l_tail);
    x_mov_ri32(x, 10, 268435456);
    x_alu_rr(x, 57, s_reg, 10);
    x_jcc_label(x, 143, l_tail);
    x_alu_ri(x, 7, i_reg, 0);
    x_jcc_label(x, 140, l_tail);
    x_lea_sib_disp(x, 11, s_reg, s_reg, 2, 0);
    x_mov_rr(x, 10, 8);
    x_alu_rr(x, 41, 10, 11);
    x_alu_rr(x, 57, i_reg, 10);
    x_jcc_label(x, 141, l_tail);
    x_lea_sib_disp(x, 0, breg, i_reg, 1, 0);
    let l_fast = x_fresh_label(x);
    x_mark_label(x, l_fast);
    x_mov_mem_store_imm(x, 1, 0, fill);
    x_mov_byte_sib_imm(x, 0, s_reg, 1, fill);
    x_mov_byte_sib_imm(x, 0, s_reg, 2, fill);
    x_mov_byte_sib_imm(x, 0, 11, 1, fill);
    x_lea_sib_disp(x, 0, 0, s_reg, 4, 0);
    x_lea_sib_disp(x, i_reg, i_reg, s_reg, 4, 0);
    x_alu_rr(x, 57, i_reg, 10);
    x_jcc_label(x, 140, l_fast);
    x_mark_label(x, l_tail);
    x_alu_rr(x, 57, i_reg, 8);
    x_jcc_label(x, 141, l_done);
    x_mov_byte_sib_imm(x, breg, i_reg, 1, fill);
    x_alu_rr(x, 1, i_reg, s_reg);
    x_jmp_label(x, l_tail);
    x_mark_label(x, l_done);
}

void x_ir_emit_loop_limit(struct X64* x, int i_reg, int lim_imm, int lim_val, int width, int l_skip) {
    if (lim_imm != 0) { x_mov_ri64(x, 8, lim_val); } else { x_mov_rr(x, 8, lim_val); }
    x_mov_rr(x, 10, 8);
    x_alu_ri(x, 5, 10, width);
    x_jcc_label(x, 128, l_skip);
    x_alu_rr(x, 57, i_reg, 10);
    x_jcc_label(x, 143, l_skip);
}

void x_ir_emit_splat_u64(struct X64* x, int xmm, int bits) {
    x_mov_ri64(x, 0, bits);
    x_movq_xmm_r(x, xmm, 0);
    x_sse2_xx(x, 108, xmm, xmm);
}

void x_ir_emit_seq_u8_vec(struct X64* x, int breg, int i_reg, int lim_imm, int lim_val) {
    let l_tail = x_fresh_label(x);
    let l_done = x_fresh_label(x);
    x_ir_emit_loop_limit(x, i_reg, lim_imm, lim_val, 32, l_tail);
    x_mov_ri64(x, 0, 506097522914230528);
    x_movq_xmm_r(x, 0, 0);
    x_mov_ri64(x, 0, 1084818905618843912);
    x_movq_xmm_r(x, 1, 0);
    x_sse2_xx(x, 108, 0, 1);
    x_mov_ri64(x, 1, 72340172838076673);
    x_mov_rr(x, 0, i_reg);
    x_norm_rax(x, 1, false);
    x_imul_rr(x, 0, 1);
    x_movq_xmm_r(x, 1, 0);
    x_sse2_xx(x, 108, 1, 1);
    x_sse2_xx(x, 252, 0, 1);
    x_ir_emit_splat_u64(x, 2, 1157442765409226768);
    x_ir_emit_splat_u64(x, 3, 2314885530818453536);
    x_sse2_xx(x, 252, 2, 0);
    let l_vec = x_fresh_label(x);
    x_mark_label(x, l_vec);
    x_movdqu_store_sib(x, 0, breg, i_reg, 1, 0);
    x_movdqu_store_sib(x, 2, breg, i_reg, 1, 16);
    x_sse2_xx(x, 252, 0, 3);
    x_sse2_xx(x, 252, 2, 3);
    x_alu_ri(x, 0, i_reg, 32);
    x_alu_rr(x, 57, i_reg, 10);
    x_jcc_label(x, 142, l_vec);
    x_mark_label(x, l_tail);
    x_alu_rr(x, 57, i_reg, 8);
    x_jcc_label(x, 141, l_done);
    let l_one = x_fresh_label(x);
    x_mark_label(x, l_one);
    x_mov_sib_store_r(x, 1, breg, i_reg, i_reg);
    x_alu_ri(x, 0, i_reg, 1);
    x_alu_rr(x, 57, i_reg, 8);
    x_jcc_label(x, 140, l_one);
    x_mark_label(x, l_done);
}

bool x_ir_is_low_byte_of(struct Ir* ir, int val, int lid) {
    let v = val;
    for (_ in 0..4) {
        let op = (int)ir.inst_op[v];
        if (op == IR_LOAD_LOCAL) { return (int)ir.inst_a[v] == lid; }
        if (op == IR_CAST && (ty_is_float((int)ir.inst_ty[v]) || ty_is_float((int)ir.inst_b[v]) || ty_base((int)ir.inst_ty[v]) == 9)) { return false; }
        if (op == IR_AND) {
            let k = (int)ir.inst_b[v];
            if ((int)ir.inst_op[k] != IR_CONST || ((int)ir.inst_a[k] & 255) != 255) { return false; }
        }
        if (op != IR_CAST && op != IR_AND) { return false; }
        v = (int)ir.inst_a[v];
    }
    return false;
}

bool x_ir_scan_byte_store(struct Ir* ir, int h_end, int end_id, int* out_mem, int* out_inc) {
    *out_mem = -1;
    *out_inc = -1;
    for (k in 0..40) {
        let p = h_end + k;
        if (p >= end_id - 1) { return true; }
        let op = (int)ir.inst_op[p];
        if (op == IR_STORE_MEM) { if (*out_mem >= 0) { return false; } *out_mem = p; }
        if (op == IR_STORE_LOCAL) { if (*out_inc >= 0) { return false; } *out_inc = p; }
        if (op == IR_JMP && (p + 1 >= end_id - 1 || (int)ir.inst_a[p] != (int)ir.inst_blk[p + 1])) { return false; }
        if (op != IR_STORE_MEM && op != IR_STORE_LOCAL && op != IR_JMP && op != IR_NOP && op != IR_CONST && op != IR_LOAD_LOCAL && op != IR_ADD && op != IR_AND && op != IR_CAST) {
            return false;
        }
    }
    return true;
}

int x_ir_try_byte_store_loop(struct X64* x, int h_end, int end_id, int i_lid, int lim_imm, int lim_val, int lim_lid) {
    let ir = x.ir;
    let st_mem = -1;
    let st_inc = -1;
    if (!x_ir_scan_byte_store(ir, h_end, end_id, &st_mem, &st_inc)) { return 0; }
    if (st_mem < 0 || st_inc < st_mem || ast_type_size(x.ast, (int)ir.inst_ty[st_mem]) != 1) { return 0; }
    let vb = (int)ir.inst_b[st_mem];
    let is_seq = x_ir_is_low_byte_of(ir, vb, i_lid);
    if (is_seq && (x.target == 1 || x.target == 3 || x.fn_has_xmm_local != 0)) { return 0; }
    if (!is_seq && (int)ir.inst_op[vb] != IR_CONST) { return 0; }
    let base_lid = -1;
    if (!x_ir_is_add_base_idx(ir, (int)ir.inst_a[st_mem], &base_lid, i_lid)) { return 0; }
    let breg = (int)x.local_reg[base_lid];
    if (breg < 3 || base_lid == lim_lid) { return 0; }
    let step_imm = 0; let step_lid = -1;
    if (!x_ir_is_inc_i(ir, st_inc, i_lid, &step_imm, &step_lid)) { return 0; }
    let fill = (int)ir.inst_a[vb] & 255;
    let i_reg = (int)x.local_reg[i_lid];
    if (is_seq) {
        if (step_imm != 1) { return 0; }
        x_ir_emit_seq_u8_vec(x, breg, i_reg, lim_imm, lim_val);
        return 1;
    }
    if (step_imm == 1) {
        x_ir_emit_rep_stosb(x, breg, i_reg, lim_imm, lim_val, fill);
        return 1;
    }
    if (step_lid == i_lid || step_lid == base_lid || step_lid == lim_lid) { return 0; }
    let s_reg = (int)x.local_reg[step_lid];
    if (s_reg < 3) { return 0; }
    x_ir_emit_stride4_bytes(x, breg, i_reg, s_reg, lim_imm, lim_val, fill);
    return 1;
}

void x_ir_emit_add_lanes(struct X64* x, int acc_reg) {
    x_sse2_xx(x, 212, 2, 4);
    x_movapd_xx(x, 0, 2);
    x_psrldq_xi8(x, 0, 8);
    x_sse2_xx(x, 212, 2, 0);
    x_movq_r_xmm(x, 0, 2);
    x_alu_rr(x, 1, acc_reg, 0);
}

void x_ir_emit_sum_tail(struct X64* x, int esz, int breg, int i_reg, int acc_reg) {
    let l_done = x_fresh_label(x);
    let l_one = x_fresh_label(x);
    x_alu_rr(x, 57, i_reg, 8);
    x_jcc_label(x, 141, l_done);
    x_mark_label(x, l_one);
    x_mov_sib_load(x, esz, false, breg, i_reg);
    x_alu_rr(x, 1, acc_reg, 0);
    x_alu_ri(x, 0, i_reg, 1);
    x_alu_rr(x, 57, i_reg, 8);
    x_jcc_label(x, 140, l_one);
    x_mark_label(x, l_done);
}

void x_ir_emit_sum_u8_step(struct X64* x, int tmp, int sum, int breg, int i_reg, int disp) {
    x_movdqu_load_sib(x, tmp, breg, i_reg, 1, disp);
    x_sse2_xx(x, 246, tmp, 1);
    x_sse2_xx(x, 212, sum, tmp);
}

void x_ir_emit_sum_u8_vec(struct X64* x, int breg, int i_reg, int acc_reg, int lim_imm, int lim_val) {
    let l_tail = x_fresh_label(x);
    let l_vec = x_fresh_label(x);
    x_ir_emit_loop_limit(x, i_reg, lim_imm, lim_val, 32, l_tail);
    x_xorpd_xx(x, 1, 1);
    x_xorpd_xx(x, 2, 2);
    x_xorpd_xx(x, 4, 4);
    x_mark_label(x, l_vec);
    x_ir_emit_sum_u8_step(x, 0, 2, breg, i_reg, 0);
    x_ir_emit_sum_u8_step(x, 3, 4, breg, i_reg, 16);
    x_alu_ri(x, 0, i_reg, 32);
    x_alu_rr(x, 57, i_reg, 10);
    x_jcc_label(x, 142, l_vec);
    x_ir_emit_add_lanes(x, acc_reg);
    x_mark_label(x, l_tail);
    x_ir_emit_sum_tail(x, 1, breg, i_reg, acc_reg);
}

void x_ir_emit_sum_u32_step(struct X64* x, int breg, int i_reg, int disp) {
    x_movdqu_load_sib(x, 0, breg, i_reg, 4, disp);
    x_movapd_xx(x, 3, 0);
    x_sse2_xx(x, 98, 0, 1);
    x_sse2_xx(x, 106, 3, 1);
    x_sse2_xx(x, 212, 2, 0);
    x_sse2_xx(x, 212, 4, 3);
}

void x_ir_emit_sum_u32_vec(struct X64* x, int breg, int i_reg, int acc_reg, int lim_imm, int lim_val) {
    let l_tail = x_fresh_label(x);
    let l_vec = x_fresh_label(x);
    x_ir_emit_loop_limit(x, i_reg, lim_imm, lim_val, 8, l_tail);
    x_xorpd_xx(x, 1, 1);
    x_xorpd_xx(x, 2, 2);
    x_xorpd_xx(x, 4, 4);
    x_mark_label(x, l_vec);
    x_ir_emit_sum_u32_step(x, breg, i_reg, 0);
    x_ir_emit_sum_u32_step(x, breg, i_reg, 16);
    x_alu_ri(x, 0, i_reg, 8);
    x_alu_rr(x, 57, i_reg, 10);
    x_jcc_label(x, 142, l_vec);
    x_ir_emit_add_lanes(x, acc_reg);
    x_mark_label(x, l_tail);
    x_ir_emit_sum_tail(x, 4, breg, i_reg, acc_reg);
}

bool x_ir_scan_sum_vec(struct Ir* ir, int h_end, int end_id, int* out_ld, int* out_acc, int* out_inc) {
    *out_ld = -1; *out_acc = -1; *out_inc = -1;
    for (k in 0..40) {
        let p = h_end + k;
        if (p >= end_id - 1) { return true; }
        let op = (int)ir.inst_op[p];
        if (op == IR_LOAD_MEM) { if (*out_ld >= 0) { return false; } *out_ld = p; }
        if (op == IR_STORE_LOCAL) {
            if (*out_acc >= 0 && *out_inc >= 0) { return false; }
            if (*out_acc < 0) { *out_acc = p; } else { *out_inc = p; }
        }
        if (op == IR_JMP && (p + 1 >= end_id - 1 || (int)ir.inst_a[p] != (int)ir.inst_blk[p + 1])) { return false; }
        if (op != IR_LOAD_MEM && op != IR_STORE_LOCAL && op != IR_JMP && op != IR_NOP && op != IR_CONST && op != IR_LOAD_LOCAL && op != IR_ADD && op != IR_SHL && op != IR_CAST && op != IR_COPY) {
            return false;
        }
    }
    return true;
}

int x_ir_try_sum_vec_loop(struct X64* x, int h_end, int end_id, int i_lid, int lim_imm, int lim_val, int lim_lid) {
    if (x.target == 1 || x.target == 3 || x.fn_has_xmm_local != 0) { return 0; }
    let ir = x.ir;
    let ld_id = -1; let st_acc = -1; let st_inc = -1;
    if (!x_ir_scan_sum_vec(ir, h_end, end_id, &ld_id, &st_acc, &st_inc)) { return 0; }
    if (ld_id < 0 || st_acc < ld_id || st_inc < st_acc) { return 0; }
    let elem_ty = (int)ir.inst_ty[ld_id];
    let tb = ty_base(elem_ty);
    if (tb != 3 && tb != 5) { return 0; }
    let base_lid = -1;
    let addr = (int)ir.inst_a[ld_id];
    if (tb == 3 && !x_ir_is_add_base_idx(ir, addr, &base_lid, i_lid)) { return 0; }
    if (tb == 5 && !x_ir_is_scaled_idx(ir, addr, &base_lid, i_lid, 2)) { return 0; }
    let acc_lid = (int)ir.inst_a[st_acc];
    let acc_add = (int)ir.inst_b[st_acc];
    if (acc_lid == i_lid || acc_lid == base_lid || acc_lid == lim_lid || base_lid == lim_lid) { return 0; }
    if ((int)x.local_reg[base_lid] < 3 || (int)x.local_reg[acc_lid] < 3 || (int)ir.inst_op[acc_add] != IR_ADD) { return 0; }
    let aa = (int)ir.inst_a[acc_add]; let ab = (int)ir.inst_b[acc_add];
    let ev = ld_id;
    for (k in 1..40) {
        let p = ld_id + k;
        if (p >= st_acc) { break; }
        let pop = (int)ir.inst_op[p];
        if ((pop == IR_CAST || pop == IR_COPY) && (int)ir.inst_a[p] == ev) { ev = p; }
    }
    let ok_acc = ((int)ir.inst_op[aa] == IR_LOAD_LOCAL && (int)ir.inst_a[aa] == acc_lid && ab == ev) || ((int)ir.inst_op[ab] == IR_LOAD_LOCAL && (int)ir.inst_a[ab] == acc_lid && aa == ev);
    let step_imm = 0; let step_lid = -1;
    if (!ok_acc || !x_ir_is_inc_i(ir, st_inc, i_lid, &step_imm, &step_lid) || step_imm != 1) { return 0; }
    if (tb == 3) { x_ir_emit_sum_u8_vec(x, (int)x.local_reg[base_lid], (int)x.local_reg[i_lid], (int)x.local_reg[acc_lid], lim_imm, lim_val); }
    else { x_ir_emit_sum_u32_vec(x, (int)x.local_reg[base_lid], (int)x.local_reg[i_lid], (int)x.local_reg[acc_lid], lim_imm, lim_val); }
    return 1;
}

void x_ir_emit_cnt_u8_vec(struct X64* x, int breg, int i_reg, int cnt_reg, int lim_imm, int lim_val, int cop) {
    let l_tail = x_fresh_label(x);
    let l_done = x_fresh_label(x);
    x_ir_emit_loop_limit(x, i_reg, lim_imm, lim_val, 16, l_tail);
    x_xorpd_xx(x, 1, 1);
    x_xorpd_xx(x, 2, 2);
    x_ir_emit_splat_u64(x, 3, 72340172838076673);
    let l_vec = x_fresh_label(x);
    x_mark_label(x, l_vec);
    x_movdqu_load_sib(x, 0, breg, i_reg, 1, 0);
    x_sse2_xx(x, 116, 0, 1);
    if (cop == 28) { x_sse2_xx(x, 223, 0, 3); } else { x_sse2_xx(x, 219, 0, 3); }
    x_sse2_xx(x, 246, 0, 1);
    x_sse2_xx(x, 212, 2, 0);
    x_alu_ri(x, 0, i_reg, 16);
    x_alu_rr(x, 57, i_reg, 10);
    x_jcc_label(x, 142, l_vec);
    x_movapd_xx(x, 0, 2);
    x_psrldq_xi8(x, 0, 8);
    x_sse2_xx(x, 212, 2, 0);
    x_movq_r_xmm(x, 0, 2);
    x_alu_rr(x, 1, cnt_reg, 0);
    x_mark_label(x, l_tail);
    x_alu_rr(x, 57, i_reg, 8);
    x_jcc_label(x, 141, l_done);
    x_mov_sib_load(x, 1, false, breg, i_reg);
    x_alu_ri(x, 7, 0, 0);
    x_lea_reg_disp(x, 10, cnt_reg, 1);
    if (cop == 28) { x_cmovcc_rr(x, 133, cnt_reg, 10); } else { x_cmovcc_rr(x, 132, cnt_reg, 10); }
    x_alu_ri(x, 0, i_reg, 1);
    x_jmp_label(x, l_tail);
    x_mark_label(x, l_done);
}

bool x_ir_scan_cnt_vec(struct Ir* ir, int h_end, int end_id, int* out_ld, int* out_cmp, int* out_br, int* out_cnt, int* out_inc) {
    *out_ld = -1; *out_cmp = -1; *out_br = -1; *out_cnt = -1; *out_inc = -1;
    for (k in 0..40) {
        let p = h_end + k;
        if (p >= end_id - 1) { return true; }
        let op = (int)ir.inst_op[p];
        if (op == IR_LOAD_MEM) { if (*out_ld >= 0) { return false; } *out_ld = p; }
        if (op == IR_CMP) { if (*out_cmp >= 0) { return false; } *out_cmp = p; }
        if (op == IR_BR) { if (*out_br >= 0) { return false; } *out_br = p; }
        if (op == IR_STORE_LOCAL) {
            if (*out_cnt >= 0 && *out_inc >= 0) { return false; }
            if (*out_cnt < 0) { *out_cnt = p; } else { *out_inc = p; }
        }
        if (op != IR_LOAD_MEM && op != IR_CMP && op != IR_BR && op != IR_STORE_LOCAL && op != IR_NOP && op != IR_CONST && op != IR_LOAD_LOCAL && op != IR_ADD && op != IR_JMP && op != IR_CAST) {
            return false;
        }
    }
    return true;
}

int x_ir_try_cnt_vec_loop(struct X64* x, int h_end, int end_id, int i_lid, int lim_imm, int lim_val, int lim_lid) {
    if (x.target == 1 || x.target == 3 || x.fn_has_xmm_local != 0) { return 0; }
    let ir = x.ir;
    let ld_id = -1; let cmp2 = -1; let br2 = -1; let st_cnt = -1; let st_inc = -1;
    if (!x_ir_scan_cnt_vec(ir, h_end, end_id, &ld_id, &cmp2, &br2, &st_cnt, &st_inc)) { return 0; }
    if (ld_id < 0 || cmp2 < ld_id || br2 != cmp2 + 1 || st_cnt < br2 || st_inc < st_cnt) { return 0; }
    if (ast_type_size(x.ast, (int)ir.inst_ty[ld_id]) != 1 || (int)ir.inst_a[br2] != cmp2) { return 0; }
    let flags2 = (int)ir.inst_c[cmp2];
    let cop = flags2 & 255;
    if ((flags2 & 512) != 0 || (cop != 27 && cop != 28)) { return 0; }
    let c2a = (int)ir.inst_a[cmp2]; let c2b = (int)ir.inst_b[cmp2];
    if (c2a != ld_id || (int)ir.inst_op[c2b] != IR_CONST || (int)ir.inst_a[c2b] != 0) { return 0; }
    let base_lid = -1;
    if (!x_ir_is_add_base_idx(ir, (int)ir.inst_a[ld_id], &base_lid, i_lid)) { return 0; }
    let cnt_lid = (int)ir.inst_a[st_cnt];
    if (cnt_lid == i_lid || cnt_lid == base_lid || cnt_lid == lim_lid || base_lid == lim_lid) { return 0; }
    if ((int)x.local_reg[base_lid] < 3 || (int)x.local_reg[cnt_lid] < 3) { return 0; }
    let d1 = 0; let d2 = -1;
    if (!x_ir_is_inc_i(ir, st_cnt, cnt_lid, &d1, &d2) || d1 != 1) { return 0; }
    if (!x_ir_is_inc_i(ir, st_inc, i_lid, &d1, &d2) || d1 != 1) { return 0; }
    if ((int)ir.inst_blk[st_cnt] != (int)ir.inst_b[br2]) { return 0; }
    x_ir_emit_cnt_u8_vec(x, (int)x.local_reg[base_lid], (int)x.local_reg[i_lid], (int)x.local_reg[cnt_lid], lim_imm, lim_val, cop);
    return 1;
}

int x_ir_try_emit_loop(struct X64* x, int start, int count, int id) {
    if (x.trace_enabled != 0) { return 0; }
    let end_id = 0; let h_end = 0; let i_lid = 0;
    let lim_imm = 0; let lim_val = 0; let lim_lid = -1;
    if (!x_ir_match_hdr(x, start, count, id, &end_id, &h_end, &i_lid, &lim_imm, &lim_val, &lim_lid)) { return 0; }
    if (x_ir_try_byte_store_loop(x, h_end, end_id, i_lid, lim_imm, lim_val, lim_lid) != 0) { return end_id - id; }
    if (x_ir_try_sum_vec_loop(x, h_end, end_id, i_lid, lim_imm, lim_val, lim_lid) != 0) { return end_id - id; }
    if (x_ir_try_cnt_vec_loop(x, h_end, end_id, i_lid, lim_imm, lim_val, lim_lid) != 0) { return end_id - id; }
    return 0;
}
