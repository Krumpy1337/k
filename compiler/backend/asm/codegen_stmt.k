void cg_sk_push(struct Codegen* cg, int kind, int a, int b) {
    if (cg.sk_len >= limit_parse_stack()) {
        fail_capacity("cg stmt stack", limit_parse_stack());
    }
    cg.sk_kind[cg.sk_len] = (u64)kind;
    cg.sk_a[cg.sk_len] = (u64)a;
    cg.sk_b[cg.sk_len] = (u64)b;
    cg.sk_len = cg.sk_len + 1;
}

void cg_emit_label_def(struct Codegen* cg, int id) {
    out_text(cg.out, ".L");
    out_decimal(cg.out, id);
    out_text(cg.out, ":\n");
}

void cg_emit_jmp(struct Codegen* cg, int id) {
    out_text(cg.out, "  jmp .L");
    out_decimal(cg.out, id);
    out_text(cg.out, "\n");
}

void cg_emit_jz(struct Codegen* cg, int id) {
    out_text(cg.out, "  pop rax\n  cmp rax, 0\n  je .L");
    out_decimal(cg.out, id);
    out_text(cg.out, "\n");
    cg.stack_depth = cg.stack_depth - 1;
}

void cg_emit_assign(struct Codegen* cg, int lhs, int rhs) {
    let sc = abi_scratch(cg.target);
    cg_emit_expr(cg, lhs, 1);
    cg_emit_expr(cg, rhs, 0);
    out_text(cg.out, "  pop rax\n  pop ");
    out_text(cg.out, sc);
    out_text(cg.out, "\n");
    cg.stack_depth = cg.stack_depth - 2;
    cg_emit_store_addr(cg, (int)cg.ast.expr_type[lhs], sc);
}

void cg_emit_if(struct Codegen* cg, int sid) {
    let ast = cg.ast;
    let l_else = cg_fresh_label(cg);
    let l_end = cg_fresh_label(cg);
    let el = (int)ast.stmt_c[sid];
    let th = (int)ast.stmt_b[sid];
    cg_emit_expr(cg, (int)ast.stmt_a[sid], 0);
    if (el >= 0) {
        cg_emit_jz(cg, l_else);
        cg_sk_push(cg, 2, l_end, 0);
        cg_sk_push(cg, 1, el, 0);
        cg_sk_push(cg, 2, l_else, 0);
        cg_sk_push(cg, 3, l_end, 0);
        if (th >= 0) {
            cg_sk_push(cg, 1, th, 0);
        }
        return;
    }
    cg_emit_jz(cg, l_end);
    cg_sk_push(cg, 2, l_end, 0);
    if (th >= 0) {
        cg_sk_push(cg, 1, th, 0);
    }
}

void cg_emit_simple_stmt(struct Codegen* cg, int sid) {
    let ast = cg.ast;
    let k = (int)ast.stmt_kind[sid];
    if (k == 3) {
        cg_emit_assign(cg, (int)ast.stmt_a[sid], (int)ast.stmt_b[sid]);
        return;
    }
    cg_emit_expr(cg, (int)ast.stmt_a[sid], 0);
    out_text(cg.out, "  pop rax\n");
    cg.stack_depth = cg.stack_depth - 1;
    if (k == 1) {
        cg_emit_local_store(cg, (int)ast.stmt_b[sid]);
    }
}

void cg_emit_while(struct Codegen* cg, int sid) {
    let ast = cg.ast;
    let l_cond = cg_fresh_label(cg);
    let l_end = cg_fresh_label(cg);
    let bd = (int)ast.stmt_b[sid];
    cg_emit_label_def(cg, l_cond);
    cg_emit_expr(cg, (int)ast.stmt_a[sid], 0);
    cg_emit_jz(cg, l_end);
    cg_sk_push(cg, 4, cg.loop_cond_lbl, cg.loop_end_lbl);
    cg_sk_push(cg, 2, l_end, 0);
    cg_sk_push(cg, 3, l_cond, 0);
    cg.loop_cond_lbl = l_cond;
    cg.loop_end_lbl = l_end;
    if (bd >= 0) {
        cg_sk_push(cg, 1, bd, 0);
    }
}

