int x_rt_id_for_tok(struct X64* x, int tok) {
    let f = (int)x.tokens.file[tok];
    let s = (int)x.tokens.start[tok];
    let e = (int)x.tokens.end[tok];
    if (span_is_text(x.files, f, s, e, "k_rt_reserve")) { return 0; }
    if (span_is_text(x.files, f, s, e, "k_rt_argc")) { return 1; }
    if (span_is_text(x.files, f, s, e, "k_rt_argv")) { return 2; }
    if (span_is_text(x.files, f, s, e, "k_rt_read_file")) { return 3; }
    if (span_is_text(x.files, f, s, e, "k_rt_write_file")) { return 4; }
    if (span_is_text(x.files, f, s, e, "k_rt_write")) { return 5; }
    if (span_is_text(x.files, f, s, e, "k_rt_exit")) { return 6; }
    if (span_is_text(x.files, f, s, e, "k_rt_panic")) { return 7; }
    if (span_is_text(x.files, f, s, e, "k_rt_dlopen")) { return 8; }
    if (span_is_text(x.files, f, s, e, "k_rt_dlsym")) { return 9; }
    return -1;
}

void x_ek_push(struct X64* x, int kind, int id, int flag) {
    if (x.ek_len >= limit_eval_stack()) {
        fail_capacity("x64 expr stack", limit_eval_stack());
    }
    x.ek_kind[x.ek_len] = (u64)kind;
    x.ek_id[x.ek_len] = (u64)id;
    x.ek_flag[x.ek_len] = (u64)flag;
    x.ek_len = x.ek_len + 1;
}

void x_reverse_args(struct X64* x, int count) {
    let sc = x_reg_scratch(x.target);
    let low = 0;
    let half = count / 2;
    let steps = 0;
    while (steps < limit_params()) {
        steps = steps + 1;
        if (low >= half) {
            return;
        }
        let high = count - 1 - low;
        x_load_rsp(x, 0, low * 8);
        x_load_rsp(x, sc, high * 8);
        x_store_rsp(x, low * 8, sc);
        x_store_rsp(x, high * 8, 0);
        low = low + 1;
    }
    fail_steps("x64 reverse args", limit_params());
}

void x_pop_reg_rev(struct X64* x, int count) {
    let i = count - 1;
    let steps = 0;
    while (steps < limit_params()) {
        steps = steps + 1;
        if (i < 0) {
            return;
        }
        x_pop_r(x, x_reg_arg(x.target, i));
        i = i - 1;
    }
    fail_steps("x64 pop rev", limit_params());
}

void x_pop_reg_fwd(struct X64* x, int count) {
    let i = 0;
    let steps = 0;
    while (steps < limit_params()) {
        steps = steps + 1;
        if (i >= count) {
            return;
        }
        x_pop_r(x, x_reg_arg(x.target, i));
        i = i + 1;
    }
    fail_steps("x64 pop fwd", limit_params());
}

void x_emit_call_indirect(struct X64* x, int argc, int padded) {
    let cargs = argc - 1;
    let regc = abi_reg_count(x.target);
    let on_stack = 0;
    if (cargs > regc) {
        on_stack = cargs - regc;
    }
    if (on_stack == 0) {
        x_pop_reg_rev(x, cargs);
        x_pop_r(x, 0);
    } else {
        x_reverse_args(x, argc);
        x_pop_r(x, 0);
        x_pop_reg_fwd(x, regc);
    }
    let shadow = abi_shadow(x.target);
    if (shadow != 0) {
        x_sub_ri32(x, 4, shadow);
    }
    x_u8(x, 255);
    x_u8(x, 208);
    let release = (on_stack + padded) * 8 + shadow;
    if (release != 0) {
        x_add_ri32(x, 4, release);
    }
    x.stack_depth = x.stack_depth - argc - padded;
}

void x_emit_call_target(struct X64* x, int fid, int tok, int argc, int padded) {
    let regc = abi_reg_count(x.target);
    let on_stack = 0;
    if (argc > regc) {
        on_stack = argc - regc;
    }
    if (on_stack == 0) {
        x_pop_reg_rev(x, argc);
    } else {
        x_reverse_args(x, argc);
        x_pop_reg_fwd(x, regc);
    }
    let shadow = abi_shadow(x.target);
    if (shadow != 0) {
        x_sub_ri32(x, 4, shadow);
    }
    if (fid < 0) {
        x_call_rel(x, 4, 5);
    } else {
        if ((int)x.ast.fn_is_extern[fid] != 0) {
            let rtid = x_rt_id_for_tok(x, tok);
            x_call_rel(x, 4, rtid);
        } else {
            x_call_rel(x, 2, fid);
        }
    }
    let release = (on_stack + padded) * 8 + shadow;
    if (release != 0) {
        x_add_ri32(x, 4, release);
    }
    x.stack_depth = x.stack_depth - argc - padded;
}

