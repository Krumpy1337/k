int a64_cond_from_tok(int tok_op) {
    if (tok_op == 27) { return 0; }
    if (tok_op == 28) { return 1; }
    if (tok_op == 29) { return 11; }
    if (tok_op == 30) { return 13; }
    if (tok_op == 31) { return 12; }
    return 10;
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
    let p = 0;
    let steps = 0;
    while (steps < limit_ptr_depth()) {
        steps += 1;
        if (p >= a.cur_saved) { return; }
        a64_stp_sp(a, 19 + p, 20 + p, p * 8);
        p += 2;
    }
    fail_steps("a64 prologue save", limit_ptr_depth());
}

void a64_emit_epilogue(struct Arm64* a) {
    if (a.cur_is_leaf != 0 && a.cur_frame == 0 && a.cur_saved == 0) {
        a64_u32(a, (u32)0xD65F03C0);
        return;
    }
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
        a64_ldp_sp(a, 19 + p, 20 + p, p * 8);
        p += 2;
    }
    fail_steps("a64 epilogue restore", limit_ptr_depth());
}

int a64_load_op(struct Arm64* a, int id, int scratch) {
    let ir = a.ir;
    let op = (int)ir.inst_op[id];
    let skip = (int)a.val_skip[id];
    if (op == IR_LOAD_LOCAL && skip == 1) {
        return (int)a.local_reg[(int)ir.inst_a[id]];
    }
    if (op == IR_CONST && (skip == 2 || skip == 3)) {
        a64_mov_imm(a, scratch, (int)ir.inst_a[id]);
        return scratch;
    }
    let treg = (int)a.val_reg[id];
    if (treg >= 9) { return treg; }
    a64_ldr_sp(a, scratch, (int)a.val_slot[id]);
    return scratch;
}

int a64_dst_reg(struct Arm64* a, int id, int fused) {
    if (fused >= 19) { return fused; }
    let treg = (int)a.val_reg[id];
    if (treg >= 9) { return treg; }
    return 0;
}

