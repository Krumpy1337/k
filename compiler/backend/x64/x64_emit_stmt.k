void x_sk_push(struct X64* x, int kind, int a, int b) {
    if (x.sk_len >= limit_parse_stack()) {
        fail_capacity("x64 stmt stack", limit_parse_stack());
    }
    x.sk_kind[x.sk_len] = (u64)kind;
    x.sk_a[x.sk_len] = (u64)a;
    x.sk_b[x.sk_len] = (u64)b;
    x.sk_len = x.sk_len + 1;
}

void x_emit_jz(struct X64* x, int lbl) {
    x_pop_r(x, 0);
    x_u8(x, 72);
    x_u8(x, 133);
    x_u8(x, 192);
    x_je_label(x, lbl);
    x.stack_depth = x.stack_depth - 1;
}

bool x_try_local_inc(struct X64* x, int lhs, int rhs) {
    let ast = x.ast;
    if ((int)ast.expr_kind[rhs] != 8) { return false; }
    let op = (int)ast.expr_a[rhs];
    if (op != 22 && op != 23) { return false; }
    let rl = (int)ast.expr_b[rhs];
    let rr = (int)ast.expr_c[rhs];
    if ((int)ast.expr_kind[rl] != 5 || (int)ast.expr_kind[rr] != 1) { return false; }
    let lid = (int)ast.expr_a[lhs];
    if ((int)ast.expr_a[rl] != lid) { return false; }
    if (ast_type_size(ast, (int)ast.local_type[lid]) != 8) { return false; }
    let imm = (int)ast.expr_a[rr];
    if (imm < -128 || imm > 127) { return false; }
    let disp = 0 - (int)ast.local_offset[lid];
    if (disp < -128 || disp > 127) { return false; }
    x_u8(x, 72);
    x_u8(x, 131);
    if (op == 22) { x_u8(x, 69); } else { x_u8(x, 109); }
    x_u8(x, disp & 255);
    x_u8(x, imm & 255);
    return true;
}

void x_emit_assign(struct X64* x, int lhs, int rhs) {
    let ast = x.ast;
    let lk = (int)ast.expr_kind[lhs];
    if (lk == 5) {
        if (x_try_local_inc(x, lhs, rhs)) {
            return;
        }
        x_emit_expr(x, rhs, 0);
        x_pop_r(x, 0);
        x.stack_depth = x.stack_depth - 1;
        let lid = (int)ast.expr_a[lhs];
        let ty = (int)ast.local_type[lid];
        x_mov_rbp_store(x, ast_type_size(ast, ty), 0 - (int)ast.local_offset[lid]);
        return;
    }
    let sc = x_reg_scratch(x.target);
    if (lk == 13) {
        x_emit_expr(x, rhs, 0);
        x_pop_r(x, 0);
        x.stack_depth = x.stack_depth - 1;
        let gid = (int)ast.expr_a[lhs];
        x_lea_rip(x, sc, 6, 4096 + (int)ast.global_offset[gid]);
        let gty = (int)ast.global_type[gid];
        x_mov_mem_store(x, ast_type_size(ast, gty), sc);
        return;
    }
    x_emit_expr(x, lhs, 1);
    x_emit_expr(x, rhs, 0);
    x_pop_r(x, 0);
    x_pop_r(x, sc);
    x.stack_depth = x.stack_depth - 2;
    let ty = (int)ast.expr_type[lhs];
    x_mov_mem_store(x, ast_type_size(ast, ty), sc);
}

void x_emit_if(struct X64* x, int sid) {
    let ast = x.ast;
    let l_else = x_fresh_label(x);
    let l_end = x_fresh_label(x);
    let el = (int)ast.stmt_c[sid];
    let th = (int)ast.stmt_b[sid];
    x_emit_expr(x, (int)ast.stmt_a[sid], 0);
    if (el >= 0) {
        x_emit_jz(x, l_else);
        x_sk_push(x, 2, l_end, 0);
        x_sk_push(x, 1, el, 0);
        x_sk_push(x, 2, l_else, 0);
        x_sk_push(x, 3, l_end, 0);
        if (th >= 0) {
            x_sk_push(x, 1, th, 0);
        }
        return;
    }
    x_emit_jz(x, l_end);
    x_sk_push(x, 2, l_end, 0);
    if (th >= 0) {
        x_sk_push(x, 1, th, 0);
    }
}