void x_emit_cast(struct X64* x, int ty) {
    if (ty_is_ptr(ty)) {
        return;
    }
    let b = ty_base(ty);
    if (b == 9) {
        x_u8(x, 72);
        x_u8(x, 131);
        x_u8(x, 248);
        x_u8(x, 0);
        x_setcc_al(x, 149);
        return;
    }
    if (b == 2) {
        x_u8(x, 15);
        x_u8(x, 182);
        x_u8(x, 192);
        return;
    }
    if (b == 3) {
        x_u8(x, 15);
        x_u8(x, 182);
        x_u8(x, 192);
        return;
    }
    if (b == 4) {
        x_u8(x, 15);
        x_u8(x, 183);
        x_u8(x, 192);
        return;
    }
    if (b == 5) {
        x_mov32_rr(x, 0, 0);
        return;
    }
    if (b == 7) {
        x_u8(x, 72);
        x_u8(x, 99);
        x_u8(x, 192);
    }
}

void x_setcc_op(struct X64* x, int op, bool is_signed) {
    if (op == 27) { x_setcc_al(x, 148); return; }
    if (op == 28) { x_setcc_al(x, 149); return; }
    if (op == 29) {
        if (is_signed) { x_setcc_al(x, 156); } else { x_setcc_al(x, 146); }
        return;
    }
    if (op == 30) {
        if (is_signed) { x_setcc_al(x, 158); } else { x_setcc_al(x, 150); }
        return;
    }
    if (op == 31) {
        if (is_signed) { x_setcc_al(x, 159); } else { x_setcc_al(x, 151); }
        return;
    }
    if (is_signed) { x_setcc_al(x, 157); } else { x_setcc_al(x, 147); }
}

void x_emit_shift(struct X64* x, int op, bool is_signed, int src) {
    x_mov_rr(x, 1, src);
    x_u8(x, 72);
    x_u8(x, 211);
    if (op == 37) {
        x_u8(x, 224);
        return;
    }
    if (is_signed) {
        x_u8(x, 248);
        return;
    }
    x_u8(x, 232);
}

int x_pow2_shift(int v) {
    if (v <= 0 || (v & (v - 1)) != 0) {
        return -1;
    }
    let k = 0;
    let r = v;
    if ((r >> 32) != 0) { k = k + 32; r = r >> 32; }
    if ((r >> 16) != 0) { k = k + 16; r = r >> 16; }
    if ((r >> 8) != 0) { k = k + 8; r = r >> 8; }
    if ((r >> 4) != 0) { k = k + 4; r = r >> 4; }
    if ((r >> 2) != 0) { k = k + 2; r = r >> 2; }
    if ((r >> 1) != 0) { k = k + 1; }
    return k;
}

bool x_rhs_imm(struct X64* x, int id) {
    let ast = x.ast;
    if (ty_is_float((int)ast.expr_type[(int)ast.expr_b[id]])) {
        return false;
    }
    let rhs = (int)ast.expr_c[id];
    if ((int)ast.expr_kind[rhs] != 1) {
        return false;
    }
    let op = (int)ast.expr_a[id];
    let v = (int)ast.expr_a[rhs];
    let uns = !ty_is_signed((int)ast.expr_type[(int)ast.expr_b[id]]);
    let k = x_pow2_shift(v);
    if (k >= 0) {
        if (op == 24) { return true; }
        if (op == 25) { return k == 0 || uns; }
        if (op == 50) { return k == 0 || (uns && k <= 32); }
    }
    if (op == 37 || op == 38) {
        return v >= 0 && v <= 63;
    }
    if (!x_fits_i32(v)) {
        return false;
    }
    return (op >= 22 && op <= 24) || (op >= 27 && op <= 35);
}

