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
    return -1;
}

void x_ir_load_val(struct X64* x, int id, int reg) {
    let ir = x.ir;
    let op = (int)ir.inst_op[id];
    if (op == IR_CONST && (int)x.val_skip[id] == 2) {
        x_mov_ri64(x, reg, (int)ir.inst_a[id]);
        return;
    }
    if (op == IR_LOAD_LOCAL && (int)x.val_skip[id] == 1) {
        x_mov_rr(x, reg, (int)x.local_reg[(int)ir.inst_a[id]]);
        return;
    }
    x_mov_rbp_load_r(x, reg, 8, false, 0 - (int)x.val_slot[id]);
}

int x_ir_store_rax(struct X64* x, int id) {
    if ((int)x.val_reg[id] > 0) {
        x_mov_rr(x, (int)x.val_reg[id], 0);
        return 2;
    }
    if ((int)x.val_use[id] > 0) {
        x_mov_rbp_store(x, 8, 0 - (int)x.val_slot[id]);
    }
    return 1;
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

void x_ir_apply_binop(struct X64* x, int op, bool is_signed, int src) {
    if (op == IR_ADD) { x_alu_rr(x, 1, 0, src); return; }
    if (op == IR_SUB) { x_alu_rr(x, 41, 0, src); return; }
    if (op == IR_MUL) { x_imul_rr(x, 0, src); return; }
    if (op == IR_DIV) { x_div_r(x, src, is_signed); return; }
    if (op == IR_MOD) { x_div_r(x, src, is_signed); x_mov_rr(x, 0, 2); return; }
    if (op == IR_AND) { x_alu_rr(x, 33, 0, src); return; }
    if (op == IR_OR) { x_alu_rr(x, 9, 0, src); return; }
    if (op == IR_XOR) { x_alu_rr(x, 49, 0, src); return; }
    if (op == IR_SHL) { x_mov_rr(x, 1, src); x_u8(x, 72); x_u8(x, 211); x_u8(x, 224); return; }
    x_mov_rr(x, 1, src);
    x_u8(x, 72);
    x_u8(x, 211);
    if (is_signed) { x_u8(x, 248); } else { x_u8(x, 232); }
}

void x_ir_apply_binop_imm(struct X64* x, int op, bool is_signed, int imm) {
    if (op == IR_ADD) { x_alu_ri(x, 0, 0, imm); return; }
    if (op == IR_SUB) { x_alu_ri(x, 5, 0, imm); return; }
    if (op == IR_MUL) { x_imul_ri32(x, 0, imm); return; }
    if (op == IR_AND) { x_alu_ri(x, 4, 0, imm); return; }
    if (op == IR_OR) { x_alu_ri(x, 1, 0, imm); return; }
    if (op == IR_XOR) { x_alu_ri(x, 6, 0, imm); return; }
    if (op == IR_SHL) { x_shift_ri8(x, 4, 0, imm); return; }
    if (is_signed) { x_shift_ri8(x, 7, 0, imm); } else { x_shift_ri8(x, 5, 0, imm); }
}

void x_ir_f64_op(struct X64* x, int op, bool is_cmp, int tok_op) {
    x_mov_rr(x, 1, 10);
    x_u8(x, 102); x_u8(x, 72); x_u8(x, 15); x_u8(x, 110); x_u8(x, 192);
    x_u8(x, 102); x_u8(x, 72); x_u8(x, 15); x_u8(x, 110); x_u8(x, 201);
    if (is_cmp) {
        x_u8(x, 102); x_u8(x, 15); x_u8(x, 46); x_u8(x, 193);
        x_ir_setcc_op(x, tok_op, false);
        return;
    }
    x_u8(x, 242); x_u8(x, 15);
    if (op == IR_ADD) { x_u8(x, 88); }
    if (op == IR_SUB) { x_u8(x, 92); }
    if (op == IR_MUL) { x_u8(x, 89); }
    if (op == IR_DIV) { x_u8(x, 94); }
    x_u8(x, 193);
    x_u8(x, 102); x_u8(x, 72); x_u8(x, 15); x_u8(x, 126); x_u8(x, 192);
}

void x_ir_cast_rax(struct X64* x, int from_ty, int to_ty) {
    let ff = ty_is_float(from_ty);
    let tf = ty_is_float(to_ty);
    if (tf && ff == false) {
        x_u8(x, 242); x_u8(x, 72); x_u8(x, 15); x_u8(x, 42); x_u8(x, 192);
        x_u8(x, 102); x_u8(x, 72); x_u8(x, 15); x_u8(x, 126); x_u8(x, 192);
        return;
    }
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

int x_ir_emit_cmp(struct X64* x, int start, int count, int id) {
    let ir = x.ir;
    let flags = (int)ir.inst_c[id];
    let op = flags & 255;
    let is_s = (flags & 256) != 0;
    let ia = (int)ir.inst_a[id];
    let ib = (int)ir.inst_b[id];
    x_ir_load_val(x, ia, 0);
    if ((flags & 512) != 0) {
        x_ir_load_val(x, ib, 10);
        x_ir_f64_op(x, 0, true, op);
        return x_ir_store_rax(x, id);
    }
    if ((int)ir.inst_op[ib] == IR_CONST && (int)x.val_skip[ib] == 2) {
        x_alu_ri(x, 7, 0, (int)ir.inst_a[ib]);
    } else {
        x_ir_load_val(x, ib, 10);
        x_alu_rr(x, 57, 0, 10);
    }
    let fuse_br = id + 1 < start + count && (int)x.val_use[id] == 1;
    if (fuse_br && (int)ir.inst_blk[id + 1] == (int)ir.inst_blk[id] && (int)ir.inst_op[id + 1] == IR_BR && (int)ir.inst_a[id + 1] == id) {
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

void x_ir_emit_print(struct X64* x, int str_expr) {
    let stok = (int)x.ast.expr_tok[str_expr];
    let ro_off = x_add_str_tok(x, stok);
    let slen = x_str_len_tok(x, stok);
    if (x.target != 0) {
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

void x_ir_emit_ctrl(struct X64* x, int op, int id) {
    let ir = x.ir;
    if (op == IR_JMP) {
        let tgt = (int)ir.inst_a[id];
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

int x_ir_emit_call_or_mem(struct X64* x, int op, int id) {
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
    if (op == IR_LOAD_MEM || op == IR_LOAD_VOL) {
        x_ir_load_val(x, (int)ir.inst_a[id], 10);
        x_mov_mem_load(x, sz, ty_is_signed(ty), 10);
        return x_ir_store_rax(x, id);
    }
    if (op == IR_STORE_MEM || op == IR_STORE_VOL) {
        x_ir_load_val(x, (int)ir.inst_a[id], 10);
        x_ir_load_val(x, (int)ir.inst_b[id], 0);
        x_mov_mem_store(x, sz, 10);
        return 1;
    }
    x_ir_emit_ctrl(x, op, id);
    return 1;
}

int x_ir_emit_unary_addr(struct X64* x, int op, int id) {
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
    if (op == IR_CAST) { x_ir_load_val(x, (int)ir.inst_a[id], 0); x_ir_cast_rax(x, (int)ir.inst_b[id], ty); return x_ir_store_rax(x, id); }
    if (op == IR_ADDR_LOCAL) { x_lea_rbp(x, 0, 0 - (int)x.local_slot[(int)ir.inst_a[id]]); return x_ir_store_rax(x, id); }
    if (op == IR_ADDR_GLOBAL) { x_lea_rip(x, 0, 6, 4096 + (int)x.ast.global_offset[(int)ir.inst_a[id]]); return x_ir_store_rax(x, id); }
    if (op == IR_ADDR_FN) { x_lea_rip(x, 0, 2, (int)ir.inst_a[id]); return x_ir_store_rax(x, id); }
    if (op == IR_STR) { x_lea_rip(x, 0, 3, x_add_str_tok(x, (int)ir.inst_a[id])); return x_ir_store_rax(x, id); }
    if (op == IR_BLK_ARG) { x_ir_load_val(x, (int)ir.inst_b[id], 0); x_mov_rbp_store(x, 8, 0 - (int)x.blk_slot[(int)ir.inst_a[id]]); return 1; }
    if (op == IR_BLK_PARAM) { x_mov_rbp_load(x, 8, false, 0 - (int)x.blk_slot[(int)ir.inst_a[id]]); return x_ir_store_rax(x, id); }
    return x_ir_emit_call_or_mem(x, op, id);
}

int x_ir_emit_inst(struct X64* x, int start, int count, int id) {
    let ir = x.ir;
    let op = (int)ir.inst_op[id];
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
        if (lreg != 0) { x_mov_rr(x, 0, lreg); }
        else {
            let lty = (int)x.ast.local_type[lid];
            x_mov_rbp_load(x, ast_type_size(x.ast, lty), ty_is_signed(lty), 0 - (int)x.local_slot[lid]);
        }
        return x_ir_store_rax(x, id);
    }
    if (op == IR_STORE_LOCAL) {
        let lid = (int)ir.inst_a[id];
        let lreg = (int)x.local_reg[lid];
        x_ir_load_val(x, (int)ir.inst_b[id], 0);
        if (lreg != 0) { x_mov_rr(x, lreg, 0); return 1; }
        x_mov_rbp_store(x, ast_type_size(x.ast, (int)x.ast.local_type[lid]), 0 - (int)x.local_slot[lid]);
        return 1;
    }
    if (ir_op_is_bin(op)) {
        let ia = (int)ir.inst_a[id];
        let ib = (int)ir.inst_b[id];
        let ty = (int)ir.inst_ty[id];
        x_ir_load_val(x, ia, 0);
        if (ty_is_float(ty)) {
            x_ir_load_val(x, ib, 10);
            x_ir_f64_op(x, op, false, 0);
        } else if ((int)ir.inst_op[ib] == IR_CONST && (int)x.val_skip[ib] == 2) {
            x_ir_apply_binop_imm(x, op, ty_is_signed(ty), (int)ir.inst_a[ib]);
        } else {
            x_ir_load_val(x, ib, 10);
            x_ir_apply_binop(x, op, ty_is_signed(ty), 10);
        }
        return x_ir_store_rax(x, id);
    }
    if (op == IR_CMP) { return x_ir_emit_cmp(x, start, count, id); }
    return x_ir_emit_unary_addr(x, op, id);
}

void x_ir_spill_params(struct X64* x, int fid) {
    let ast = x.ast;
    let pstart = (int)ast.fn_param_start[fid];
    let plen = (int)ast.fn_param_len[fid];
    let regc = abi_reg_count(x.target);
    let shadow = abi_shadow(x.target);
    let i = 0;
    let steps = 0;
    while (steps < limit_params()) {
        steps += 1;
        if (i >= plen) { return; }
        let lid = (int)ast.param_local[pstart + i];
        let lreg = (int)x.local_reg[lid];
        if (i < regc) { x_mov_rr(x, 0, x_reg_arg(x.target, i)); }
        else { x_mov_rbp_load(x, 8, false, 16 + shadow + (i - regc) * 8); }
        if (lreg != 0) { x_mov_rr(x, lreg, 0); }
        else { x_mov_rbp_store(x, ast_type_size(ast, (int)ast.local_type[lid]), 0 - (int)x.local_slot[lid]); }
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
    if (x.target != 0) {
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
    if (is_isr != 0) { x_isr_prologue(x, x.cur_frame); }
    else {
        x_prologue_saved(x, x.cur_frame, x.used_callee_mask);
        if (x.cur_out_bytes > 0) { x_sub_ri32(x, 4, x.cur_out_bytes); }
        x_ir_spill_params(x, fid);
        x_ir_emit_trace(x, fid, "-> ", 0);
    }
    let start = (int)ir.fn_inst_start[fid];
    let count = (int)ir.fn_inst_len[fid];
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
            else { x_epilogue_saved(x, x.cur_frame, x.used_callee_mask); }
            return;
        }
        let id = start + i;
        let b = (int)ir.inst_blk[id];
        if (b != cur_b) { cur_b = b; x_mark_label(x, b); }
        i += x_ir_emit_inst(x, start, count, id);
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