int a64_finish_dst(struct Arm64* a, int id, int fused, int rd) {
    if (fused >= 19) { return 2; }
    if ((int)a.val_reg[id] >= 9) { return 1; }
    a64_str_sp(a, rd, (int)a.val_slot[id]);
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
    if (op == IR_DIV) { a64_alu_rr(a, (u32)0x9AC00C00, rd, rn, rm); return; }
    if (op == IR_MOD) {
        a64_alu_rr(a, (u32)0x9AC00C00, 2, rn, rm);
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
    if ((sk == 2 || sk == 3) && op == IR_AND) {
        return a64_and_mask_imm(a, rd, rn, imm);
    }
    if (sk == 2 && op == IR_MUL) {
        if (imm == 3) { a64_add_lsl(a, rd, rn, rn, 1); return true; }
        if (imm == 5) { a64_add_lsl(a, rd, rn, rn, 2); return true; }
        if (imm == 9) { a64_add_lsl(a, rd, rn, rn, 3); return true; }
    }
    return false;
}

int a64_emit_bin_inst(struct Arm64* a, int op, int start, int count, int id) {
    let ir = a.ir;
    let ia = (int)ir.inst_a[id];
    let ib = (int)ir.inst_b[id];
    let is_signed = ty_is_signed((int)ir.inst_ty[id]);
    let fused = a64_fused_store_reg(a, start, count, id);
    let rd = a64_dst_reg(a, id, fused);
    let rn = a64_load_op(a, ia, 0);
    if (a64_try_emit_bin_imm(a, op, rd, rn, ib, is_signed) == false) {
        let rm = a64_load_op(a, ib, 1);
        a64_emit_bin_op(a, op, rd, rn, rm, is_signed);
    }
    return a64_finish_dst(a, id, fused, rd);
}

int a64_emit_cmp_inst(struct Arm64* a, int start, int count, int id) {
    let ir = a.ir;
    let ia = (int)ir.inst_a[id];
    let ib = (int)ir.inst_b[id];
    let tcond = a64_cond_from_tok((int)ir.inst_c[id]);
    let rn = a64_load_op(a, ia, 0);
    if ((int)ir.inst_op[ib] == IR_CONST && (int)a.val_skip[ib] == 2) {
        a64_cmp_imm(a, rn, (int)ir.inst_a[ib]);
    } else {
        let rm = a64_load_op(a, ib, 1);
        a64_cmp_rr(a, rn, rm);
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

void a64_emit_assert(struct Arm64* a) {
    a64_u32(a, (u32)0xB5000080);
    a64_mov_imm(a, 0, 101);
    if (a.target == 4) {
        a64_mov_imm(a, 16, 1);
        a64_svc(a, 128);
        return;
    }
    a64_mov_imm(a, 8, 93);
    a64_svc(a, 0);
}

int a64_emit_ctrl_inst(struct Arm64* a, int op, int start, int count, int id) {
    let ir = a.ir;
    if (op == IR_JMP) {
        let tgt = (int)ir.inst_a[id];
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
        return 1;
    }
    if (op == IR_CALL) {
        let callee = (int)ir.inst_a[id];
        if (callee == -10) { a64_add_fix(a, a.code_len, 4, 0); a64_u32(a, (u32)0x94000000); return 1; }
        if (callee == -28) { a64_emit_assert(a); return 1; }
        if (callee < 0) { return 1; }
        let ek = a64_extern_kind(a, callee);
        if (ek == 1) { a64_add_fix(a, a.code_len, 7, 0); }
        if (ek == 2) { a64_add_fix(a, a.code_len, 8, 0); }
        if (ek == 0) { a64_add_fix(a, a.code_len, 3, callee); }
        a64_u32(a, (u32)0x94000000);
        let fused = a64_fused_store_reg(a, start, count, id);
        if (fused >= 19) { a64_mov_rr(a, fused, 0); return 2; }
        if ((int)a.val_reg[id] >= 9) { a64_mov_rr(a, (int)a.val_reg[id], 0); return 1; }
        if ((int)a.val_use[id] > 0) { a64_str_sp(a, 0, (int)a.val_slot[id]); }
    }
    return 1;
}

void a64_emit_load_mem(struct Arm64* a, int addr, int rd, int sz) {
    let ir = a.ir;
    let ask = (int)a.val_skip[addr];
    if (ask == 4) {
        let rb = a64_load_op(a, (int)ir.inst_a[addr], 0);
        let ri = a64_load_op(a, (int)ir.inst_b[addr], 1);
        a64_ldr_idx(a, rd, rb, ri, sz, 0);
        return;
    }
    if (ask == 5) {
        let rb = a64_load_op(a, (int)ir.inst_a[addr], 0);
        let ri = a64_load_op(a, (int)ir.inst_a[(int)ir.inst_b[addr]], 1);
        a64_ldr_idx(a, rd, rb, ri, sz, 1);
        return;
    }
    let rp = a64_load_op(a, addr, 0);
    a64_ldr_reg(a, rd, rp, sz);
}

void a64_emit_store_mem(struct Arm64* a, int id, int addr, int sz) {
    let ir = a.ir;
    let ask = (int)a.val_skip[addr];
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
    let sz = ast_type_size(a.ast, (int)ir.inst_ty[id]);
    let fused = a64_fused_store_reg(a, start, count, id);
    let rd = a64_dst_reg(a, id, fused);
    if (op == IR_NEG) {
        let rn = a64_load_op(a, (int)ir.inst_a[id], 0);
        a64_alu_rr(a, (u32)0xCB000000, rd, 31, rn);
        return a64_finish_dst(a, id, fused, rd);
    }
    if (op == IR_NOT) {
        let rn = a64_load_op(a, (int)ir.inst_a[id], 0);
        a64_alu_rr(a, (u32)0xAA200000, rd, 31, rn);
        return a64_finish_dst(a, id, fused, rd);
    }
    if (op == IR_ADDR_LOCAL) {
        a64_add_imm(a, rd, 31, (int)a.local_slot[(int)ir.inst_a[id]]);
        return a64_finish_dst(a, id, fused, rd);
    }
    if (op == IR_STR) {
        let ro = a64_intern_str(a, (int)ir.inst_a[id]);
        a64_add_fix(a, a.code_len, 5, ro);
        a64_u32(a, (u32)0x10000000 | (u32)(rd & 31));
        return a64_finish_dst(a, id, fused, rd);
    }
    if (op == IR_LOAD_MEM) {
        a64_emit_load_mem(a, (int)ir.inst_a[id], rd, sz);
        return a64_finish_dst(a, id, fused, rd);
    }
    if (op == IR_STORE_MEM) {
        a64_emit_store_mem(a, id, (int)ir.inst_a[id], sz);
        return 1;
    }
    return a64_emit_ctrl_inst(a, op, start, count, id);
}

int a64_emit_inst(struct Arm64* a, int start, int count, int id) {
    let ir = a.ir;
    let op = (int)ir.inst_op[id];
    if (op == IR_NOP || (int)a.val_skip[id] != 0) { return 1; }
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
        let r = a64_load_op(a, (int)ir.inst_a[id], rd);
        a64_mov_rr(a, rd, r);
        return a64_finish_dst(a, id, fused, rd);
    }
    if (op == IR_LOAD_LOCAL) {
        if ((int)a.val_use[id] == 0) { return 1; }
        let lid = (int)ir.inst_a[id];
        let lreg = (int)a.local_reg[lid];
        let treg = (int)a.val_reg[id];
        if (lreg >= 19 && treg >= 9) { a64_mov_rr(a, treg, lreg); return 1; }
        if (lreg >= 19) { a64_str_sp(a, lreg, (int)a.val_slot[id]); return 1; }
        let rd = a64_dst_reg(a, id, 0);
        a64_ldr_sp(a, rd, (int)a.local_slot[lid]);
        return a64_finish_dst(a, id, 0, rd);
    }
    if (op == IR_STORE_LOCAL) {
        let lid = (int)ir.inst_a[id];
        let lreg = (int)a.local_reg[lid];
        if (lreg >= 19) { a64_mov_rr(a, lreg, a64_load_op(a, (int)ir.inst_b[id], lreg)); return 1; }
        let r = a64_load_op(a, (int)ir.inst_b[id], 0);
        a64_str_sp(a, r, (int)a.local_slot[lid]);
        return 1;
    }
    if (ir_op_is_bin(op)) { return a64_emit_bin_inst(a, op, start, count, id); }
    if (op == IR_CMP) { return a64_emit_cmp_inst(a, start, count, id); }
    return a64_emit_mem_or_unary(a, op, start, count, id);
}

void a64_spill_params(struct Arm64* a, int fid) {
    let plen = (int)a.ast.fn_param_len[fid];
    let lstart = (int)a.ast.fn_local_start[fid];
    let i = 0;
    let steps = 0;
    while (steps < limit_params()) {
        steps += 1;
        if (i >= plen || i >= 8) { return; }
        let lid = lstart + i;
        let lreg = (int)a.local_reg[lid];
        if (lreg >= 19) { a64_mov_rr(a, lreg, i); }
        else { a64_str_sp(a, i, (int)a.local_slot[lid]); }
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
        if (b != cur_b) { cur_b = b; a.blk_pos[b] = (u64)a.code_len; }
        let op = (int)ir.inst_op[id];
        if (op != IR_NOP) { last_op = op; }
        i += a64_emit_inst(a, start, count, id);
    }
    fail_steps("a64 emit fn", limit_ir_insts());
}

void a64_emit_rt_print(struct Arm64* a) {
    a.rt_print_off = a.code_len;
    a64_mov_rr(a, 1, 0);
    a64_mov_imm(a, 2, 0);
    let lp = a.code_len;
    a64_alu_rr(a, (u32)0x8B000000, 3, 1, 2);
    a64_ldr_reg(a, 4, 3, 1);
    let cbz_pos = a.code_len;
    a64_u32(a, (u32)0xB4000004);
    a64_add_imm(a, 2, 2, 1);
    let back = (lp - a.code_len) / 4;
    a64_u32(a, (u32)0x14000000 | (u32)(back & 67108863));
    let done_rel = (a.code_len - cbz_pos) / 4;
    a64_patch_u32(a, cbz_pos, (u32)0xB4000004 | ((u32)(done_rel & 524287) << (u32)5));
    a64_mov_imm(a, 0, 1);
    if (a.target == 4) {
        a64_mov_imm(a, 16, 4);
        a64_svc(a, 128);
    } else {
        a64_mov_imm(a, 8, 64);
        a64_svc(a, 0);
    }
    a64_u32(a, (u32)0xD65F03C0);
}

void a64_emit_rt_reserve(struct Arm64* a) {
    a.rt_reserve_off = a.code_len;
    a64_mov_rr(a, 1, 0);
    a64_mov_imm(a, 0, 0);
    a64_mov_imm(a, 2, 3);
    if (a.target == 4) { a64_mov_imm(a, 3, 4098); }
    else { a64_mov_imm(a, 3, 34); }
    a64_mov_imm(a, 4, -1);
    a64_mov_imm(a, 5, 0);
    if (a.target == 4) { a64_mov_imm(a, 16, 197); a64_svc(a, 128); }
    else { a64_mov_imm(a, 8, 222); a64_svc(a, 0); }
    a64_u32(a, (u32)0xD65F03C0);
}

void a64_emit_rt_write(struct Arm64* a) {
    a.rt_write_off = a.code_len;
    if (a.target == 4) { a64_mov_imm(a, 16, 4); a64_svc(a, 128); }
    else { a64_mov_imm(a, 8, 64); a64_svc(a, 0); }
    a64_u32(a, (u32)0xD65F03C0);
}

void a64_patch_fixups(struct Arm64* a, int ro_base) {
    let i = 0;
    let steps = 0;
    while (steps < limit_fixups()) {
        steps += 1;
        if (i >= a.fix_len) { return; }
        let pos = (int)a.fix_pos[i];
        let kind = (int)a.fix_kind[i];
        let tgt = (int)a.fix_target[i];
        let dst = (int)a.blk_pos[tgt];
        if (kind == 3) { dst = (int)a.fn_pos[tgt]; }
        if (kind == 4) { dst = a.rt_print_off; }
        if (kind == 7) { dst = a.rt_reserve_off; }
        if (kind == 8) { dst = a.rt_write_off; }
        if (kind == 5) {
            let d = (ro_base + tgt) - pos;
            let rd = (int)a.code[pos] & 31;
            a64_patch_u32(a, pos, (u32)0x10000000 | ((u32)(d & 3) << (u32)29) | ((u32)((d >> 2) & 524287) << (u32)5) | (u32)rd);
        } else {
            let rel = (dst - pos) / 4;
            if (kind == 1) { a64_patch_u32(a, pos, (u32)0x14000000 | (u32)(rel & 67108863)); }
            if (kind == 2) {
                let rc = (int)a.code[pos] & 31;
                a64_patch_u32(a, pos, (u32)0xB4000000 | ((u32)(rel & 524287) << (u32)5) | (u32)rc);
            }
            if (kind == 3 || kind == 4 || kind == 7 || kind == 8) {
                a64_patch_u32(a, pos, (u32)0x94000000 | (u32)(rel & 67108863));
            }
            if (kind == 6) {
                let cond = (int)a.code[pos] & 15;
                a64_patch_u32(a, pos, (u32)0x54000000 | ((u32)(rel & 524287) << (u32)5) | (u32)cond);
            }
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
            if (a.has_print != 0) { a64_emit_rt_print(a); }
            if (a.has_reserve != 0) { a64_emit_rt_reserve(a); }
            if (a.has_write != 0) { a64_emit_rt_write(a); }
            a.entry_off = a.code_len;
            if (a.main_fn >= 0) {
                a64_add_fix(a, a.code_len, 3, a.main_fn);
                a64_u32(a, (u32)0x94000000);
            }
            if (a.target == 4) { a64_mov_imm(a, 16, 1); a64_svc(a, 128); }
            else { a64_mov_imm(a, 8, 93); a64_svc(a, 0); }
            a64_patch_fixups(a, a.code_len);
            return;
        }
        if ((int)ast.fn_is_extern[i] == 0 && (int)a.fn_reach[i] != 0) { a64_emit_fn(a, i); }
        i += 1;
    }
    fail_steps("a64 emit all", limit_functions());
}