bool x_emit_strength_reduce(struct X64* x, int op, int v) {
    let k = x_pow2_shift(v);
    if (k < 0) {
        return false;
    }
    if (op == 24) {
        x_shift_ri8(x, 4, 0, k);
        return true;
    }
    if (op == 25) {
        x_shift_ri8(x, 5, 0, k);
        return true;
    }
    if (op != 50) {
        return false;
    }
    if (k == 0) {
        x_mov_ri32(x, 0, 0);
    } else if (k == 32) {
        x_mov32_rr(x, 0, 0);
    } else {
        x_alu_ri(x, 4, 0, v - 1);
    }
    return true;
}

void x_emit_binop_imm(struct X64* x, int id) {
    let ast = x.ast;
    let op = (int)ast.expr_a[id];
    let v = (int)ast.expr_a[(int)ast.expr_c[id]];
    let is_signed = ty_is_signed((int)ast.expr_type[(int)ast.expr_b[id]]);
    if ((op == 24 || op == 25) && v == 1) { return; }
    if ((op == 37 || op == 38) && v == 0) { return; }
    x_pop_r(x, 0);
    if (!x_emit_strength_reduce(x, op, v)) {
        if (op == 22) { x_alu_ri(x, 0, 0, v); }
        if (op == 23) { x_alu_ri(x, 5, 0, v); }
        if (op == 24) { x_imul_ri32(x, 0, v); }
        if (op == 33) { x_alu_ri(x, 4, 0, v); }
        if (op == 34) { x_alu_ri(x, 1, 0, v); }
        if (op == 35) { x_alu_ri(x, 6, 0, v); }
        if (op == 37) { x_shift_ri8(x, 4, 0, v); }
        if (op == 38) {
            if (is_signed) { x_shift_ri8(x, 7, 0, v); } else { x_shift_ri8(x, 5, 0, v); }
        }
        if (op >= 27 && op <= 32) {
            x_alu_ri(x, 7, 0, v);
            x_setcc_op(x, op, is_signed);
        }
    }
    x_push_r(x, 0);
}

void x_apply_binop(struct X64* x, int op, bool is_signed, int src) {
    if (op == 22) { x_alu_rr(x, 1, 0, src); }
    if (op == 23) { x_alu_rr(x, 41, 0, src); }
    if (op == 24) { x_imul_rr(x, 0, src); }
    if (op == 25) { x_div_r(x, src, is_signed); }
    if (op == 50) { x_div_r(x, src, is_signed); x_mov_rr(x, 0, 2); }
    if (op == 33) { x_alu_rr(x, 33, 0, src); }
    if (op == 34) { x_alu_rr(x, 9, 0, src); }
    if (op == 35) { x_alu_rr(x, 49, 0, src); }
    if (op == 37 || op == 38) { x_emit_shift(x, op, is_signed, src); }
    if (op >= 27 && op <= 32) {
        x_alu_rr(x, 57, 0, src);
        x_setcc_op(x, op, is_signed);
    }
}

void x_emit_f64_binop(struct X64* x, int op, int src) {
    x_mov_rr(x, 1, src);
    x_u8(x, 102); x_u8(x, 72); x_u8(x, 15); x_u8(x, 110); x_u8(x, 192);
    x_u8(x, 102); x_u8(x, 72); x_u8(x, 15); x_u8(x, 110); x_u8(x, 201);
    if (op >= 27 && op <= 32) {
        x_u8(x, 102); x_u8(x, 15); x_u8(x, 46); x_u8(x, 193);
        x_setcc_op(x, op, false);
        return;
    }
    x_u8(x, 242); x_u8(x, 15);
    if (op == 22) { x_u8(x, 88); }
    if (op == 23) { x_u8(x, 92); }
    if (op == 24) { x_u8(x, 89); }
    if (op == 25) { x_u8(x, 94); }
    x_u8(x, 193);
    x_u8(x, 102); x_u8(x, 72); x_u8(x, 15); x_u8(x, 126); x_u8(x, 192);
}

void x_emit_cast_ty(struct X64* x, int from_ty, int to_ty) {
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
    x_emit_cast(x, to_ty);
}

