void cg_ek_push(struct Codegen* cg, int kind, int id, int flag) {
    if (cg.ek_len >= limit_eval_stack()) {
        fail_capacity("cg expr stack", limit_eval_stack());
    }
    cg.ek_kind[cg.ek_len] = (u64)kind;
    cg.ek_id[cg.ek_len] = (u64)id;
    cg.ek_flag[cg.ek_len] = (u64)flag;
    cg.ek_len = cg.ek_len + 1;
}

void cg_emit_reverse_args(struct Codegen* cg, int count) {
    let sc = abi_scratch(cg.target);
    let low = 0;
    let half = count / 2;
    let steps = 0;
    while (steps < limit_params()) {
        steps = steps + 1;
        if (low >= half) {
            return;
        }
        let high = count - 1 - low;
        out_text(cg.out, "  mov rax, QWORD PTR [rsp+");
        out_decimal(cg.out, low * 8);
        out_text(cg.out, "]\n  mov ");
        out_text(cg.out, sc);
        out_text(cg.out, ", QWORD PTR [rsp+");
        out_decimal(cg.out, high * 8);
        out_text(cg.out, "]\n  mov QWORD PTR [rsp+");
        out_decimal(cg.out, low * 8);
        out_text(cg.out, "], ");
        out_text(cg.out, sc);
        out_text(cg.out, "\n  mov QWORD PTR [rsp+");
        out_decimal(cg.out, high * 8);
        out_text(cg.out, "], rax\n");
        low = low + 1;
    }
    fail_steps("reverse args", limit_params());
}

void cg_pop_reg_args_rev(struct Codegen* cg, int count) {
    let i = count - 1;
    let steps = 0;
    while (steps < limit_params()) {
        steps = steps + 1;
        if (i < 0) {
            return;
        }
        out_text(cg.out, "  pop ");
        out_text(cg.out, abi_reg_name(cg.target, i));
        out_text(cg.out, "\n");
        i = i - 1;
    }
    fail_steps("pop reg args", limit_params());
}

void cg_pop_reg_args_fwd(struct Codegen* cg, int count) {
    let i = 0;
    let steps = 0;
    while (steps < limit_params()) {
        steps = steps + 1;
        if (i >= count) {
            return;
        }
        out_text(cg.out, "  pop ");
        out_text(cg.out, abi_reg_name(cg.target, i));
        out_text(cg.out, "\n");
        i = i + 1;
    }
    fail_steps("pop reg args fwd", limit_params());
}

void cg_emit_call_raw(struct Codegen* cg, int tok, int argc, int padded) {
    let regc = abi_reg_count(cg.target);
    let on_stack = 0;
    if (argc > regc) {
        on_stack = argc - regc;
    }
    if (on_stack == 0) {
        cg_pop_reg_args_rev(cg, argc);
    } else {
        cg_emit_reverse_args(cg, argc);
        cg_pop_reg_args_fwd(cg, regc);
    }
    let shadow = abi_shadow(cg.target);
    if (shadow != 0) {
        out_text(cg.out, "  sub rsp, ");
        out_decimal(cg.out, shadow);
        out_text(cg.out, "\n");
    }
    out_text(cg.out, "  call ");
    if (tok >= 0) {
        cg_emit_span(cg, (int)cg.tokens.file[tok], (int)cg.tokens.start[tok], (int)cg.tokens.end[tok]);
    } else {
        out_text(cg.out, "k_rt_write");
    }
    out_text(cg.out, "\n");
    let release = (on_stack + padded) * 8 + shadow;
    if (release != 0) {
        out_text(cg.out, "  add rsp, ");
        out_decimal(cg.out, release);
        out_text(cg.out, "\n");
    }
    cg.stack_depth = cg.stack_depth - argc - padded;
}

