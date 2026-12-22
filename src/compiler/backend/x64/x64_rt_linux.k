int x_rt_exit_num(struct X64* x) {
    if (x.target == 8) { return 60; }
    return 231;
}

void x_rt_linux_start(struct X64* x) {
    x.entry_off = x.code_len;
    x_u8(x, 72); x_u8(x, 139); x_u8(x, 4); x_u8(x, 36);
    x_mov_rip_store(x, 0, 0);
    x_u8(x, 72); x_u8(x, 141); x_u8(x, 68); x_u8(x, 36); x_u8(x, 8);
    x_mov_rip_store(x, 8, 0);
    x_u8(x, 72); x_u8(x, 131); x_u8(x, 228); x_u8(x, 240);
    x_call_rel(x, 2, x.main_fn);
    x_mov_rr(x, 7, 0);
    x_mov_ri32(x, 0, x_rt_exit_num(x));
    x_syscall(x);
}

void x_rt_linux_simple(struct X64* x) {
    x.rt_pos[0] = (u64)x.code_len;
    x_mov_rr(x, 6, 7);
    x_u8(x, 49); x_u8(x, 255);
    x_mov_ri32(x, 2, 3);
    x_mov_ri32(x, 10, 34);
    x_mov_ri64(x, 8, -1);
    x_u8(x, 77); x_u8(x, 49); x_u8(x, 201);
    x_mov_ri32(x, 0, 9);
    x_syscall(x);
    x_u8(x, 195);

    x.rt_pos[1] = (u64)x.code_len;
    x_mov_rip_load(x, 0, 0);
    x_u8(x, 195);

    x.rt_pos[5] = (u64)x.code_len;
    x_mov_ri32(x, 0, 1);
    x_syscall(x);
    x_u8(x, 195);

    x.rt_pos[6] = (u64)x.code_len;
    x_mov_ri32(x, 0, x_rt_exit_num(x));
    x_syscall(x);

    x.rt_pos[7] = (u64)x.code_len;
    x_mov_rr(x, 2, 6);
    x_mov_rr(x, 6, 7);
    x_mov_ri32(x, 7, 2);
    x_mov_ri32(x, 0, 1);
    x_syscall(x);
    x_mov_ri32(x, 7, 101);
    x_mov_ri32(x, 0, x_rt_exit_num(x));
    x_syscall(x);
}

void x_rt_linux_argv(struct X64* x) {
    x.rt_pos[2] = (u64)x.code_len;
    let l_fail = x_fresh_label(x);
    let l_loop = x_fresh_label(x);
    let l_done = x_fresh_label(x);
    x_mov_rip_load(x, 0, 0);
    x_alu_rr(x, 57, 7, 0);
    x_u8(x, 15); x_u8(x, 131); x_add_fix(x, x.code_len, 1, l_fail); x_u32(x, 0);
    x_mov_rip_load(x, 8, 8);
    x_u8(x, 77); x_u8(x, 139); x_u8(x, 4); x_u8(x, 248);
    x_u8(x, 49); x_u8(x, 201);
    x_mark_label(x, l_loop);
    x_u8(x, 65); x_u8(x, 138); x_u8(x, 4); x_u8(x, 8);
    x_u8(x, 132); x_u8(x, 192);
    x_je_label(x, l_done);
    x_alu_rr(x, 57, 1, 2);
    x_u8(x, 15); x_u8(x, 131); x_add_fix(x, x.code_len, 1, l_fail); x_u32(x, 0);
    x_u8(x, 136); x_u8(x, 4); x_u8(x, 14);
    x_add_ri32(x, 1, 1);
    x_jmp_label(x, l_loop);
    x_mark_label(x, l_done);
    x_mov_rr(x, 0, 1);
    x_u8(x, 195);
    x_mark_label(x, l_fail);
    x_mov_ri64(x, 0, -1);
    x_u8(x, 195);
}