void x_emit_binop(struct X64* x, int id) {
    let ast = x.ast;
    let lty = (int)ast.expr_type[(int)ast.expr_b[id]];
    if (ty_is_float(lty) == false && x_rhs_imm(x, id)) {
        x_emit_binop_imm(x, id);
        return;
    }
    let sc = x_reg_scratch(x.target);
    x_pop_r(x, sc);
    x_pop_r(x, 0);
    x.stack_depth = x.stack_depth - 2;
    if (ty_is_float(lty)) {
        x_emit_f64_binop(x, (int)ast.expr_a[id], sc);
    } else {
        x_apply_binop(x, (int)ast.expr_a[id], ty_is_signed(lty), sc);
    }
    x_push_r(x, 0);
    x.stack_depth = x.stack_depth + 1;
}

bool x_rhs_local(struct X64* x, int rhs) {
    if ((int)x.ast.expr_kind[rhs] != 5) {
        return false;
    }
    if (ty_is_float((int)x.ast.expr_type[rhs])) {
        return false;
    }
    if (x.inl_fid >= 0) {
        return true;
    }
    return x_local_plain_scalar(x, (int)x.ast.expr_a[rhs]);
}

int x_rm_opcode(int op) {
    if (op == 22) { return 3; }
    if (op == 23) { return 43; }
    if (op == 33) { return 35; }
    if (op == 34) { return 11; }
    if (op == 35) { return 51; }
    if (op >= 27 && op <= 32) { return 59; }
    return -1;
}

void x_inl_load_param(struct X64* x, int reg, int lid) {
    let ast = x.ast;
    let f = x.inl_fid;
    let p = x_inl_param_index(x, f, lid);
    assert(p >= 0);
    let argc = (int)ast.fn_param_len[f];
    let disp = 8 * ((x.stack_depth - x.inl_base_depth) + (argc - 1 - p));
    assert(disp >= 0);
    let ty = (int)ast.param_type[(int)ast.fn_param_start[f] + p];
    x_load_rsp_slot(x, reg, disp, ast_type_size(ast, ty), ty_is_signed(ty));
}

int x_local_src(struct X64* x, int lid, int op) {
    if (x.inl_fid >= 0) {
        x_inl_load_param(x, x_reg_scratch(x.target), lid);
        return x_reg_scratch(x.target);
    }
    let lreg = (int)x.local_reg[lid];
    if (lreg != 0) {
        return lreg;
    }
    let ty = (int)x.ast.local_type[lid];
    let sz = ast_type_size(x.ast, ty);
    let disp = 0 - (int)x.ast.local_offset[lid];
    let rm = x_rm_opcode(op);
    if (sz == 8 && rm >= 0) {
        x_alu_r_rbp(x, rm, 0, disp);
        return -1;
    }
    let sc = x_reg_scratch(x.target);
    x_mov_rbp_load_r(x, sc, sz, ty_is_signed(ty), disp);
    return sc;
}

void x_emit_binop_local(struct X64* x, int id) {
    let ast = x.ast;
    let op = (int)ast.expr_a[id];
    let is_signed = ty_is_signed((int)ast.expr_type[(int)ast.expr_b[id]]);
    x_pop_r(x, 0);
    x.stack_depth = x.stack_depth - 1;
    let src = x_local_src(x, (int)ast.expr_a[(int)ast.expr_c[id]], op);
    if (src >= 0) {
        x_apply_binop(x, op, is_signed, src);
    } else if (op >= 27 && op <= 32) {
        x_setcc_op(x, op, is_signed);
    }
    x_push_r(x, 0);
    x.stack_depth = x.stack_depth + 1;
}

void x_ek_reverse_range(struct X64* x, int lo_start, int hi_start) {
    let lo = lo_start;
    let hi = hi_start;
    let steps = 0;
    while (steps < limit_args()) {
        steps = steps + 1;
        if (lo >= hi) {
            return;
        }
        let tk = x.ek_kind[lo];
        let ti = x.ek_id[lo];
        let tf = x.ek_flag[lo];
        x.ek_kind[lo] = x.ek_kind[hi];
        x.ek_id[lo] = x.ek_id[hi];
        x.ek_flag[lo] = x.ek_flag[hi];
        x.ek_kind[hi] = tk;
        x.ek_id[hi] = ti;
        x.ek_flag[hi] = tf;
        lo = lo + 1;
        hi = hi - 1;
    }
    fail_steps("x64 rev args", limit_args());
}