void cg_emit_for(struct Codegen* cg, int sid) {
    let ast = cg.ast;
    let init_s = (int)ast.stmt_a[sid];
    let cond_e = (int)ast.stmt_b[sid];
    let step_s = (int)ast.stmt_c[sid];
    let body_s = (int)ast.stmt_d[sid];
    if (init_s >= 0) {
        cg_emit_simple_stmt(cg, init_s);
    }
    let l_cond = cg_fresh_label(cg);
    let l_step = cg_fresh_label(cg);
    let l_end = cg_fresh_label(cg);
    cg_emit_label_def(cg, l_cond);
    if (cond_e >= 0) {
        cg_emit_expr(cg, cond_e, 0);
        cg_emit_jz(cg, l_end);
    }
    cg_sk_push(cg, 4, cg.loop_cond_lbl, cg.loop_end_lbl);
    cg_sk_push(cg, 2, l_end, 0);
    cg_sk_push(cg, 3, l_cond, 0);
    if (step_s >= 0) {
        cg_sk_push(cg, 1, step_s, 0);
    }
    cg_sk_push(cg, 2, l_step, 0);
    cg.loop_cond_lbl = l_step;
    cg.loop_end_lbl = l_end;
    if (body_s >= 0) {
        cg_sk_push(cg, 1, body_s, 0);
    }
}

int cg_emit_switch_cases(struct Codegen* cg, int body) {
    let ast = cg.ast;
    let cur = body;
    let l_def = -1;
    let steps = 0;
    while (steps < limit_stmts()) {
        steps = steps + 1;
        if (cur < 0) { return l_def; }
        if ((int)ast.stmt_kind[cur] == 13) {
            let lc = cg_fresh_label(cg);
            ast.stmt_c[cur] = (u64)lc;
            if ((int)ast.stmt_b[cur] != 0) {
                l_def = lc;
            } else {
                cg_emit_expr(cg, (int)ast.stmt_a[cur], 0);
                out_text(cg.out, "  pop rax\n  cmp r11, rax\n  je .L");
                out_decimal(cg.out, lc);
                out_text(cg.out, "\n");
                cg.stack_depth = cg.stack_depth - 1;
            }
        }
        cur = (int)ast.stmt_next[cur];
    }
    fail_steps("cg switch cases", limit_stmts());
    return l_def;
}

void cg_emit_switch(struct Codegen* cg, int sid) {
    let ast = cg.ast;
    let body = (int)ast.stmt_b[sid];
    cg_emit_expr(cg, (int)ast.stmt_a[sid], 0);
    out_text(cg.out, "  pop r11\n");
    cg.stack_depth = cg.stack_depth - 1;
    let l_end = cg_fresh_label(cg);
    let l_def = cg_emit_switch_cases(cg, body);
    if (l_def >= 0) {
        cg_emit_jmp(cg, l_def);
    } else {
        cg_emit_jmp(cg, l_end);
    }
    cg_sk_push(cg, 4, cg.loop_cond_lbl, cg.loop_end_lbl);
    cg_sk_push(cg, 2, l_end, 0);
    cg.loop_end_lbl = l_end;
    if (body >= 0) {
        cg_sk_push(cg, 1, body, 0);
    }
}