void x_rt_linux_copy_path(struct X64* x) {
    let l_loop = x_fresh_label(x);
    let l_done = x_fresh_label(x);
    x_lea_rbp(x, 8, -4096);
    x_u8(x, 49); x_u8(x, 201);
    x_mark_label(x, l_loop);
    x_alu_rr(x, 57, 1, 6);
    x_u8(x, 15); x_u8(x, 131); x_add_fix(x, x.code_len, 1, l_done); x_u32(x, 0);
    x_u8(x, 138); x_u8(x, 4); x_u8(x, 15);
    x_u8(x, 65); x_u8(x, 136); x_u8(x, 4); x_u8(x, 8);
    x_add_ri32(x, 1, 1);
    x_jmp_label(x, l_loop);
    x_mark_label(x, l_done);
    x_u8(x, 65); x_u8(x, 198); x_u8(x, 4); x_u8(x, 8); x_u8(x, 0);
}

void x_rt_linux_read_file(struct X64* x) {
    x.rt_pos[3] = (u64)x.code_len;
    let l_ret = x_fresh_label(x);
    let l_loop = x_fresh_label(x);
    let l_close = x_fresh_label(x);
    x_prologue(x, 4128);
    x_mov_rr(x, 0, 2); x_mov_rbp_store(x, 8, -4104);
    x_mov_rr(x, 0, 1); x_mov_rbp_store(x, 8, -4112);
    x_rt_linux_copy_path(x);
    if (x.target == 8) {
        x_lea_rbp(x, 7, -4096);
        x_u8(x, 49); x_u8(x, 246);
        x_mov_ri32(x, 0, 2);
    } else {
        x_mov_ri64(x, 7, -100);
        x_lea_rbp(x, 6, -4096);
        x_u8(x, 49); x_u8(x, 210);
        x_mov_ri32(x, 0, 257);
    }
    x_syscall(x);
    x_u8(x, 72); x_u8(x, 133); x_u8(x, 192);
    x_u8(x, 15); x_u8(x, 136); x_add_fix(x, x.code_len, 1, l_ret); x_u32(x, 0);
    x_mov_rbp_store(x, 8, -4120);
    x_mov_ri32(x, 0, 0); x_mov_rbp_store(x, 8, -4128);
    x_mark_label(x, l_loop);
    x_mov_rbp_load(x, 8, false, -4112);
    x_mov_rr(x, 2, 0);
    x_mov_rbp_load(x, 8, false, -4128);
    x_alu_rr(x, 41, 2, 0);
    x_u8(x, 72); x_u8(x, 133); x_u8(x, 210);
    x_u8(x, 15); x_u8(x, 142); x_add_fix(x, x.code_len, 1, l_close); x_u32(x, 0);
    x_mov_rr(x, 6, 0);
    x_mov_rbp_load(x, 8, false, -4104);
    x_alu_rr(x, 1, 6, 0);
    x_mov_rbp_load(x, 8, false, -4120);
    x_mov_rr(x, 7, 0);
    x_mov_ri32(x, 0, 0);
    x_syscall(x);
    x_u8(x, 72); x_u8(x, 133); x_u8(x, 192);
    x_u8(x, 15); x_u8(x, 142); x_add_fix(x, x.code_len, 1, l_close); x_u32(x, 0);
    x_mov_rr(x, 6, 0);
    x_mov_rbp_load(x, 8, false, -4128);
    x_alu_rr(x, 1, 0, 6);
    x_mov_rbp_store(x, 8, -4128);
    x_jmp_label(x, l_loop);
    x_mark_label(x, l_close);
    x_mov_rbp_load(x, 8, false, -4120);
    x_mov_rr(x, 7, 0);
    x_mov_ri32(x, 0, 3);
    x_syscall(x);
    x_mov_rbp_load(x, 8, false, -4128);
    x_mark_label(x, l_ret);
    x_epilogue(x);
}