void x_push_args_rev(struct X64* x, int first_arg) {
    let cur = first_arg;
    let base_len = x.ek_len;
    let steps = 0;
    while (steps < limit_args()) {
        steps = steps + 1;
        if (cur < 0) {
            x_ek_reverse_range(x, base_len, x.ek_len - 1);
            return;
        }
        x_ek_push(x, 1, (int)x.ast.arg_expr[cur], 0);
        cur = (int)x.ast.arg_next[cur];
    }
    fail_steps("x64 collect args", limit_args());
}

void x_emit_print_str(struct X64* x, int id) {
    let arg_node = (int)x.ast.expr_a[id];
    let str_expr = (int)x.ast.arg_expr[arg_node];
    let stok = (int)x.ast.expr_tok[str_expr];
    let ro_off = x_add_str_tok(x, stok);
    let slen = x_str_len_tok(x, stok);
    if (x.target != 0) {
        let padded = 0;
        if ((x.stack_depth & 1) == 1) {
            x_sub_ri32(x, 4, 8);
            x.stack_depth = x.stack_depth + 1;
            padded = 1;
        }
        x_push_imm(x, 1);
        x_lea_rip(x, 0, 3, ro_off);
        x_push_r(x, 0);
        x_push_imm(x, slen);
        x.stack_depth = x.stack_depth + 3;
        x_emit_call_target(x, -1, -1, 3, padded);
        x_push_imm(x, 0);
        x.stack_depth = x.stack_depth + 1;
        return;
    }
    x_mov_ri32(x, 0, 1);
    x_mov_ri32(x, 7, 1);
    x_lea_rip(x, 6, 3, ro_off);
    x_mov_ri32(x, 2, slen);
    x_syscall(x);
    x_push_imm(x, 0);
    x.stack_depth = x.stack_depth + 1;
}

void x_visit_inline(struct X64* x, int id) {
    let ast = x.ast;
    let fid = (int)ast.expr_c[id];
    x_ek_push(x, 8, id, 0);
    x_ek_push(x, 1, (int)ast.stmt_a[(int)ast.fn_body_first[fid]], 0);
    x_ek_push(x, 7, id, 0);
    x_push_args_rev(x, (int)ast.expr_a[id]);
}

void x_inl_begin(struct X64* x, int id) {
    assert(x.inl_fid == -1);
    x.inl_fid = (int)x.ast.expr_c[id];
    assert((int)x.ast.expr_b[id] == (int)x.ast.fn_param_len[x.inl_fid]);
    x.inl_base_depth = x.stack_depth;
}

void x_inl_end(struct X64* x, int id) {
    let argc = (int)x.ast.expr_b[id];
    assert(x.inl_fid == (int)x.ast.expr_c[id]);
    assert(x.stack_depth == x.inl_base_depth + 1);
    x_pop_r(x, 0);
    if (argc != 0) {
        x_add_ri32(x, 4, 8 * argc);
    }
    x_push_r(x, 0);
    x.stack_depth = x.stack_depth - argc;
    x.inl_fid = -1;
}

void x_visit_call(struct X64* x, int id) {
    let ast = x.ast;
    let bid = (int)ast.expr_c[id];
    let argc = (int)ast.expr_b[id];
    if (x_call_is_inlined(x, id)) {
        x_visit_inline(x, id);
        return;
    }
    if (bid == -10) {
        x_emit_print_str(x, id);
        return;
    }
    if (bid <= -11) {
        if (bid != -35) {
            x_ek_push(x, 2, id, 0);
            x_push_args_rev(x, (int)ast.expr_a[id]);
            return;
        }
    }
    let eff_argc = argc;
    if (bid == -35) {
        eff_argc = argc - 1;
    }
    let padded = 0;
    let regc = abi_reg_count(x.target);
    let on_stack = 0;
    if (eff_argc > regc) {
        on_stack = eff_argc - regc;
    }
    if (((x.stack_depth + on_stack) & 1) == 1) {
        x_sub_ri32(x, 4, 8);
        x.stack_depth = x.stack_depth + 1;
        padded = 1;
    }
    x_ek_push(x, 2, id, padded);
    x_push_args_rev(x, (int)ast.expr_a[id]);
}

bool x_sib_ok(struct X64* x, int id) {
    let ast = x.ast;
    if (x.inl_fid >= 0) { return false; }
    let b = (int)ast.expr_a[id];
    let i = (int)ast.expr_b[id];
    if ((int)ast.expr_kind[b] != 5 || (int)ast.expr_kind[i] != 5) { return false; }
    if ((int)x.local_reg[(int)ast.expr_a[b]] == 0) { return false; }
    if ((int)x.local_reg[(int)ast.expr_a[i]] == 0) { return false; }
    let esz = ast_type_size(ast, (int)ast.expr_type[id]);
    return esz == 1 || esz == 2 || esz == 4 || esz == 8;
}