void x_emit_stmt_cf(struct X64* x, int sid, int k) {
    let ast = x.ast;
    if (k == 4) {
        x_emit_if(x, sid);
        return;
    }
    if (k == 5) {
        let l_cond = x_fresh_label(x);
        let l_end = x_fresh_label(x);
        let bd = (int)ast.stmt_b[sid];
        x_mark_label(x, l_cond);
        x_emit_expr(x, (int)ast.stmt_a[sid], 0);
        x_emit_jz(x, l_end);
        x_sk_push(x, 4, x.loop_cond_lbl, x.loop_end_lbl);
        x_sk_push(x, 2, l_end, 0);
        x_sk_push(x, 3, l_cond, 0);
        x.loop_cond_lbl = l_cond;
        x.loop_end_lbl = l_end;
        if (bd >= 0) {
            x_sk_push(x, 1, bd, 0);
        }
        return;
    }
    if (k == 6) {
        let ex = (int)ast.stmt_a[sid];
        if (ex >= 0) {
            x_emit_expr(x, ex, 0);
            x_pop_r(x, 0);
            x.stack_depth = x.stack_depth - 1;
        } else {
            x_mov_ri32(x, 0, 0);
        }
        x_jmp_label(x, x.return_label);
        return;
    }
    if (k == 7) {
        x_emit_expr(x, (int)ast.stmt_a[sid], 0);
        x_pop_r(x, 0);
        x.stack_depth = x.stack_depth - 1;
        return;
    }
    if (k == 9) {
        x_jmp_label(x, x.loop_end_lbl);
        return;
    }
    if (k == 10) {
        x_jmp_label(x, x.loop_cond_lbl);
        return;
    }
    let bd = (int)ast.stmt_a[sid];
    if (bd >= 0) {
        x_sk_push(x, 1, bd, 0);
    }
}

void x_emit_one_stmt(struct X64* x, int sid) {
    let ast = x.ast;
    let k = (int)ast.stmt_kind[sid];
    if (k == 1) {
        x_emit_expr(x, (int)ast.stmt_a[sid], 0);
        x_pop_r(x, 0);
        x.stack_depth = x.stack_depth - 1;
        let lid = (int)ast.stmt_b[sid];
        let ty = (int)ast.local_type[lid];
        x_mov_rbp_store(x, ast_type_size(ast, ty), 0 - (int)ast.local_offset[lid]);
        return;
    }
    if (k == 2) {
        return;
    }
    if (k == 3) {
        x_emit_assign(x, (int)ast.stmt_a[sid], (int)ast.stmt_b[sid]);
        return;
    }
    x_emit_stmt_cf(x, sid, k);
}

void x_spill_params(struct X64* x, int fid) {
    let ast = x.ast;
    let pstart = (int)ast.fn_param_start[fid];
    let plen = (int)ast.fn_param_len[fid];
    let regc = abi_reg_count(x.target);
    let shadow = abi_shadow(x.target);
    let i = 0;
    let steps = 0;
    while (steps < limit_params()) {
        steps = steps + 1;
        if (i >= plen) {
            return;
        }
        let pid = pstart + i;
        let lid = (int)ast.param_local[pid];
        if (i < regc) {
            x_mov_rr(x, 0, x_reg_arg(x.target, i));
        } else {
            let soff = 16 + shadow + (i - regc) * 8;
            x_mov_rbp_load(x, 8, false, soff);
        }
        let ty = (int)ast.local_type[lid];
        x_mov_rbp_store(x, ast_type_size(ast, ty), 0 - (int)ast.local_offset[lid]);
        i = i + 1;
    }
    fail_steps("x64 spill params", limit_params());
}

void x_dispatch_item(struct X64* x, int kind, int a, int b) {
    if (kind == 4) {
        x.loop_cond_lbl = a;
        x.loop_end_lbl = b;
        return;
    }
    if (kind == 2) {
        x_mark_label(x, a);
        return;
    }
    if (kind == 3) {
        x_jmp_label(x, a);
        return;
    }
    let nxt = (int)x.ast.stmt_next[a];
    if (nxt >= 0) {
        x_sk_push(x, 1, nxt, 0);
    }
    x_emit_one_stmt(x, a);
}