void cg_emit_stmt_cf(struct Codegen* cg, int sid, int k) {
    let ast = cg.ast;
    if (k == 4) {
        cg_emit_if(cg, sid);
        return;
    }
    if (k == 5) {
        cg_emit_while(cg, sid);
        return;
    }
    if (k == 6) {
        let ex = (int)ast.stmt_a[sid];
        if (ex >= 0) {
            cg_emit_expr(cg, ex, 0);
            out_text(cg.out, "  pop rax\n");
            cg.stack_depth = cg.stack_depth - 1;
        } else {
            out_text(cg.out, "  mov rax, 0\n");
        }
        cg_emit_jmp(cg, cg.return_label);
        return;
    }
    if (k == 9) { cg_emit_jmp(cg, cg.loop_end_lbl); return; }
    if (k == 10) { cg_emit_jmp(cg, cg.loop_cond_lbl); return; }
    if (k == 11) { cg_emit_for(cg, sid); return; }
    if (k == 12) { cg_emit_switch(cg, sid); return; }
    if (k == 13) { cg_emit_label_def(cg, (int)ast.stmt_c[sid]); return; }
    let bd = (int)ast.stmt_a[sid];
    if (bd >= 0) {
        cg_sk_push(cg, 1, bd, 0);
    }
}

void cg_emit_one_stmt(struct Codegen* cg, int sid) {
    let k = (int)cg.ast.stmt_kind[sid];
    if (k == 1 || k == 3 || k == 7) {
        cg_emit_simple_stmt(cg, sid);
        return;
    }
    if (k == 2) {
        return;
    }
    cg_emit_stmt_cf(cg, sid, k);
}

void cg_spill_params(struct Codegen* cg, int fid) {
    let ast = cg.ast;
    let pstart = (int)ast.fn_param_start[fid];
    let plen = (int)ast.fn_param_len[fid];
    let regc = abi_reg_count(cg.target);
    let shadow = abi_shadow(cg.target);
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
            out_text(cg.out, "  mov rax, ");
            out_text(cg.out, abi_reg_name(cg.target, i));
            out_text(cg.out, "\n");
        } else {
            let soff = 16 + shadow + (i - regc) * 8;
            out_text(cg.out, "  mov rax, QWORD PTR [rbp+");
            out_decimal(cg.out, soff);
            out_text(cg.out, "]\n");
        }
        cg_emit_local_store(cg, lid);
        i = i + 1;
    }
    fail_steps("cg spill params", limit_params());
}

void cg_dispatch_item(struct Codegen* cg, int kind, int a, int b) {
    if (kind == 4) {
        cg.loop_cond_lbl = a;
        cg.loop_end_lbl = b;
        return;
    }
    if (kind == 2) {
        cg_emit_label_def(cg, a);
        return;
    }
    if (kind == 3) {
        cg_emit_jmp(cg, a);
        return;
    }
    let nxt = (int)cg.ast.stmt_next[a];
    if (nxt >= 0) {
        cg_sk_push(cg, 1, nxt, 0);
    }
    cg_emit_one_stmt(cg, a);
}

void cg_emit_fn_body(struct Codegen* cg, int fid) {
    let ast = cg.ast;
    cg.sk_len = 0;
    cg.stack_depth = 0;
    let first = (int)ast.fn_body_first[fid];
    if (first >= 0) {
        cg_sk_push(cg, 1, first, 0);
    }
    let steps = 0;
    while (steps < limit_stmts()) {
        steps = steps + 1;
        if (cg.sk_len == 0) {
            return;
        }
        cg.sk_len = cg.sk_len - 1;
        let kind = (int)cg.sk_kind[cg.sk_len];
        let a = (int)cg.sk_a[cg.sk_len];
        let b = (int)cg.sk_b[cg.sk_len];
        cg_dispatch_item(cg, kind, a, b);
    }
    fail_steps("cg fn body", limit_stmts());
}

void cg_emit_isr_prologue(struct Codegen* cg, int frame) {
    out_text(cg.out, "  push rax\n  push rcx\n  push rdx\n  push rbx\n  push rbp\n");
    out_text(cg.out, "  push rsi\n  push rdi\n  push r8\n  push r9\n  push r10\n");
    out_text(cg.out, "  push r11\n  push r12\n  push r13\n  push r14\n  push r15\n");
    out_text(cg.out, "  mov rbp, rsp\n");
    if (frame != 0) {
        out_text(cg.out, "  sub rsp, ");
        out_decimal(cg.out, frame);
        out_text(cg.out, "\n");
    }
}