void x_emit_sib_load(struct X64* x, int id) {
    let ast = x.ast;
    let ty = (int)ast.expr_type[id];
    let base = (int)x.local_reg[(int)ast.expr_a[(int)ast.expr_a[id]]];
    let idx = (int)x.local_reg[(int)ast.expr_a[(int)ast.expr_b[id]]];
    x_mov_sib_load(x, ast_type_size(ast, ty), ty_is_signed(ty), base, idx);
    x_push_r(x, 0);
    x.stack_depth = x.stack_depth + 1;
}

void x_visit_binop(struct X64* x, int id, int want_addr) {
    let ast = x.ast;
    let op = (int)ast.expr_a[id];
    if (op == 52) {
        let l_end = x_fresh_label(x);
        x_ek_push(x, 4, l_end, 0);
        x_ek_push(x, 1, (int)ast.expr_c[id], 0);
        x_ek_push(x, 3, op, l_end);
        x_ek_push(x, 1, (int)ast.expr_b[id], 0);
        return;
    }
    if (op == 53) {
        let l_end = x_fresh_label(x);
        x_ek_push(x, 4, l_end, 0);
        x_ek_push(x, 1, (int)ast.expr_c[id], 0);
        x_ek_push(x, 3, op, l_end);
        x_ek_push(x, 1, (int)ast.expr_b[id], 0);
        return;
    }
    if (!x_rhs_imm(x, id) && x_rhs_local(x, (int)ast.expr_c[id])) {
        x_ek_push(x, 5, id, 0);
        x_ek_push(x, 1, (int)ast.expr_b[id], 0);
        return;
    }
    x_ek_push(x, 2, id, want_addr);
    if (!x_rhs_imm(x, id)) {
        x_ek_push(x, 1, (int)ast.expr_c[id], 0);
    }
    x_ek_push(x, 1, (int)ast.expr_b[id], 0);
    return;
}

void x_visit_expr(struct X64* x, int id, int want_addr) {
    let ast = x.ast;
    let k = (int)ast.expr_kind[id];
    if (k == 9) {
        x_visit_call(x, id);
        return;
    }
    if (k == 8) {
        x_visit_binop(x, id, want_addr);
        return;
    }
    if (k == 10 && want_addr == 0 && x_sib_ok(x, id)) {
        x_ek_push(x, 6, id, 0);
        return;
    }
    x_ek_push(x, 2, id, want_addr);
    if (k == 6) {
        if ((int)ast.expr_a[id] == 3) {
            x_ek_push(x, 1, (int)ast.expr_b[id], 1);
            return;
        }
        x_ek_push(x, 1, (int)ast.expr_b[id], 0);
        return;
    }
    if (k == 7) {
        x_ek_push(x, 1, (int)ast.expr_b[id], 0);
        return;
    }
    if (k == 10) {
        x_ek_push(x, 1, (int)ast.expr_b[id], 0);
        x_ek_push(x, 1, (int)ast.expr_a[id], 0);
        return;
    }
    if (k == 11) {
        if ((int)ast.expr_c[id] != 0) {
            x_ek_push(x, 1, (int)ast.expr_a[id], 0);
        } else {
            x_ek_push(x, 1, (int)ast.expr_a[id], 1);
        }
    }
}

void x_finish_global(struct X64* x, int id, int want_addr) {
    let ast = x.ast;
    let gid = (int)ast.expr_a[id];
    let goff = 4096 + (int)ast.global_offset[gid];
    x_lea_rip(x, 0, 6, goff);
    if (want_addr == 0) {
        if ((int)ast.global_count[gid] == 1) {
            let ty = (int)ast.global_type[gid];
            x_mov_mem_load(x, ast_type_size(ast, ty), ty_is_signed(ty), 0);
        }
    }
    x_push_r(x, 0);
    x.stack_depth = x.stack_depth + 1;
}