void x_rt_linux_write_file(struct X64* x) {
    x.rt_pos[4] = (u64)x.code_len;
    let l_ret = x_fresh_label(x);
    let l_loop = x_fresh_label(x);
    let l_close = x_fresh_label(x);
    x_prologue(x, 4128);
    x_mov_rr(x, 0, 2); x_mov_rbp_store(x, 8, -4104);
    x_mov_rr(x, 0, 1); x_mov_rbp_store(x, 8, -4112);
    x_rt_linux_copy_path(x);
    if (x.target == 8) {
        x_lea_rbp(x, 7, -4096);
        x_mov_ri32(x, 6, 577);
        x_mov_ri32(x, 0, 2);
    } else {
        x_mov_ri64(x, 7, -100);
        x_lea_rbp(x, 6, -4096);
        x_mov_ri32(x, 2, 577);
        x_mov_ri32(x, 10, 493);
        x_mov_ri32(x, 0, 257);
    }
    x_syscall(x);
    x_u8(x, 72); x_u8(x, 133); x_u8(x, 192);
    x_u8(x, 15); x_u8(x, 136); x_add_fix(x, x.code_len, 1, l_ret); x_u32(x, 0);
    x_mov_rbp_store(x, 8, -4120);
    x_mov_ri32(x, 0, 0); x_mov_rbp_store(x, 8, -4128);
    x_mark_label(x, l_loop);
    x_mov_rbp_load(x, 8, false, -4112);
    x_mov_rr(x, 2, 0);
    x_mov_rbp_load(x, 8, false, -4128);
    x_alu_rr(x, 41, 2, 0);
    x_u8(x, 72); x_u8(x, 133); x_u8(x, 210);
    x_u8(x, 15); x_u8(x, 142); x_add_fix(x, x.code_len, 1, l_close); x_u32(x, 0);
    x_mov_rr(x, 6, 0);
    x_mov_rbp_load(x, 8, false, -4104);
    x_alu_rr(x, 1, 6, 0);
    x_mov_rbp_load(x, 8, false, -4120);
    x_mov_rr(x, 7, 0);
    x_mov_ri32(x, 0, 1);
    x_syscall(x);
    x_u8(x, 72); x_u8(x, 133); x_u8(x, 192);
    x_u8(x, 15); x_u8(x, 142); x_add_fix(x, x.code_len, 1, l_close); x_u32(x, 0);
    x_mov_rr(x, 6, 0);
    x_mov_rbp_load(x, 8, false, -4128);
    x_alu_rr(x, 1, 0, 6);
    x_mov_rbp_store(x, 8, -4128);
    x_jmp_label(x, l_loop);
    x_mark_label(x, l_close);
    x_mov_rbp_load(x, 8, false, -4120);
    x_mov_rr(x, 7, 0);
    x_mov_ri32(x, 0, 3);
    x_syscall(x);
    x_mov_ri32(x, 0, 0);
    x_mark_label(x, l_ret);
    x_epilogue(x);
}

void x_rt_linux_dl(struct X64* x) {
    x.rt_pos[8] = (u64)x.code_len;
    x_mov_ri32(x, 0, 0);
    x_u8(x, 195);
    x.rt_pos[9] = (u64)x.code_len;
    x_mov_ri32(x, 0, 0);
    x_u8(x, 195);
    x.rt_pos[10] = (u64)x.code_len;
    x_mov_rr(x, 0, 7);
    x_mov_rr(x, 7, 6);
    x_mov_rr(x, 6, 2);
    x_mov_rr(x, 2, 1);
    x_mov_rr(x, 10, 8);
    x_mov_rr(x, 8, 9);
    x_mov_ri32(x, 9, 0);
    x_syscall(x);
    x_u8(x, 195);
}

void x_emit_linux_runtime(struct X64* x) {
    x_rt_linux_start(x);
    x_rt_linux_simple(x);
    x_rt_linux_argv(x);
    x_rt_linux_read_file(x);
    x_rt_linux_write_file(x);
    x_rt_linux_dl(x);
}
