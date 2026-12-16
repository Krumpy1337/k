void x_emit_port_io(struct X64* x, int bid) {
    if (bid == -11) {
        x_pop_r(x, 0);
        x_pop_r(x, 2);
        x.stack_depth = x.stack_depth - 2;
        x_u8(x, 238);
        x_push_imm(x, 0);
        x.stack_depth = x.stack_depth + 1;
        return;
    }
    if (bid == -12) {
        x_pop_r(x, 2);
        x.stack_depth = x.stack_depth - 1;
        x_u8(x, 49);
        x_u8(x, 192);
        x_u8(x, 236);
        x_push_r(x, 0);
        x.stack_depth = x.stack_depth + 1;
        return;
    }
    if (bid == -29) {
        x_pop_r(x, 0);
        x_pop_r(x, 2);
        x.stack_depth = x.stack_depth - 2;
        x_u8(x, 102);
        x_u8(x, 239);
        x_push_imm(x, 0);
        x.stack_depth = x.stack_depth + 1;
        return;
    }
    if (bid == -30) {
        x_pop_r(x, 2);
        x.stack_depth = x.stack_depth - 1;
        x_u8(x, 49);
        x_u8(x, 192);
        x_u8(x, 102);
        x_u8(x, 237);
        x_push_r(x, 0);
        x.stack_depth = x.stack_depth + 1;
        return;
    }
    if (bid == -31) {
        x_pop_r(x, 0);
        x_pop_r(x, 2);
        x.stack_depth = x.stack_depth - 2;
        x_u8(x, 239);
        x_push_imm(x, 0);
        x.stack_depth = x.stack_depth + 1;
        return;
    }
    x_pop_r(x, 2);
    x.stack_depth = x.stack_depth - 1;
    x_u8(x, 49);
    x_u8(x, 192);
    x_u8(x, 237);
    x_push_r(x, 0);
    x.stack_depth = x.stack_depth + 1;
}

void x_emit_cpu_ctrl(struct X64* x, int bid) {
    if (bid == -13) { x_u8(x, 250); }
    if (bid == -14) { x_u8(x, 251); }
    if (bid == -15) { x_u8(x, 244); }
    if (bid == -16) { x_u8(x, 243); x_u8(x, 144); }
    if (bid >= -16) {
        x_push_imm(x, 0);
        x.stack_depth = x.stack_depth + 1;
        return;
    }
    if (bid >= -20) {
        x_u8(x, 15);
        x_u8(x, 32);
        if (bid == -17) { x_u8(x, 192); }
        if (bid == -18) { x_u8(x, 208); }
        if (bid == -19) { x_u8(x, 216); }
        if (bid == -20) { x_u8(x, 224); }
        x_push_r(x, 0);
        x.stack_depth = x.stack_depth + 1;
        return;
    }
    x_pop_r(x, 0);
    x.stack_depth = x.stack_depth - 1;
    x_u8(x, 15);
    x_u8(x, 34);
    if (bid == -21) { x_u8(x, 192); } else { x_u8(x, 216); }
    x_push_imm(x, 0);
    x.stack_depth = x.stack_depth + 1;
}

void x_emit_desc_msr(struct X64* x, int bid) {
    if (bid == -26) {
        x_pop_r(x, 1);
        x.stack_depth = x.stack_depth - 1;
        x_u8(x, 15);
        x_u8(x, 50);
        x_u8(x, 72);
        x_u8(x, 193);
        x_u8(x, 226);
        x_u8(x, 32);
        x_u8(x, 72);
        x_u8(x, 9);
        x_u8(x, 208);
        x_push_r(x, 0);
        x.stack_depth = x.stack_depth + 1;
        return;
    }
    if (bid == -27) {
        x_pop_r(x, 0);
        x_pop_r(x, 1);
        x.stack_depth = x.stack_depth - 2;
        x_mov_rr(x, 2, 0);
        x_u8(x, 72);
        x_u8(x, 193);
        x_u8(x, 234);
        x_u8(x, 32);
        x_u8(x, 15);
        x_u8(x, 48);
        x_push_imm(x, 0);
        x.stack_depth = x.stack_depth + 1;
        return;
    }
    x_pop_r(x, 0);
    x.stack_depth = x.stack_depth - 1;
    x_u8(x, 15);
    if (bid == -34) {
        x_u8(x, 0);
        x_u8(x, 216);
    } else {
        x_u8(x, 1);
        if (bid == -23) { x_u8(x, 24); }
        if (bid == -24) { x_u8(x, 8); }
        if (bid == -25) { x_u8(x, 56); }
        if (bid == -33) { x_u8(x, 16); }
    }
    x_push_imm(x, 0);
    x.stack_depth = x.stack_depth + 1;
}