void x_finish_leaf(struct X64* x, int id, int k, int want_addr) {
    let ast = x.ast;
    if (k == 1) {
        x_mov_ri64(x, 0, (int)ast.expr_a[id]);
        x_push_r(x, 0);
        x.stack_depth = x.stack_depth + 1;
        return;
    }
    if (k == 2) {
        x_push_imm(x, (int)ast.expr_a[id]);
        x.stack_depth = x.stack_depth + 1;
        return;
    }
    if (k == 3) {
        let ro_off = x_add_str_tok(x, (int)ast.expr_tok[id]);
        x_lea_rip(x, 0, 3, ro_off);
        x_push_r(x, 0);
        x.stack_depth = x.stack_depth + 1;
        return;
    }
    if (k == 4) {
        x_push_imm(x, (int)ast.expr_a[id]);
        x.stack_depth = x.stack_depth + 1;
        return;
    }
    let lid = (int)ast.expr_a[id];
    if (x.inl_fid >= 0) {
        assert(want_addr == 0);
        x_inl_load_param(x, 0, lid);
        x_push_r(x, 0);
        x.stack_depth = x.stack_depth + 1;
        return;
    }
    let lreg = (int)x.local_reg[lid];
    if (lreg != 0 && want_addr == 0) {
        x_mov_rr(x, 0, lreg);
        x_push_r(x, 0);
        x.stack_depth = x.stack_depth + 1;
        return;
    }
    let off = 0 - (int)ast.local_offset[lid];
    if (want_addr != 0) {
        x_lea_rbp(x, 0, off);
        x_push_r(x, 0);
        x.stack_depth = x.stack_depth + 1;
        return;
    }
    let ty = (int)ast.local_type[lid];
    x_mov_rbp_load(x, ast_type_size(ast, ty), ty_is_signed(ty), off);
    x_push_r(x, 0);
    x.stack_depth = x.stack_depth + 1;
}

void x_emit_assert_check(struct X64* x, int tok) {
    let l_ok = x_fresh_label(x);
    let ro_off = x_ro_assert_msg(x, tok);
    let msg_len = x.rodata_len - ro_off - 1;
    x_pop_r(x, 0);
    x.stack_depth = x.stack_depth - 1;
    x_u8(x, 72);
    x_u8(x, 133);
    x_u8(x, 192);
    x_jne_label(x, l_ok);
    let padded = 0;
    if ((x.stack_depth & 1) == 1) {
        x_sub_ri32(x, 4, 8);
        padded = 1;
    }
    let shadow = abi_shadow(x.target);
    if (shadow != 0) {
        x_sub_ri32(x, 4, shadow);
    }
    x_lea_rip(x, x_reg_arg(x.target, 0), 3, ro_off);
    x_mov_ri32(x, x_reg_arg(x.target, 1), msg_len);
    x_call_rel(x, 4, 7);
    let release = padded * 8 + shadow;
    if (release != 0) {
        x_add_ri32(x, 4, release);
    }
    x_mark_label(x, l_ok);
    x_push_imm(x, 0);
    x.stack_depth = x.stack_depth + 1;
}

void x_finish_call_idx_field(struct X64* x, int id, int k, int flag) {
    let ast = x.ast;
    if (k == 9) {
        let fid = (int)ast.expr_c[id];
        if (fid == -28) {
            x_emit_assert_check(x, (int)ast.expr_tok[id]);
            return;
        }
        if (fid == -35) {
            x_emit_call_indirect(x, (int)ast.expr_b[id], flag);
            x_push_r(x, 0);
            x.stack_depth = x.stack_depth + 1;
            return;
        }
        if (fid <= -11) {
            x_emit_kernel_builtin(x, fid);
            return;
        }
        x_emit_call_target(x, fid, (int)ast.expr_tok[id], (int)ast.expr_b[id], flag);
        x_push_r(x, 0);
        x.stack_depth = x.stack_depth + 1;
        return;
    }
    let sc = x_reg_scratch(x.target);
    let ty = (int)ast.expr_type[id];
    if (k == 10) {
        let esz = ast_type_size(ast, ty);
        x_pop_r(x, 0);
        x_imul_ri32(x, 0, esz);
        x_pop_r(x, sc);
        x_alu_rr(x, 1, 0, sc);
        x.stack_depth = x.stack_depth - 1;
        if (flag == 0) {
            x_mov_mem_load(x, ast_type_size(ast, ty), ty_is_signed(ty), 0);
        }
        x_push_r(x, 0);
        return;
    }
    let foff = (int)ast.expr_b[id];
    x_pop_r(x, 0);
    if (foff != 0) {
        x_add_ri32(x, 0, foff);
    }
    if (flag == 0) {
        x_mov_mem_load(x, ast_type_size(ast, ty), ty_is_signed(ty), 0);
    }
    x_push_r(x, 0);
}

