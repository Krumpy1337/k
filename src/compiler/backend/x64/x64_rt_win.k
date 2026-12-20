void x_rt_win_entry_and_simple(struct X64* x) {
    x.entry_off = x.code_len;
    x_sub_ri32(x, 4, 40);
    x_call_iat(x, 0);
    x_mov_rip_store(x, 0, 0);
    x_call_rel(x, 2, x.main_fn);
    x_mov_rr(x, 1, 0);
    x_call_iat(x, 8);

    x.rt_pos[0] = (u64)x.code_len;
    x_sub_ri32(x, 4, 40);
    x_mov_rr(x, 2, 1);
    x_u8(x, 49); x_u8(x, 201);
    x_mov_ri32(x, 8, 12288);
    x_mov_ri32(x, 9, 4);
    x_call_iat(x, 7);
    x_add_ri32(x, 4, 40);
    x_u8(x, 195);

    x.rt_pos[6] = (u64)x.code_len;
    x_sub_ri32(x, 4, 40);
    x_call_iat(x, 8);

    x.rt_pos[10] = (u64)x.code_len;
    x_mov_ri64(x, 0, -1);
    x_u8(x, 195);

    x.rt_pos[7] = (u64)x.code_len;
    x_sub_ri32(x, 4, 40);
    x_mov_rr(x, 8, 2);
    x_mov_rr(x, 2, 1);
    x_mov_ri32(x, 1, 2);
    x_call_rel(x, 4, 5);
    x_mov_ri32(x, 1, 101);
    x_call_iat(x, 8);
}

void x_rt_win_write(struct X64* x) {
    x.rt_pos[5] = (u64)x.code_len;
    let l_std = x_fresh_label(x);
    let l_fail = x_fresh_label(x);
    x_prologue(x, 80);
    x_mov_rr(x, 0, 2); x_mov_rbp_store(x, 8, -8);
    x_mov_rr(x, 0, 8); x_mov_rbp_store(x, 8, -16);
    x_mov_ri32(x, 0, 0); x_mov_rbp_store(x, 8, -24);
    x_mov_ri32(x, 0, -11);
    x_u8(x, 72); x_u8(x, 131); x_u8(x, 249); x_u8(x, 2);
    x_u8(x, 15); x_u8(x, 133); x_add_fix(x, x.code_len, 1, l_std); x_u32(x, 0);
    x_mov_ri32(x, 0, -12);
    x_mark_label(x, l_std);
    x_mov_rr(x, 1, 0);
    x_call_iat(x, 1);
    x_mov_rr(x, 1, 0);
    x_mov_rbp_load(x, 8, false, -8);
    x_mov_rr(x, 2, 0);
    x_mov_rbp_load(x, 8, false, -16);
    x_mov_rr(x, 8, 0);
    x_lea_rbp(x, 9, -24);
    x_mov_ri32(x, 0, 0);
    x_store_rsp(x, 32, 0);
    x_call_iat(x, 2);
    x_u8(x, 133); x_u8(x, 192);
    x_je_label(x, l_fail);
    x_mov_rbp_load(x, 4, false, -24);
    x_epilogue(x);
    x_mark_label(x, l_fail);
    x_mov_ri64(x, 0, -1);
    x_epilogue(x);
}

void x_rt_win_cmd_skip_ws(struct X64* x, int l_ws) {
    let l_step = x_fresh_label(x);
    let l_done = x_fresh_label(x);
    x_mark_label(x, l_ws);
    x_u8(x, 65); x_u8(x, 138); x_u8(x, 2);
    x_u8(x, 60); x_u8(x, 32);
    x_je_label(x, l_step);
    x_u8(x, 60); x_u8(x, 9);
    x_jne_label(x, l_done);
    x_mark_label(x, l_step);
    x_add_ri32(x, 10, 1);
    x_jmp_label(x, l_ws);
    x_mark_label(x, l_done);
}