void cg_emit_kernel_asm(struct Codegen* cg, int bid) {
    if (bid == -11) { out_text(cg.out, "  pop rax\n  pop rdx\n  out dx, al\n"); cg.stack_depth = cg.stack_depth - 2; return; }
    if (bid == -12) { out_text(cg.out, "  pop rdx\n  xor eax, eax\n  in al, dx\n"); cg.stack_depth = cg.stack_depth - 1; return; }
    if (bid == -29) { out_text(cg.out, "  pop rax\n  pop rdx\n  out dx, ax\n"); cg.stack_depth = cg.stack_depth - 2; return; }
    if (bid == -30) { out_text(cg.out, "  pop rdx\n  xor eax, eax\n  in ax, dx\n"); cg.stack_depth = cg.stack_depth - 1; return; }
    if (bid == -31) { out_text(cg.out, "  pop rax\n  pop rdx\n  out dx, eax\n"); cg.stack_depth = cg.stack_depth - 2; return; }
    if (bid == -32) { out_text(cg.out, "  pop rdx\n  xor eax, eax\n  in eax, dx\n"); cg.stack_depth = cg.stack_depth - 1; return; }
    if (bid == -13) { out_text(cg.out, "  cli\n"); return; }
    if (bid == -14) { out_text(cg.out, "  sti\n"); return; }
    if (bid == -15) { out_text(cg.out, "  hlt\n"); return; }
    if (bid == -16) { out_text(cg.out, "  pause\n"); return; }
    if (bid == -17) { out_text(cg.out, "  mov rax, cr0\n"); return; }
    if (bid == -18) { out_text(cg.out, "  mov rax, cr2\n"); return; }
    if (bid == -19) { out_text(cg.out, "  mov rax, cr3\n"); return; }
    if (bid == -20) { out_text(cg.out, "  mov rax, cr4\n"); return; }
    if (bid == -21) { out_text(cg.out, "  pop rax\n  mov cr0, rax\n"); cg.stack_depth = cg.stack_depth - 1; return; }
    if (bid == -22) { out_text(cg.out, "  pop rax\n  mov cr3, rax\n"); cg.stack_depth = cg.stack_depth - 1; return; }
    if (bid == -23) { out_text(cg.out, "  pop rax\n  lidt [rax]\n"); cg.stack_depth = cg.stack_depth - 1; return; }
    if (bid == -24) { out_text(cg.out, "  pop rax\n  sidt [rax]\n"); cg.stack_depth = cg.stack_depth - 1; return; }
    if (bid == -25) { out_text(cg.out, "  pop rax\n  invlpg [rax]\n"); cg.stack_depth = cg.stack_depth - 1; return; }
    if (bid == -26) { out_text(cg.out, "  pop rcx\n  rdmsr\n  shl rdx, 32\n  or rax, rdx\n"); cg.stack_depth = cg.stack_depth - 1; return; }
    if (bid == -27) { out_text(cg.out, "  pop rax\n  pop rcx\n  mov rdx, rax\n  shr rdx, 32\n  wrmsr\n"); cg.stack_depth = cg.stack_depth - 2; return; }
    if (bid == -33) { out_text(cg.out, "  pop rax\n  lgdt [rax]\n"); cg.stack_depth = cg.stack_depth - 1; return; }
    if (bid == -34) { out_text(cg.out, "  pop rax\n  ltr ax\n"); cg.stack_depth = cg.stack_depth - 1; return; }
    if (bid == -36) { out_text(cg.out, "  rdtsc\n  shl rdx, 32\n  or rax, rdx\n"); return; }
    if (bid == -37) { out_text(cg.out, "  mfence\n"); return; }
    if (bid == -38) { out_text(cg.out, "  lfence\n"); return; }
    if (bid == -39) { out_text(cg.out, "  sfence\n"); return; }
    if (bid == -40) { out_text(cg.out, "  swapgs\n"); return; }
    if (bid == -41) { out_text(cg.out, "  mov rax, rsp\n"); return; }
    if (bid == -42) { out_text(cg.out, "  pop rax\n  pop rdx\n  xchg [rdx], rax\n"); cg.stack_depth = cg.stack_depth - 2; return; }
    if (bid == -43) { out_text(cg.out, "  pop rcx\n  pop rax\n  pop rdx\n  lock cmpxchg [rdx], rcx\n"); cg.stack_depth = cg.stack_depth - 3; return; }
    if (bid == -44) { out_text(cg.out, "  pop rax\n  xor ecx, ecx\n  push rbx\n  cpuid\n  pop rbx\n  mov eax, eax\n"); cg.stack_depth = cg.stack_depth - 1; return; }
}