void x_emit_smp_ring3(struct X64* x, int bid) {
    if (bid == -36) {
        x_u8(x, 15); x_u8(x, 49);
        x_u8(x, 72); x_u8(x, 193); x_u8(x, 226); x_u8(x, 32);
        x_u8(x, 72); x_u8(x, 9); x_u8(x, 208);
        x_push_r(x, 0); x.stack_depth = x.stack_depth + 1; return;
    }
    if (bid >= -39) {
        x_u8(x, 15); x_u8(x, 174);
        if (bid == -37) { x_u8(x, 240); }
        if (bid == -38) { x_u8(x, 232); }
        if (bid == -39) { x_u8(x, 248); }
        x_push_imm(x, 0); x.stack_depth = x.stack_depth + 1; return;
    }
    if (bid == -40) {
        x_u8(x, 15); x_u8(x, 1); x_u8(x, 248);
        x_push_imm(x, 0); x.stack_depth = x.stack_depth + 1; return;
    }
    if (bid == -41) {
        x_mov_rr(x, 0, 4);
        x_push_r(x, 0); x.stack_depth = x.stack_depth + 1; return;
    }
    if (bid == -42) {
        x_pop_r(x, 0); x_pop_r(x, 2); x.stack_depth = x.stack_depth - 2;
        x_u8(x, 72); x_u8(x, 135); x_u8(x, 2);
        x_push_r(x, 0); x.stack_depth = x.stack_depth + 1; return;
    }
    if (bid == -43) {
        x_pop_r(x, 1); x_pop_r(x, 0); x_pop_r(x, 2); x.stack_depth = x.stack_depth - 3;
        x_u8(x, 240); x_u8(x, 72); x_u8(x, 15); x_u8(x, 177); x_u8(x, 10);
        x_push_r(x, 0); x.stack_depth = x.stack_depth + 1; return;
    }
    x_pop_r(x, 0); x.stack_depth = x.stack_depth - 1;
    x_u8(x, 49); x_u8(x, 201);
    x_push_r(x, 3);
    x_u8(x, 15); x_u8(x, 162);
    x_pop_r(x, 3);
    x_u8(x, 137); x_u8(x, 192);
    x_push_r(x, 0); x.stack_depth = x.stack_depth + 1;
}

void x_emit_kernel_builtin(struct X64* x, int bid) {
    if (bid <= -36) {
        x_emit_smp_ring3(x, bid);
        return;
    }
    if (bid == -11) { x_emit_port_io(x, bid); return; }
    if (bid == -12) { x_emit_port_io(x, bid); return; }
    if (bid <= -29) {
        if (bid >= -32) {
            x_emit_port_io(x, bid);
            return;
        }
    }
    if (bid >= -22) {
        x_emit_cpu_ctrl(x, bid);
        return;
    }
    x_emit_desc_msr(x, bid);
}

void x_isr_prologue(struct X64* x, int frame) {
    x_push_r(x, 0);
    x_push_r(x, 1);
    x_push_r(x, 2);
    x_push_r(x, 3);
    x_push_r(x, 5);
    x_push_r(x, 6);
    x_push_r(x, 7);
    x_push_r(x, 8);
    x_push_r(x, 9);
    x_push_r(x, 10);
    x_push_r(x, 11);
    x_push_r(x, 12);
    x_push_r(x, 13);
    x_push_r(x, 14);
    x_push_r(x, 15);
    x_mov_rr(x, 5, 4);
    if (frame != 0) {
        x_sub_ri32(x, 4, frame);
    }
}

void x_isr_epilogue(struct X64* x) {
    x_mov_rr(x, 4, 5);
    x_pop_r(x, 15);
    x_pop_r(x, 14);
    x_pop_r(x, 13);
    x_pop_r(x, 12);
    x_pop_r(x, 11);
    x_pop_r(x, 10);
    x_pop_r(x, 9);
    x_pop_r(x, 8);
    x_pop_r(x, 7);
    x_pop_r(x, 6);
    x_pop_r(x, 5);
    x_pop_r(x, 3);
    x_pop_r(x, 2);
    x_pop_r(x, 1);
    x_pop_r(x, 0);
    x_u8(x, 72);
    x_u8(x, 207);
}

void x_emit_com1_write(struct X64* x) {
    let l_loop = x_fresh_label(x);
    let l_wait = x_fresh_label(x);
    let l_done = x_fresh_label(x);
    x.rt_pos[5] = (u64)x.code_len;
    x_mov_rr(x, 1, 2);
    x_u8(x, 72);
    x_u8(x, 133);
    x_u8(x, 201);
    x_je_label(x, l_done);
    x_mark_label(x, l_loop);
    x_u8(x, 102);
    x_u8(x, 186);
    x_u8(x, 253);
    x_u8(x, 3);
    x_mark_label(x, l_wait);
    x_u8(x, 236);
    x_u8(x, 168);
    x_u8(x, 32);
    x_je_label(x, l_wait);
    x_u8(x, 102);
    x_u8(x, 186);
    x_u8(x, 248);
    x_u8(x, 3);
    x_u8(x, 138);
    x_u8(x, 6);
    x_u8(x, 238);
    x_u8(x, 72);
    x_u8(x, 255);
    x_u8(x, 198);
    x_u8(x, 72);
    x_u8(x, 255);
    x_u8(x, 201);
    x_jne_label(x, l_loop);
    x_mark_label(x, l_done);
    x_mov_ri32(x, 0, 0);
    x_u8(x, 195);
}

void x_emit_krumpyos_runtime(struct X64* x) {
    x_emit_com1_write(x);
    x.rt_pos[7] = (u64)x.code_len;
    x_mov_rr(x, 2, 6);
    x_mov_rr(x, 6, 7);
    x_mov_ri32(x, 7, 2);
    x_call_rel(x, 4, 5);
    x_u8(x, 250);
    x_u8(x, 244);
    x_u8(x, 235);
    x_u8(x, 253);
    x.rt_pos[6] = (u64)x.code_len;
    x_u8(x, 250);
    x_u8(x, 244);
    x_u8(x, 235);
    x_u8(x, 253);
    x.entry_off = x.code_len;
    x_call_rel(x, 2, x.main_fn);
    x_u8(x, 250);
    x_u8(x, 244);
    x_u8(x, 235);
    x_u8(x, 253);
}