void x_rt_win_argc(struct X64* x) {
    x.rt_pos[1] = (u64)x.code_len;
    let l_outer = x_fresh_label(x);
    let l_ws = x_fresh_label(x);
    let l_tok = x_fresh_label(x);
    let l_q = x_fresh_label(x);
    let l_adv = x_fresh_label(x);
    let l_done = x_fresh_label(x);
    x_mov_rip_load(x, 10, 0);
    x_u8(x, 49); x_u8(x, 201);
    x_mark_label(x, l_outer);
    x_rt_win_cmd_skip_ws(x, l_ws);
    x_u8(x, 65); x_u8(x, 138); x_u8(x, 2);
    x_u8(x, 132); x_u8(x, 192);
    x_je_label(x, l_done);
    x_add_ri32(x, 1, 1);
    x_u8(x, 77); x_u8(x, 49); x_u8(x, 219);
    x_mark_label(x, l_tok);
    x_u8(x, 65); x_u8(x, 138); x_u8(x, 2);
    x_u8(x, 132); x_u8(x, 192);
    x_je_label(x, l_done);
    x_u8(x, 60); x_u8(x, 34);
    x_je_label(x, l_q);
    x_u8(x, 77); x_u8(x, 133); x_u8(x, 219);
    x_jne_label(x, l_adv);
    x_u8(x, 60); x_u8(x, 32);
    x_je_label(x, l_outer);
    x_u8(x, 60); x_u8(x, 9);
    x_je_label(x, l_outer);
    x_mark_label(x, l_adv);
    x_add_ri32(x, 10, 1);
    x_jmp_label(x, l_tok);
    x_mark_label(x, l_q);
    x_u8(x, 73); x_u8(x, 131); x_u8(x, 243); x_u8(x, 1);
    x_add_ri32(x, 10, 1);
    x_jmp_label(x, l_tok);
    x_mark_label(x, l_done);
    x_mov_rr(x, 0, 1);
    x_u8(x, 195);
}

void x_rt_win_argv_store(struct X64* x, int l_fail, int l_adv) {
    x_mov_rbp_load(x, 8, false, -8);
    x_alu_rr(x, 57, 9, 0);
    x_jne_label(x, l_adv);
    x_mov_rbp_load(x, 8, false, -32);
    x_mov_rr(x, 1, 0);
    x_mov_rbp_load(x, 8, false, -24);
    x_alu_rr(x, 57, 1, 0);
    x_u8(x, 15); x_u8(x, 131); x_add_fix(x, x.code_len, 1, l_fail); x_u32(x, 0);
    x_mov_rbp_load(x, 8, false, -16);
    x_mov_rr(x, 2, 0);
    x_u8(x, 65); x_u8(x, 138); x_u8(x, 2);
    x_u8(x, 136); x_u8(x, 4); x_u8(x, 10);
    x_add_ri32(x, 1, 1);
    x_mov_rr(x, 0, 1);
    x_mov_rbp_store(x, 8, -32);
}

void x_rt_win_argv_body(struct X64* x, int l_fail, int l_ret) {
    let l_outer = x_fresh_label(x);
    let l_ws = x_fresh_label(x);
    let l_tok = x_fresh_label(x);
    let l_q = x_fresh_label(x);
    let l_store = x_fresh_label(x);
    let l_adv = x_fresh_label(x);
    let l_next = x_fresh_label(x);
    x_mov_rip_load(x, 10, 0);
    x_mov_ri32(x, 9, 0);
    x_mark_label(x, l_outer);
    x_rt_win_cmd_skip_ws(x, l_ws);
    x_u8(x, 65); x_u8(x, 138); x_u8(x, 2);
    x_u8(x, 132); x_u8(x, 192);
    x_je_label(x, l_fail);
    x_u8(x, 77); x_u8(x, 49); x_u8(x, 219);
    x_mov_ri32(x, 0, 0);
    x_mov_rbp_store(x, 8, -32);
    x_mark_label(x, l_tok);
    x_u8(x, 65); x_u8(x, 138); x_u8(x, 2);
    x_u8(x, 132); x_u8(x, 192);
    x_je_label(x, l_next);
    x_u8(x, 60); x_u8(x, 34);
    x_je_label(x, l_q);
    x_u8(x, 77); x_u8(x, 133); x_u8(x, 219);
    x_jne_label(x, l_store);
    x_u8(x, 60); x_u8(x, 32);
    x_je_label(x, l_next);
    x_u8(x, 60); x_u8(x, 9);
    x_je_label(x, l_next);
    x_mark_label(x, l_store);
    x_rt_win_argv_store(x, l_fail, l_adv);
    x_mark_label(x, l_adv);
    x_add_ri32(x, 10, 1);
    x_jmp_label(x, l_tok);
    x_mark_label(x, l_q);
    x_u8(x, 73); x_u8(x, 131); x_u8(x, 243); x_u8(x, 1);
    x_add_ri32(x, 10, 1);
    x_jmp_label(x, l_tok);
    x_mark_label(x, l_next);
    x_mov_rbp_load(x, 8, false, -8);
    x_alu_rr(x, 57, 9, 0);
    x_je_label(x, l_ret);
    x_add_ri32(x, 9, 1);
    x_jmp_label(x, l_outer);
}

