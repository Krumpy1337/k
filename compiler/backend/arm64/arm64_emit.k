int a64_val_slot(int start, int id, int nlocals) {
    return (nlocals + (id - start)) * 8;
}

int a64_cond_from_tok(int tok_op) {
    if (tok_op == 27) { return 0; }
    if (tok_op == 28) { return 1; }
    if (tok_op == 29) { return 11; }
    if (tok_op == 30) { return 13; }
    if (tok_op == 31) { return 12; }
    return 10;
}

void a64_emit_bin_op(struct Arm64* a, int op) {
    if (op == IR_ADD) { a64_alu_rr(a, (u32)0x8B000000, 0, 0, 1); return; }
    if (op == IR_SUB) { a64_alu_rr(a, (u32)0xCB000000, 0, 0, 1); return; }
    if (op == IR_MUL) { a64_alu_rr(a, (u32)0x9B007C00, 0, 0, 1); return; }
    if (op == IR_DIV) { a64_alu_rr(a, (u32)0x9AC00C00, 0, 0, 1); return; }
    if (op == IR_MOD) {
        a64_alu_rr(a, (u32)0x9AC00C00, 2, 0, 1);
        a64_alu_rr(a, (u32)0x9B007C00, 2, 2, 1);
        a64_alu_rr(a, (u32)0xCB000000, 0, 0, 2);
        return;
    }
    if (op == IR_AND) { a64_alu_rr(a, (u32)0x8A000000, 0, 0, 1); return; }
    if (op == IR_OR) { a64_alu_rr(a, (u32)0xAA000000, 0, 0, 1); return; }
    if (op == IR_XOR) { a64_alu_rr(a, (u32)0xCA000000, 0, 0, 1); return; }
    if (op == IR_SHL) { a64_alu_rr(a, (u32)0x9AC02000, 0, 0, 1); return; }
    if (op == IR_SHR) { a64_alu_rr(a, (u32)0x9AC02800, 0, 0, 1); }
}

void a64_emit_ctrl_inst(struct Arm64* a, int op, int start, int nloc, int id) {
    let ir = a.ir;
    if (op == IR_JMP) {
        a64_add_fix(a, a.code_len, 1, (int)ir.inst_a[id]);
        a64_u32(a, (u32)0x14000000);
        return;
    }
    if (op == IR_BR) {
        a64_ldr_sp(a, 0, a64_val_slot(start, (int)ir.inst_a[id], nloc));
        a64_add_fix(a, a.code_len, 2, (int)ir.inst_c[id]);
        a64_u32(a, (u32)0xB4000000);
        a64_add_fix(a, a.code_len, 1, (int)ir.inst_b[id]);
        a64_u32(a, (u32)0x14000000);
        return;
    }
    if (op == IR_RET) {
        let rv = (int)ir.inst_a[id];
        if (rv >= start) { a64_ldr_sp(a, 0, a64_val_slot(start, rv, nloc)); }
        a64_epilogue(a);
        return;
    }
    if (op == IR_ARG) {
        let idx = (int)ir.inst_a[id];
        if (idx >= 0 && idx < 8) {
            a64_ldr_sp(a, idx, a64_val_slot(start, (int)ir.inst_b[id], nloc));
        }
        return;
    }
    if (op == IR_CALL) {
        let callee = (int)ir.inst_a[id];
        if (callee == -10) {
            a64_add_fix(a, a.code_len, 4, 0);
            a64_u32(a, (u32)0x94000000);
            return;
        }
        if (callee >= 0) {
            a64_add_fix(a, a.code_len, 3, callee);
            a64_u32(a, (u32)0x94000000);
            a64_str_sp(a, 0, a64_val_slot(start, id, nloc));
        }
    }
}

void a64_emit_mem_or_unary(struct Arm64* a, int op, int start, int nloc, int id) {
    let ir = a.ir;
    let dst = a64_val_slot(start, id, nloc);
    let sz = ast_type_size(a.ast, (int)ir.inst_ty[id]);
    if (op == IR_NEG) {
        a64_ldr_sp(a, 0, a64_val_slot(start, (int)ir.inst_a[id], nloc));
        a64_alu_rr(a, (u32)0xCB000000, 0, 31, 0);
        a64_str_sp(a, 0, dst);
        return;
    }
    if (op == IR_NOT) {
        a64_ldr_sp(a, 0, a64_val_slot(start, (int)ir.inst_a[id], nloc));
        a64_alu_rr(a, (u32)0xAA200000, 0, 31, 0);
        a64_str_sp(a, 0, dst);
        return;
    }
    if (op == IR_STR) {
        let ro = a64_intern_str(a, (int)ir.inst_a[id]);
        a64_add_fix(a, a.code_len, 5, ro);
        a64_u32(a, (u32)0x10000000);
        a64_str_sp(a, 0, dst);
        return;
    }
    if (op == IR_LOAD_MEM) {
        a64_ldr_sp(a, 0, a64_val_slot(start, (int)ir.inst_a[id], nloc));
        a64_ldr_reg(a, 0, 0, sz);
        a64_str_sp(a, 0, dst);
        return;
    }
    if (op == IR_STORE_MEM) {
        a64_ldr_sp(a, 0, a64_val_slot(start, (int)ir.inst_a[id], nloc));
        a64_ldr_sp(a, 1, a64_val_slot(start, (int)ir.inst_b[id], nloc));
        a64_str_reg(a, 1, 0, sz);
        return;
    }
    a64_emit_ctrl_inst(a, op, start, nloc, id);
}