void x_finish_compound(struct X64* x, int id, int k, int flag) {
    let ast = x.ast;
    if (k == 6) {
        let op = (int)ast.expr_a[id];
        if (op == 3) {
            return;
        }
        if (op == 4) {
            if (flag != 0) {
                return;
            }
            let ty = (int)ast.expr_type[id];
            x_pop_r(x, 0);
            x_mov_mem_load(x, ast_type_size(ast, ty), ty_is_signed(ty), 0);
            x_push_r(x, 0);
            return;
        }
        x_pop_r(x, 0);
        if (op == 5) {
            x_u8(x, 72);
            x_u8(x, 133);
            x_u8(x, 192);
            x_setcc_al(x, 148);
            x_push_r(x, 0);
            return;
        }
        x_u8(x, 72);
        x_u8(x, 247);
        if (op == 1) { x_u8(x, 216); } else { x_u8(x, 208); }
        x_push_r(x, 0);
        return;
    }
    if (k == 7) {
        x_pop_r(x, 0);
        x_emit_cast_ty(x, (int)ast.expr_type[(int)ast.expr_b[id]], (int)ast.expr_a[id]);
        x_push_r(x, 0);
        return;
    }
    if (k == 8) {
        x_emit_binop(x, id);
        return;
    }
    x_finish_call_idx_field(x, id, k, flag);
}

void x_emit_sc_mid(struct X64* x, int op, int l_end) {
    x_pop_r(x, 0);
    x_u8(x, 72);
    x_u8(x, 133);
    x_u8(x, 192);
    x_setcc_al(x, 149);
    x_push_r(x, 0);
    x_u8(x, 72);
    x_u8(x, 133);
    x_u8(x, 192);
    if (op == 52) {
        x_je_label(x, l_end);
    } else {
        x_jne_label(x, l_end);
    }
    x_pop_r(x, 0);
    x.stack_depth = x.stack_depth - 1;
}

void x_emit_sc_end(struct X64* x, int l_end) {
    x_pop_r(x, 0);
    x_u8(x, 72);
    x_u8(x, 133);
    x_u8(x, 192);
    x_setcc_al(x, 149);
    x_push_r(x, 0);
    x_mark_label(x, l_end);
}

void x_finish_node(struct X64* x, int id, int flag) {
    let ek = (int)x.ast.expr_kind[id];
    if (ek == 14) {
        x_lea_rip(x, 0, 2, (int)x.ast.expr_a[id]);
        x_push_r(x, 0);
        x.stack_depth = x.stack_depth + 1;
        return;
    }
    if (ek == 13) {
        x_finish_global(x, id, flag);
        return;
    }
    if (ek <= 5) {
        x_finish_leaf(x, id, ek, flag);
        return;
    }
    x_finish_compound(x, id, ek, flag);
}

void x_step_expr(struct X64* x, int kind, int id, int flag) {
    if (kind == 1) { x_visit_expr(x, id, flag); return; }
    if (kind == 3) { x_emit_sc_mid(x, id, flag); return; }
    if (kind == 4) { x_emit_sc_end(x, id); return; }
    if (kind == 5) { x_emit_binop_local(x, id); return; }
    if (kind == 6) { x_emit_sib_load(x, id); return; }
    if (kind == 7) { x_inl_begin(x, id); return; }
    if (kind == 8) { x_inl_end(x, id); return; }
    x_finish_node(x, id, flag);
}

void x_emit_expr(struct X64* x, int root, int want_addr) {
    assert(x.inl_fid == -1);
    x.ek_len = 0;
    x_ek_push(x, 1, root, want_addr);
    let steps = 0;
    while (steps < limit_eval_stack()) {
        steps = steps + 1;
        if (x.ek_len == 0) {
            assert(x.inl_fid == -1);
            return;
        }
        x.ek_len = x.ek_len - 1;
        let kind = (int)x.ek_kind[x.ek_len];
        let id = (int)x.ek_id[x.ek_len];
        let flag = (int)x.ek_flag[x.ek_len];
        x_step_expr(x, kind, id, flag);
    }
    fail_steps("x64 expr", limit_eval_stack());
}