void x_rt_win_argv(struct X64* x) {
    x.rt_pos[2] = (u64)x.code_len;
    let l_fail = x_fresh_label(x);
    let l_ret = x_fresh_label(x);
    x_prologue(x, 48);
    x_mov_rbp_store(x, 8, -8);
    x_mov_rr(x, 0, 1); x_mov_rbp_store(x, 8, -8);
    x_mov_rr(x, 0, 2); x_mov_rbp_store(x, 8, -16);
    x_mov_rr(x, 0, 8); x_mov_rbp_store(x, 8, -24);
    x_rt_win_argv_body(x, l_fail, l_ret);
    x_mark_label(x, l_ret);
    x_mov_rbp_load(x, 8, false, -32);
    x_epilogue(x);
    x_mark_label(x, l_fail);
    x_mov_ri64(x, 0, -1);
    x_epilogue(x);
}

void x_rt_win_copy_path(struct X64* x) {
    let l_loop = x_fresh_label(x);
    let l_done = x_fresh_label(x);
    x_lea_rbp(x, 10, -320);
    x_u8(x, 77); x_u8(x, 49); x_u8(x, 219);
    x_mark_label(x, l_loop);
    x_alu_rr(x, 57, 11, 2);
    x_u8(x, 15); x_u8(x, 131); x_add_fix(x, x.code_len, 1, l_done); x_u32(x, 0);
    x_u8(x, 66); x_u8(x, 138); x_u8(x, 4); x_u8(x, 25);
    x_u8(x, 67); x_u8(x, 136); x_u8(x, 4); x_u8(x, 26);
    x_add_ri32(x, 11, 1);
    x_jmp_label(x, l_loop);
    x_mark_label(x, l_done);
    x_u8(x, 67); x_u8(x, 198); x_u8(x, 4); x_u8(x, 26); x_u8(x, 0);
}

void x_rt_win_read_file(struct X64* x) {
    x.rt_pos[3] = (u64)x.code_len;
    let l_fail = x_fresh_label(x);
    let l_loop = x_fresh_label(x);
    let l_close = x_fresh_label(x);
    x_prologue(x, 432);
    x_mov_rr(x, 0, 8); x_mov_rbp_store(x, 8, -328);
    x_mov_rr(x, 0, 9); x_mov_rbp_store(x, 8, -336);
    x_rt_win_copy_path(x);
    x_lea_rbp(x, 1, -320);
    x_mov_ri32(x, 2, -2147483648);
    x_mov_ri32(x, 8, 1);
    x_u8(x, 77); x_u8(x, 49); x_u8(x, 201);
    x_mov_ri32(x, 0, 3); x_store_rsp(x, 32, 0);
    x_mov_ri32(x, 0, 128); x_store_rsp(x, 40, 0);
    x_mov_ri32(x, 0, 0); x_store_rsp(x, 48, 0);
    x_call_iat(x, 4);
    x_u8(x, 72); x_u8(x, 131); x_u8(x, 248); x_u8(x, 255);
    x_je_label(x, l_fail);
    x_mov_rbp_store(x, 8, -344);
    x_mov_ri32(x, 0, 0); x_mov_rbp_store(x, 8, -352);
    x_mark_label(x, l_loop);
    x_mov_rbp_load(x, 8, false, -336);
    x_mov_rr(x, 8, 0);
    x_mov_rbp_load(x, 8, false, -352);
    x_alu_rr(x, 41, 8, 0);
    x_u8(x, 77); x_u8(x, 133); x_u8(x, 192);
    x_u8(x, 15); x_u8(x, 142); x_add_fix(x, x.code_len, 1, l_close); x_u32(x, 0);
    x_mov_rr(x, 2, 0);
    x_mov_rbp_load(x, 8, false, -328);
    x_alu_rr(x, 1, 2, 0);
    x_mov_rbp_load(x, 8, false, -344);
    x_mov_rr(x, 1, 0);
    x_lea_rbp(x, 9, -360);
    x_mov_ri32(x, 0, 0); x_store_rsp(x, 32, 0);
    x_call_iat(x, 3);
    x_u8(x, 133); x_u8(x, 192);
    x_je_label(x, l_close);
    x_mov_rbp_load(x, 4, false, -360);
    x_u8(x, 133); x_u8(x, 192);
    x_je_label(x, l_close);
    x_mov_rr(x, 2, 0);
    x_mov_rbp_load(x, 8, false, -352);
    x_alu_rr(x, 1, 0, 2);
    x_mov_rbp_store(x, 8, -352);
    x_jmp_label(x, l_loop);
    x_mark_label(x, l_close);
    x_mov_rbp_load(x, 8, false, -344);
    x_mov_rr(x, 1, 0);
    x_call_iat(x, 6);
    x_mov_rbp_load(x, 8, false, -352);
    x_epilogue(x);
    x_mark_label(x, l_fail);
    x_mov_ri64(x, 0, -2);
    x_epilogue(x);
}