void cg_emit_builtin(struct Codegen* cg, int id, int bid, int padded) {
    if (bid == -10) {
        let arg_node = (int)cg.ast.expr_a[id];
        let str_expr = (int)cg.ast.arg_expr[arg_node];
        let stok = (int)cg.ast.expr_tok[str_expr];
        let sid = cg_add_string(cg, stok);
        let slen = cg_str_byte_len(cg, stok);
        if (cg.target == 2) {
            out_text(cg.out, "  push 1\n  lea rax, .Lstr_");
            out_decimal(cg.out, sid);
            out_text(cg.out, "[rip]\n  push rax\n  push ");
            out_decimal(cg.out, slen);
            out_text(cg.out, "\n");
            cg.stack_depth = cg.stack_depth + 3;
            cg_emit_call_raw(cg, -1, 3, padded);
            return;
        }
        out_text(cg.out, "  mov rax, 1\n  mov rdi, 1\n  lea rsi, .Lstr_");
        out_decimal(cg.out, sid);
        out_text(cg.out, "[rip]\n  mov rdx, ");
        out_decimal(cg.out, slen);
        out_text(cg.out, "\n  syscall\n");
        return;
    }
    if (bid == -28) {
        let l_ok = cg_fresh_label(cg);
        out_text(cg.out, "  pop rax\n  test rax, rax\n  jne .L");
        out_decimal(cg.out, l_ok);
        out_text(cg.out, "\n  mov ");
        out_text(cg.out, abi_reg_name(cg.target, 0));
        out_text(cg.out, ", 101\n  call k_rt_exit\n.L");
        out_decimal(cg.out, l_ok);
        out_text(cg.out, ":\n");
        cg.stack_depth = cg.stack_depth - 1;
        return;
    }
    cg_emit_kernel_asm(cg, bid);
}

void cg_emit_cmp(struct Codegen* cg, int op, bool is_signed) {
    let sc = abi_scratch(cg.target);
    out_text(cg.out, "  cmp rax, ");
    out_text(cg.out, sc);
    out_text(cg.out, "\n  ");
    if (op == 27) { out_text(cg.out, "sete al\n"); }
    if (op == 28) { out_text(cg.out, "setne al\n"); }
    if (op == 29) {
        if (is_signed) { out_text(cg.out, "setl al\n"); } else { out_text(cg.out, "setb al\n"); }
    }
    if (op == 30) {
        if (is_signed) { out_text(cg.out, "setle al\n"); } else { out_text(cg.out, "setbe al\n"); }
    }
    if (op == 31) {
        if (is_signed) { out_text(cg.out, "setg al\n"); } else { out_text(cg.out, "seta al\n"); }
    }
    if (op == 32) {
        if (is_signed) { out_text(cg.out, "setge al\n"); } else { out_text(cg.out, "setae al\n"); }
    }
    out_text(cg.out, "  movzx eax, al\n");
}

void cg_emit_binop(struct Codegen* cg, int id) {
    let ast = cg.ast;
    let op = (int)ast.expr_a[id];
    let lty = (int)ast.expr_type[(int)ast.expr_b[id]];
    let sc = abi_scratch(cg.target);
    out_text(cg.out, "  pop ");
    out_text(cg.out, sc);
    out_text(cg.out, "\n  pop rax\n");
    cg.stack_depth = cg.stack_depth - 2;
    if (op == 22) { out_text(cg.out, "  add rax, "); out_text(cg.out, sc); out_text(cg.out, "\n"); }
    if (op == 23) { out_text(cg.out, "  sub rax, "); out_text(cg.out, sc); out_text(cg.out, "\n"); }
    if (op == 24) { out_text(cg.out, "  imul rax, "); out_text(cg.out, sc); out_text(cg.out, "\n"); }
    if (op == 25) {
        if (ty_is_signed(lty)) {
            out_text(cg.out, "  cqo\n  idiv ");
        } else {
            out_text(cg.out, "  xor rdx, rdx\n  div ");
        }
        out_text(cg.out, sc);
        out_text(cg.out, "\n");
    }
    if (op == 50) {
        if (ty_is_signed(lty)) {
            out_text(cg.out, "  cqo\n  idiv ");
        } else {
            out_text(cg.out, "  xor rdx, rdx\n  div ");
        }
        out_text(cg.out, sc);
        out_text(cg.out, "\n  mov rax, rdx\n");
    }
    if (op == 33) { out_text(cg.out, "  and rax, "); out_text(cg.out, sc); out_text(cg.out, "\n"); }
    if (op == 34) { out_text(cg.out, "  or rax, "); out_text(cg.out, sc); out_text(cg.out, "\n"); }
    if (op == 35) { out_text(cg.out, "  xor rax, "); out_text(cg.out, sc); out_text(cg.out, "\n"); }
    if (op == 37) { out_text(cg.out, "  mov rcx, "); out_text(cg.out, sc); out_text(cg.out, "\n  shl rax, cl\n"); }
    if (op == 38) {
        out_text(cg.out, "  mov rcx, ");
        out_text(cg.out, sc);
        if (ty_is_signed(lty)) {
            out_text(cg.out, "\n  sar rax, cl\n");
        } else {
            out_text(cg.out, "\n  shr rax, cl\n");
        }
    }
    if (op >= 27) {
        if (op <= 32) {
            cg_emit_cmp(cg, op, ty_is_signed(lty));
        }
    }
    out_text(cg.out, "  push rax\n");
    cg.stack_depth = cg.stack_depth + 1;
}