void x_emit_fn_body(struct X64* x, int fid) {
    let ast = x.ast;
    x.sk_len = 0;
    x.stack_depth = 0;
    let first = (int)ast.fn_body_first[fid];
    if (first >= 0) {
        x_sk_push(x, 1, first, 0);
    }
    let steps = 0;
    while (steps < limit_stmts()) {
        steps = steps + 1;
        if (x.sk_len == 0) {
            return;
        }
        x.sk_len = x.sk_len - 1;
        let kind = (int)x.sk_kind[x.sk_len];
        let a = (int)x.sk_a[x.sk_len];
        let b = (int)x.sk_b[x.sk_len];
        x_dispatch_item(x, kind, a, b);
    }
    fail_steps("x64 fn body", limit_stmts());
}

void x_emit_trace_enter(struct X64* x, int ff, int fs, int fe) {
    let ro_off = x_ro_trace_msg(x, "-> ", ff, fs, fe);
    let msg_len = x.rodata_len - ro_off - 1;
    let shadow = abi_shadow(x.target);
    if (shadow != 0) {
        x_sub_ri32(x, 4, shadow);
    }
    x_mov_ri32(x, x_reg_arg(x.target, 0), 2);
    x_lea_rip(x, x_reg_arg(x.target, 1), 3, ro_off);
    x_mov_ri32(x, x_reg_arg(x.target, 2), msg_len);
    x_call_rel(x, 4, 5);
    if (shadow != 0) {
        x_add_ri32(x, 4, shadow);
    }
}

void x_emit_trace_exit(struct X64* x, int ff, int fs, int fe) {
    let ro_off = x_ro_trace_msg(x, "<- ", ff, fs, fe);
    let msg_len = x.rodata_len - ro_off - 1;
    let pad = 8 + abi_shadow(x.target);
    x_push_r(x, 0);
    x_sub_ri32(x, 4, pad);
    x_mov_ri32(x, x_reg_arg(x.target, 0), 2);
    x_lea_rip(x, x_reg_arg(x.target, 1), 3, ro_off);
    x_mov_ri32(x, x_reg_arg(x.target, 2), msg_len);
    x_call_rel(x, 4, 5);
    x_add_ri32(x, 4, pad);
    x_pop_r(x, 0);
}

void x_emit_fn(struct X64* x, int fid) {
    let ast = x.ast;
    let ff = (int)ast.fn_file[fid];
    let fs = (int)ast.fn_start[fid];
    let fe = (int)ast.fn_end[fid];
    if (span_is_text(x.files, ff, fs, fe, "main")) {
        x.main_fn = fid;
    }
    if (span_is_text(x.files, ff, fs, fe, "kmain")) {
        if (x.main_fn < 0) {
            x.main_fn = fid;
        }
    }
    x.fn_pos[fid] = (u64)x.code_len;
    x.last_push_rax = -1;
    x.return_label = x_fresh_label(x);
    let is_isr = (int)ast.fn_is_interrupt[fid];
    if (is_isr != 0) {
        x_isr_prologue(x, (int)ast.fn_frame_size[fid]);
    } else {
        x_prologue(x, (int)ast.fn_frame_size[fid]);
        x_spill_params(x, fid);
    }
    if (x.trace_enabled != 0) {
        x_emit_trace_enter(x, ff, fs, fe);
    }
    x_emit_fn_body(x, fid);
    x_mov_ri32(x, 0, 0);
    x_mark_label(x, x.return_label);
    if (x.trace_enabled != 0) {
        x_emit_trace_exit(x, ff, fs, fe);
    }
    if (is_isr != 0) {
        x_isr_epilogue(x);
    } else {
        x_epilogue(x);
    }
}

void x_emit_all_fns(struct X64* x) {
    let ast = x.ast;
    let i = 0;
    let steps = 0;
    while (steps < limit_functions()) {
        steps = steps + 1;
        if (i >= ast.fn_len) {
            return;
        }
        if ((int)ast.fn_is_extern[i] == 0) {
            x_emit_fn(x, i);
        }
        i = i + 1;
    }
    fail_steps("x64 emit all fns", limit_functions());
}