void cg_emit_isr_epilogue(struct Codegen* cg) {
    out_text(cg.out, "  mov rsp, rbp\n");
    out_text(cg.out, "  pop r15\n  pop r14\n  pop r13\n  pop r12\n  pop r11\n");
    out_text(cg.out, "  pop r10\n  pop r9\n  pop r8\n  pop rdi\n  pop rsi\n");
    out_text(cg.out, "  pop rbp\n  pop rbx\n  pop rdx\n  pop rcx\n  pop rax\n  iretq\n\n");
}

void cg_emit_fn(struct Codegen* cg, int fid) {
    let ast = cg.ast;
    let ff = (int)ast.fn_file[fid];
    let fs = (int)ast.fn_start[fid];
    let fe = (int)ast.fn_end[fid];
    let frame = (int)ast.fn_frame_size[fid];
    let is_isr = (int)ast.fn_is_interrupt[fid];
    cg.return_label = cg_fresh_label(cg);
    out_text(cg.out, ".globl ");
    cg_emit_span(cg, ff, fs, fe);
    out_text(cg.out, "\n");
    cg_emit_span(cg, ff, fs, fe);
    out_text(cg.out, ":\n");
    if (is_isr != 0) {
        cg_emit_isr_prologue(cg, frame);
    } else {
        out_text(cg.out, "  push rbp\n  mov rbp, rsp\n");
        if (frame != 0) {
            out_text(cg.out, "  sub rsp, ");
            out_decimal(cg.out, frame);
            out_text(cg.out, "\n");
        }
        cg_spill_params(cg, fid);
    }
    cg_emit_fn_body(cg, fid);
    out_text(cg.out, "  mov rax, 0\n");
    cg_emit_label_def(cg, cg.return_label);
    if (is_isr != 0) {
        cg_emit_isr_epilogue(cg);
    } else {
        out_text(cg.out, "  leave\n  ret\n\n");
    }
}

void cg_emit_bss(struct Codegen* cg) {
    let ast = cg.ast;
    if (ast.global_len == 0) {
        return;
    }
    out_text(cg.out, ".bss\n");
    let i = 0;
    let steps = 0;
    while (steps < limit_globals()) {
        steps = steps + 1;
        if (i >= ast.global_len) {
            return;
        }
        let gty = (int)ast.global_type[i];
        let al = ast_type_align(ast, gty);
        if ((int)ast.global_align[i] > al) {
            al = (int)ast.global_align[i];
        }
        out_text(cg.out, ".balign ");
        out_decimal(cg.out, al);
        out_text(cg.out, "\n.globl ");
        cg_emit_span(cg, (int)ast.global_file[i], (int)ast.global_start[i], (int)ast.global_end[i]);
        out_text(cg.out, "\n");
        cg_emit_span(cg, (int)ast.global_file[i], (int)ast.global_start[i], (int)ast.global_end[i]);
        out_text(cg.out, ":\n  .zero ");
        out_decimal(cg.out, ast_type_size(ast, gty) * (int)ast.global_count[i]);
        out_text(cg.out, "\n");
        i = i + 1;
    }
    fail_steps("cg emit bss", limit_globals());
}

void cg_emit_all(struct Codegen* cg) {
    out_text(cg.out, ".intel_syntax noprefix\n.text\n");
    let ast = cg.ast;
    let i = 0;
    let steps = 0;
    while (steps < limit_functions()) {
        steps = steps + 1;
        if (i >= ast.fn_len) {
            cg_emit_rodata(cg);
            cg_emit_bss(cg);
            if (cg.target != 2) {
                out_text(cg.out, ".section .note.GNU-stack,\"\",@progbits\n");
            }
            return;
        }
        if ((int)ast.fn_is_extern[i] == 0) {
            cg_emit_fn(cg, i);
        }
        i = i + 1;
    }
    fail_steps("cg emit all", limit_functions());
}