void cg_ek_reverse_range(struct Codegen* cg, int lo_start, int hi_start) {
    let lo = lo_start;
    let hi = hi_start;
    let s2 = 0;
    while (s2 < limit_args()) {
        s2 = s2 + 1;
        if (lo >= hi) {
            return;
        }
        let tk = cg.ek_kind[lo];
        let ti = cg.ek_id[lo];
        let tf = cg.ek_flag[lo];
        cg.ek_kind[lo] = cg.ek_kind[hi];
        cg.ek_id[lo] = cg.ek_id[hi];
        cg.ek_flag[lo] = cg.ek_flag[hi];
        cg.ek_kind[hi] = tk;
        cg.ek_id[hi] = ti;
        cg.ek_flag[hi] = tf;
        lo = lo + 1;
        hi = hi - 1;
    }
    fail_steps("cg rev args", limit_args());
}

void cg_push_args_rev(struct Codegen* cg, int first_arg, int count) {
    let cur = first_arg;
    let base_len = cg.ek_len;
    let steps = 0;
    while (steps < limit_args()) {
        steps = steps + 1;
        if (cur < 0) {
            cg_ek_reverse_range(cg, base_len, cg.ek_len - 1);
            return;
        }
        cg_ek_push(cg, 1, (int)cg.ast.arg_expr[cur], 0);
        cur = (int)cg.ast.arg_next[cur];
    }
    fail_steps("cg collect args", limit_args());
}

void cg_visit_call(struct Codegen* cg, int id) {
    let ast = cg.ast;
    let bid = (int)ast.expr_c[id];
    let argc = (int)ast.expr_b[id];
    if (bid == -10) {
        let padded = 0;
        if (cg.target == 2) {
            if ((cg.stack_depth & 1) == 1) {
                out_text(cg.out, "  sub rsp, 8\n");
                cg.stack_depth = cg.stack_depth + 1;
                padded = 1;
            }
        }
        cg_emit_builtin(cg, id, bid, padded);
        out_text(cg.out, "  push 0\n");
        cg.stack_depth = cg.stack_depth + 1;
        return;
    }
    let padded = 0;
    if (bid >= 0) {
        let regc = abi_reg_count(cg.target);
        let on_stack = 0;
        if (argc > regc) {
            on_stack = argc - regc;
        }
        if (((cg.stack_depth + on_stack) & 1) == 1) {
            out_text(cg.out, "  sub rsp, 8\n");
            cg.stack_depth = cg.stack_depth + 1;
            padded = 1;
        }
    }
    cg_ek_push(cg, 2, id, padded);
    cg_push_args_rev(cg, (int)ast.expr_a[id], argc);
}