void a64_emit_inst(struct Arm64* a, int fid, int start, int nloc, int id) {
    let ir = a.ir;
    let op = (int)ir.inst_op[id];
    if (op == IR_NOP) { return; }
    let dst = a64_val_slot(start, id, nloc);
    let lstart = (int)a.ast.fn_local_start[fid];
    if (op == IR_CONST) {
        a64_mov_imm(a, 0, (int)ir.inst_a[id]);
        a64_str_sp(a, 0, dst);
        return;
    }
    if (op == IR_COPY) {
        a64_ldr_sp(a, 0, a64_val_slot(start, (int)ir.inst_a[id], nloc));
        a64_str_sp(a, 0, dst);
        return;
    }
    if (op == IR_LOAD_LOCAL) {
        let lid = (int)ir.inst_a[id] - lstart;
        a64_ldr_sp(a, 0, lid * 8);
        a64_str_sp(a, 0, dst);
        return;
    }
    if (op == IR_STORE_LOCAL) {
        let lid = (int)ir.inst_a[id] - lstart;
        a64_ldr_sp(a, 0, a64_val_slot(start, (int)ir.inst_b[id], nloc));
        a64_str_sp(a, 0, lid * 8);
        return;
    }
    if (ir_op_is_bin(op)) {
        a64_ldr_sp(a, 0, a64_val_slot(start, (int)ir.inst_a[id], nloc));
        a64_ldr_sp(a, 1, a64_val_slot(start, (int)ir.inst_b[id], nloc));
        a64_emit_bin_op(a, op);
        a64_str_sp(a, 0, dst);
        return;
    }
    if (op == IR_CMP) {
        a64_ldr_sp(a, 0, a64_val_slot(start, (int)ir.inst_a[id], nloc));
        a64_ldr_sp(a, 1, a64_val_slot(start, (int)ir.inst_b[id], nloc));
        a64_alu_rr(a, (u32)0xEB000000, 31, 0, 1);
        let cond = a64_cond_from_tok((int)ir.inst_c[id]) ^ 1;
        a64_u32(a, (u32)0x9A9F07E0 | ((u32)(cond & 15) << (u32)12));
        a64_str_sp(a, 0, dst);
        return;
    }
    a64_emit_mem_or_unary(a, op, start, nloc, id);
}

void a64_spill_params(struct Arm64* a, int fid) {
    let plen = (int)a.ast.fn_param_len[fid];
    let i = 0;
    let steps = 0;
    while (steps < limit_params()) {
        steps += 1;
        if (i >= plen || i >= 8) { return; }
        a64_str_sp(a, i, i * 8);
        i += 1;
    }
    fail_steps("a64 params", limit_params());
}

void a64_emit_fn(struct Arm64* a, int fid) {
    let ir = a.ir;
    a.fn_pos[fid] = (u64)a.code_len;
    let start = (int)ir.fn_inst_start[fid];
    let count = (int)ir.fn_inst_len[fid];
    let nloc = (int)a.ast.fn_local_len[fid];
    let frame = align_up((nloc + count + 2) * 8, 16);
    if (frame > 4080) { frame = 4080; }
    a64_prologue(a, frame);
    a64_spill_params(a, fid);
    let cur_b = -1;
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) { a64_epilogue(a); return; }
        let id = start + i;
        let b = (int)ir.inst_blk[id];
        if (b != cur_b) {
            cur_b = b;
            a.blk_pos[b] = (u64)a.code_len;
        }
        a64_emit_inst(a, fid, start, nloc, id);
        i += 1;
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
        if (kind == 5) {
            let d = (ro_base + tgt) - pos;
            let immlo = d & 3;
            let immhi = (d >> 2) & 524287;
            a64_patch_u32(a, pos, (u32)0x10000000 | ((u32)immlo << (u32)29) | ((u32)immhi << (u32)5));
        } else {
            let rel = (dst - pos) / 4;
            if (kind == 1) { a64_patch_u32(a, pos, (u32)0x14000000 | (u32)(rel & 67108863)); }
            if (kind == 2) { a64_patch_u32(a, pos, (u32)0xB4000000 | ((u32)(rel & 524287) << (u32)5)); }
            if (kind == 3 || kind == 4) { a64_patch_u32(a, pos, (u32)0x94000000 | (u32)(rel & 67108863)); }
        }
        i += 1;
    }
    fail_steps("a64 fixups", limit_fixups());
}

void a64_emit_all(struct Arm64* a) {
    let ast = a.ast;
    let i = 0;
    let steps = 0;
    while (steps < limit_functions()) {
        steps += 1;
        if (i >= ast.fn_len) {
            a64_emit_rt_print(a);
            a.entry_off = a.code_len;
            if (a.main_fn >= 0) {
                a64_add_fix(a, a.code_len, 3, a.main_fn);
                a64_u32(a, (u32)0x94000000);
            }
            if (a.target == 4) {
                a64_mov_imm(a, 16, 1);
                a64_svc(a, 128);
            } else {
                a64_mov_imm(a, 8, 93);
                a64_svc(a, 0);
            }
            a64_patch_fixups(a, a.code_len);
            return;
        }
        let ff = (int)ast.fn_file[i];
        let fs = (int)ast.fn_start[i];
        let fe = (int)ast.fn_end[i];
        if (span_is_text(a.files, ff, fs, fe, "main")) { a.main_fn = i; }
        if ((int)ast.fn_is_extern[i] == 0) { a64_emit_fn(a, i); }
        i += 1;
    }
    fail_steps("a64 emit all", limit_functions());
}