void x_rt_win_write_file(struct X64* x) {
    x.rt_pos[4] = (u64)x.code_len;
    let l_fail = x_fresh_label(x);
    let l_loop = x_fresh_label(x);
    let l_close = x_fresh_label(x);
    x_prologue(x, 432);
    x_mov_rr(x, 0, 8); x_mov_rbp_store(x, 8, -328);
    x_mov_rr(x, 0, 9); x_mov_rbp_store(x, 8, -336);
    x_rt_win_copy_path(x);
    x_lea_rbp(x, 1, -320);
    x_mov_ri32(x, 2, 1073741824);
    x_u8(x, 77); x_u8(x, 49); x_u8(x, 192);
    x_u8(x, 77); x_u8(x, 49); x_u8(x, 201);
    x_mov_ri32(x, 0, 2); x_store_rsp(x, 32, 0);
    x_mov_ri32(x, 0, 128); x_store_rsp(x, 40, 0);
    x_mov_ri32(x, 0, 0); x_store_rsp(x, 48, 0);
    x_call_iat(x, 4);
    x_u8(x, 72); x_u8(x, 131); x_u8(x, 248); x_u8(x, 255);
    x_je_label(x, l_fail);
    x_mov_rbp_store(x, 8, -344);
    x_mov_ri32(x, 0, 0); x_mov_rbp_store(x, 8, -352);
    x_mark_label(x, l_loop);
    x_mov_rbp_load(x, 8, false, -336);
    x_mov_rr(x, 8, 0);
    x_mov_rbp_load(x, 8, false, -352);
    x_alu_rr(x, 41, 8, 0);
    x_u8(x, 77); x_u8(x, 133); x_u8(x, 192);
    x_u8(x, 15); x_u8(x, 142); x_add_fix(x, x.code_len, 1, l_close); x_u32(x, 0);
    x_mov_rr(x, 2, 0);
    x_mov_rbp_load(x, 8, false, -328);
    x_alu_rr(x, 1, 2, 0);
    x_mov_rbp_load(x, 8, false, -344);
    x_mov_rr(x, 1, 0);
    x_lea_rbp(x, 9, -360);
    x_mov_ri32(x, 0, 0); x_store_rsp(x, 32, 0);
    x_call_iat(x, 2);
    x_u8(x, 133); x_u8(x, 192);
    x_je_label(x, l_close);
    x_mov_rbp_load(x, 4, false, -360);
    x_u8(x, 133); x_u8(x, 192);
    x_je_label(x, l_close);
    x_mov_rr(x, 2, 0);
    x_mov_rbp_load(x, 8, false, -352);
    x_alu_rr(x, 1, 0, 2);
    x_mov_rbp_store(x, 8, -352);
    x_jmp_label(x, l_loop);
    x_mark_label(x, l_close);
    x_mov_rbp_load(x, 8, false, -344);
    x_mov_rr(x, 1, 0);
    x_call_iat(x, 6);
    x_mov_ri32(x, 0, 0);
    x_epilogue(x);
    x_mark_label(x, l_fail);
    x_mov_ri64(x, 0, -2);
    x_epilogue(x);
}

void x_rt_win_dl(struct X64* x) {
    x.rt_pos[8] = (u64)x.code_len;
    x_prologue(x, 32);
    x_call_iat(x, 9);
    x_epilogue(x);
    x.rt_pos[9] = (u64)x.code_len;
    x_prologue(x, 32);
    x_call_iat(x, 10);
    x_epilogue(x);
}

void x_emit_win_runtime(struct X64* x) {
    x_rt_win_entry_and_simple(x);
    x_rt_win_write(x);
    x_rt_win_argc(x);
    x_rt_win_argv(x);
    x_rt_win_read_file(x);
    x_rt_win_write_file(x);
    x_rt_win_dl(x);
}