void cg_visit_expr(struct Codegen* cg, int id, int want_addr) {
    let ast = cg.ast;
    let k = (int)ast.expr_kind[id];
    if (k == 9) {
        cg_visit_call(cg, id);
        return;
    }
    cg_ek_push(cg, 2, id, want_addr);
    if (k == 6) {
        let op = (int)ast.expr_a[id];
        if (op == 3) {
            cg_ek_push(cg, 1, (int)ast.expr_b[id], 1);
            return;
        }
        cg_ek_push(cg, 1, (int)ast.expr_b[id], 0);
        return;
    }
    if (k == 7) {
        cg_ek_push(cg, 1, (int)ast.expr_b[id], 0);
        return;
    }
    if (k == 8) {
        cg_ek_push(cg, 1, (int)ast.expr_c[id], 0);
        cg_ek_push(cg, 1, (int)ast.expr_b[id], 0);
        return;
    }
    if (k == 10) {
        cg_ek_push(cg, 1, (int)ast.expr_b[id], 0);
        cg_ek_push(cg, 1, (int)ast.expr_a[id], 0);
        return;
    }
    if (k == 11) {
        let is_ptr = (int)ast.expr_c[id];
        if (is_ptr != 0) {
            cg_ek_push(cg, 1, (int)ast.expr_a[id], 0);
        } else {
            cg_ek_push(cg, 1, (int)ast.expr_a[id], 1);
        }
    }
}

void cg_finish_leaf(struct Codegen* cg, int id, int k, int want_addr) {
    let ast = cg.ast;
    if (k == 1) {
        if ((int)ast.expr_a[id] == 0) {
            out_text(cg.out, "  xor eax, eax\n  push rax\n");
            cg.stack_depth = cg.stack_depth + 1;
            return;
        }
        out_text(cg.out, "  mov rax, ");
        out_signed(cg.out, (int)ast.expr_a[id]);
        out_text(cg.out, "\n  push rax\n");
        cg.stack_depth = cg.stack_depth + 1;
        return;
    }
    if (k == 2) {
        out_text(cg.out, "  push ");
        out_decimal(cg.out, (int)ast.expr_a[id]);
        out_text(cg.out, "\n");
        cg.stack_depth = cg.stack_depth + 1;
        return;
    }
    if (k == 3) {
        let sid = cg_add_string(cg, (int)ast.expr_tok[id]);
        out_text(cg.out, "  lea rax, .Lstr_");
        out_decimal(cg.out, sid);
        out_text(cg.out, "[rip]\n  push rax\n");
        cg.stack_depth = cg.stack_depth + 1;
        return;
    }
    if (k == 4) {
        out_text(cg.out, "  push ");
        out_decimal(cg.out, (int)ast.expr_a[id]);
        out_text(cg.out, "\n");
        cg.stack_depth = cg.stack_depth + 1;
        return;
    }
    let lid = (int)ast.expr_a[id];
    if (lid < 0) {
        let tok = (int)ast.expr_tok[id];
        out_text(cg.out, "  lea rax, ");
        cg_emit_span(cg, (int)cg.tokens.file[tok], (int)cg.tokens.start[tok], (int)cg.tokens.end[tok]);
        out_text(cg.out, "[rip]\n  push rax\n");
        cg.stack_depth = cg.stack_depth + 1;
        return;
    }
    if (want_addr != 0) {
        out_text(cg.out, "  lea rax, [rbp-");
        out_decimal(cg.out, (int)ast.local_offset[lid]);
        out_text(cg.out, "]\n  push rax\n");
        cg.stack_depth = cg.stack_depth + 1;
        return;
    }
    cg_emit_local_load(cg, lid);
    out_text(cg.out, "  push rax\n");
    cg.stack_depth = cg.stack_depth + 1;
}

void cg_finish_call_idx_field(struct Codegen* cg, int id, int k, int flag) {
    let ast = cg.ast;
    if (k == 9) {
        let bid = (int)ast.expr_c[id];
        if (bid < 0) {
            cg_emit_builtin(cg, id, bid, flag);
            if (ty_base((int)ast.expr_type[id]) == 10) {
                out_text(cg.out, "  push 0\n");
                cg.stack_depth = cg.stack_depth + 1;
            }
            return;
        }
        cg_emit_call_raw(cg, (int)ast.expr_tok[id], (int)ast.expr_b[id], flag);
        out_text(cg.out, "  push rax\n");
        cg.stack_depth = cg.stack_depth + 1;
        return;
    }
    let sc = abi_scratch(cg.target);
    if (k == 10) {
        let esz = ast_type_size(ast, (int)ast.expr_type[id]);
        out_text(cg.out, "  pop rax\n  imul rax, ");
        out_decimal(cg.out, esz);
        out_text(cg.out, "\n  pop ");
        out_text(cg.out, sc);
        out_text(cg.out, "\n  add rax, ");
        out_text(cg.out, sc);
        out_text(cg.out, "\n");
        cg.stack_depth = cg.stack_depth - 1;
        if (flag == 0) {
            cg_emit_load_addr(cg, (int)ast.expr_type[id], "rax");
        }
        out_text(cg.out, "  push rax\n");
        return;
    }
    let foff = (int)ast.expr_b[id];
    out_text(cg.out, "  pop rax\n");
    if (foff != 0) {
        out_text(cg.out, "  add rax, ");
        out_decimal(cg.out, foff);
        out_text(cg.out, "\n");
    }
    if (flag == 0) {
        cg_emit_load_addr(cg, (int)ast.expr_type[id], "rax");
    }
    out_text(cg.out, "  push rax\n");
}

void cg_finish_compound(struct Codegen* cg, int id, int k, int flag) {
    let ast = cg.ast;
    if (k == 6) {
        let op = (int)ast.expr_a[id];
        if (op == 3) {
            return;
        }
        if (op == 4) {
            if (flag != 0) {
                return;
            }
            out_text(cg.out, "  pop rax\n");
            cg_emit_load_addr(cg, (int)ast.expr_type[id], "rax");
            out_text(cg.out, "  push rax\n");
            return;
        }
        out_text(cg.out, "  pop rax\n");
        if (op == 1) { out_text(cg.out, "  neg rax\n"); }
        if (op == 2) { out_text(cg.out, "  not rax\n"); }
        if (op == 5) { out_text(cg.out, "  test rax, rax\n  sete al\n  movzx eax, al\n"); }
        out_text(cg.out, "  push rax\n");
        return;
    }
    if (k == 7) {
        out_text(cg.out, "  pop rax\n");
        cg_emit_cast(cg, (int)ast.expr_a[id]);
        out_text(cg.out, "  push rax\n");
        return;
    }
    if (k == 8) {
        cg_emit_binop(cg, id);
        return;
    }
    cg_finish_call_idx_field(cg, id, k, flag);
}

void cg_finish_global(struct Codegen* cg, int id, int want_addr) {
    let ast = cg.ast;
    let gid = (int)ast.expr_a[id];
    out_text(cg.out, "  lea rax, [rip + ");
    cg_emit_span(cg, (int)ast.global_file[gid], (int)ast.global_start[gid], (int)ast.global_end[gid]);
    out_text(cg.out, "]\n");
    if (want_addr == 0) {
        if ((int)ast.global_count[gid] == 1) {
            cg_emit_load_addr(cg, (int)ast.global_type[gid], "rax");
        }
    }
    out_text(cg.out, "  push rax\n");
    cg.stack_depth = cg.stack_depth + 1;
}

void cg_finish_node(struct Codegen* cg, int id, int flag) {
    let ek = (int)cg.ast.expr_kind[id];
    if (ek == 13) {
        cg_finish_global(cg, id, flag);
        return;
    }
    if (ek <= 5) {
        cg_finish_leaf(cg, id, ek, flag);
        return;
    }
    cg_finish_compound(cg, id, ek, flag);
}

void cg_emit_expr(struct Codegen* cg, int root, int want_addr) {
    cg.ek_len = 0;
    cg_ek_push(cg, 1, root, want_addr);
    let steps = 0;
    while (steps < limit_eval_stack()) {
        steps = steps + 1;
        if (cg.ek_len == 0) {
            return;
        }
        cg.ek_len = cg.ek_len - 1;
        let kind = (int)cg.ek_kind[cg.ek_len];
        let id = (int)cg.ek_id[cg.ek_len];
        let flag = (int)cg.ek_flag[cg.ek_len];
        if (kind == 1) {
            cg_visit_expr(cg, id, flag);
        } else {
            cg_finish_node(cg, id, flag);
        }
    }
    fail_steps("cg expr", limit_eval_stack());
}
