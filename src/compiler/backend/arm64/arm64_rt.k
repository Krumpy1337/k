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
    a64_add_fix(a, a.code_len, 7, 5);
    a64_u32(a, (u32)0x14000000);
}

void a64_emit_rt_write_pl011(struct Arm64* a) {
    a64_mov_rr(a, 3, 1);
    a64_mov_rr(a, 4, 2);
    a64_mov_imm(a, 5, 150994944);
    let lp = a.code_len;
    let cbz_done = a.code_len;
    a64_u32(a, (u32)0xB4000004);
    let wait = a.code_len;
    a64_u32(a, (u32)0xB94018A6);
    a64_u32(a, (u32)0x37280006 | ((u32)((wait - a.code_len) & 16383) << (u32)5));
    a64_ldr_reg(a, 6, 3, 1);
    a64_str_reg(a, 6, 5, 4);
    a64_add_imm(a, 3, 3, 1);
    a64_sub_imm(a, 4, 4, 1);
    a64_u32(a, (u32)0x14000000 | (u32)(((lp - a.code_len) / 4) & 67108863));
    a64_patch_u32(a, cbz_done, (u32)0xB4000004 | ((u32)(((a.code_len - cbz_done) / 4) & 524287) << (u32)5));
    a64_mov_rr(a, 0, 2);
    a64_u32(a, (u32)0xD65F03C0);
}

void a64_emit_rt_write_exit(struct Arm64* a) {
    a.rt_pos[5] = (u64)a.code_len;
    if (a.target == 7) {
        a64_emit_rt_write_pl011(a);
    } else if (a.target == 4) {
        a64_mov_imm(a, 16, 4);
        a64_svc(a, 128);
        a64_u32(a, (u32)0x54000043);
        a64_movn(a, 0, 0, 0);
        a64_u32(a, (u32)0xD65F03C0);
    } else {
        a64_mov_imm(a, 8, 64);
        a64_svc(a, 0);
        a64_u32(a, (u32)0xD65F03C0);
    }
    a.rt_pos[6] = (u64)a.code_len;
    if (a.target == 7) {
        a64_u32(a, (u32)0xD50342DF);
        a64_u32(a, (u32)0xD503207F);
        a64_u32(a, (u32)0x17FFFFFF);
    } else if (a.target == 4) {
        a64_mov_imm(a, 16, 1);
        a64_svc(a, 128);
    } else {
        a64_mov_imm(a, 8, 93);
        a64_svc(a, 0);
    }
    a.rt_pos[7] = (u64)a.code_len;
    a64_mov_rr(a, 2, 1);
    a64_mov_rr(a, 1, 0);
    a64_mov_imm(a, 0, 2);
    a64_add_fix(a, a.code_len, 7, 5);
    a64_u32(a, (u32)0x94000000);
    a64_mov_imm(a, 0, 101);
    a64_add_fix(a, a.code_len, 7, 6);
    a64_u32(a, (u32)0x14000000);
}

void a64_emit_rt_reserve_argc(struct Arm64* a) {
    a.rt_pos[0] = (u64)a.code_len;
    a64_mov_rr(a, 1, 0);
    a64_mov_imm(a, 0, 0);
    a64_mov_imm(a, 2, 3);
    if (a.target == 4) { a64_mov_imm(a, 3, 4098); } else { a64_mov_imm(a, 3, 34); }
    a64_mov_imm(a, 4, -1);
    a64_mov_imm(a, 5, 0);
    if (a.target == 4) {
        a64_mov_imm(a, 16, 197); a64_svc(a, 128);
        a64_u32(a, (u32)0x54000043);
    } else {
        a64_mov_imm(a, 8, 222); a64_svc(a, 0);
        a64_u32(a, (u32)0xB13FFC1F);
        a64_u32(a, (u32)0x54000043);
    }
    a64_mov_imm(a, 0, 0);
    a64_u32(a, (u32)0xD65F03C0);

    a.rt_pos[1] = (u64)a.code_len;
    a64_adrp_add(a, 0, 9, 0);
    a64_ldr_reg(a, 0, 0, 8);
    a64_u32(a, (u32)0xD65F03C0);
}

void a64_emit_rt_argv(struct Arm64* a) {
    a.rt_pos[2] = (u64)a.code_len;
    a64_adrp_add(a, 3, 9, 0);
    a64_ldr_reg(a, 4, 3, 8);
    a64_cmp_rr(a, 0, 4);
    let b_fail1 = a.code_len;
    a64_u32(a, (u32)0x54000002);
    a64_add_imm(a, 3, 3, 8);
    a64_ldr_reg(a, 3, 3, 8);
    a64_ldr_idx(a, 3, 3, 0, 8, 1);
    a64_mov_imm(a, 5, 0);
    let lp = a.code_len;
    a64_ldr_idx(a, 4, 3, 5, 1, 0);
    let b_done = a.code_len;
    a64_u32(a, (u32)0x34000004);
    a64_cmp_rr(a, 5, 2);
    let b_fail2 = a.code_len;
    a64_u32(a, (u32)0x54000002);
    a64_str_idx(a, 4, 1, 5, 1, 0);
    a64_add_imm(a, 5, 5, 1);
    a64_u32(a, (u32)0x14000000 | (u32)(((lp - a.code_len) / 4) & 67108863));
    let done_pos = a.code_len;
    a64_mov_rr(a, 0, 5);
    a64_u32(a, (u32)0xD65F03C0);
    let fail_pos = a.code_len;
    a64_movn(a, 0, 0, 0);
    a64_u32(a, (u32)0xD65F03C0);
    a64_patch_u32(a, b_fail1, (u32)0x54000002 | ((u32)(((fail_pos - b_fail1) / 4) & 524287) << (u32)5));
    a64_patch_u32(a, b_fail2, (u32)0x54000002 | ((u32)(((fail_pos - b_fail2) / 4) & 524287) << (u32)5));
    a64_patch_u32(a, b_done, (u32)0x34000004 | ((u32)(((done_pos - b_done) / 4) & 524287) << (u32)5));
}

void a64_emit_rt_copy_path(struct Arm64* a) {
    a64_mov_imm(a, 4, 0);
    let lp = a.code_len;
    a64_cmp_rr(a, 4, 1);
    let b_done = a.code_len;
    a64_u32(a, (u32)0x54000002);
    a64_ldr_idx(a, 5, 0, 4, 1, 0);
    a64_add_imm(a, 6, 31, 64);
    a64_str_idx(a, 5, 6, 4, 1, 0);
    a64_add_imm(a, 4, 4, 1);
    a64_u32(a, (u32)0x14000000 | (u32)(((lp - a.code_len) / 4) & 67108863));
    a64_patch_u32(a, b_done, (u32)0x54000002 | ((u32)(((a.code_len - b_done) / 4) & 524287) << (u32)5));
    a64_add_imm(a, 6, 31, 64);
    a64_str_idx(a, 31, 6, 4, 1, 0);
}

void a64_emit_rt_rw_file(struct Arm64* a, int is_write) {
    if (is_write == 0) { a.rt_pos[3] = (u64)a.code_len; }
    else { a.rt_pos[4] = (u64)a.code_len; }
    a64_u32(a, (u32)0xA9BF7BFD);
    a64_u32(a, (u32)0x910003FD);
    a64_sub_imm(a, 31, 31, 4080);
    a64_sub_imm(a, 31, 31, 96);
    a64_stp_sp(a, 19, 20, 0);
    a64_stp_sp(a, 21, 22, 16);
    a64_mov_rr(a, 19, 2);
    a64_mov_rr(a, 20, 3);
    a64_emit_rt_copy_path(a);
    let b_fail = 0;
    if (a.target == 4) {
        a64_add_imm(a, 0, 31, 64);
        if (is_write != 0) { a64_mov_imm(a, 1, 1537); } else { a64_mov_imm(a, 1, 0); }
        a64_mov_imm(a, 2, 493);
        a64_mov_imm(a, 16, 5);
        a64_svc(a, 128);
        b_fail = a.code_len;
        a64_u32(a, (u32)0x54000002);
    } else {
        a64_mov_imm(a, 0, -100);
        a64_add_imm(a, 1, 31, 64);
        if (is_write != 0) { a64_mov_imm(a, 2, 577); } else { a64_mov_imm(a, 2, 0); }
        a64_mov_imm(a, 3, 493);
        a64_mov_imm(a, 8, 56);
        a64_svc(a, 0);
        a64_cmp_imm(a, 0, 0);
        b_fail = a.code_len;
        a64_u32(a, (u32)0x5400000B);
    }
    a64_emit_rt_rw_loop(a, is_write, b_fail);
}

void a64_emit_rt_rw_loop(struct Arm64* a, int is_write, int b_fail) {
    a64_mov_rr(a, 21, 0);
    a64_mov_imm(a, 22, 0);
    let lp = a.code_len;
    a64_cmp_rr(a, 22, 20);
    let b_close1 = a.code_len;
    a64_u32(a, (u32)0x54000002);
    a64_mov_rr(a, 0, 21);
    a64_alu_rr(a, (u32)0x8B000000, 1, 19, 22);
    a64_alu_rr(a, (u32)0xCB000000, 2, 20, 22);
    if (a.target == 4) {
        if (is_write != 0) { a64_mov_imm(a, 16, 4); } else { a64_mov_imm(a, 16, 3); }
        a64_svc(a, 128);
        let b_cs = a.code_len;
        a64_u32(a, (u32)0x54000042);
        a64_cmp_imm(a, 0, 0);
        let b_close2 = a.code_len;
        a64_u32(a, (u32)0x5400000D);
        a64_alu_rr(a, (u32)0x8B000000, 22, 22, 0);
        a64_u32(a, (u32)0x14000000 | (u32)(((lp - a.code_len) / 4) & 67108863));
        a64_patch_u32(a, b_cs, (u32)0x54000002 | ((u32)(((a.code_len - b_cs) / 4) & 524287) << (u32)5));
        a64_patch_u32(a, b_close2, (u32)0x5400000D | ((u32)(((a.code_len - b_close2) / 4) & 524287) << (u32)5));
    } else {
        if (is_write != 0) { a64_mov_imm(a, 8, 64); } else { a64_mov_imm(a, 8, 63); }
        a64_svc(a, 0);
        a64_cmp_imm(a, 0, 0);
        let b_close2 = a.code_len;
        a64_u32(a, (u32)0x5400000D);
        a64_alu_rr(a, (u32)0x8B000000, 22, 22, 0);
        a64_u32(a, (u32)0x14000000 | (u32)(((lp - a.code_len) / 4) & 67108863));
        a64_patch_u32(a, b_close2, (u32)0x5400000D | ((u32)(((a.code_len - b_close2) / 4) & 524287) << (u32)5));
    }
    a64_patch_u32(a, b_close1, (u32)0x54000002 | ((u32)(((a.code_len - b_close1) / 4) & 524287) << (u32)5));
    a64_mov_rr(a, 0, 21);
    if (a.target == 4) { a64_mov_imm(a, 16, 6); a64_svc(a, 128); }
    else { a64_mov_imm(a, 8, 57); a64_svc(a, 0); }
    if (is_write != 0) { a64_mov_imm(a, 0, 0); } else { a64_mov_rr(a, 0, 22); }
    let b_ret = a.code_len;
    a64_u32(a, (u32)0x14000000);
    let fail_pos = a.code_len;
    let fcond = 11;
    if (a.target == 4) { fcond = 2; }
    a64_patch_u32(a, b_fail, (u32)0x54000000 | ((u32)(((fail_pos - b_fail) / 4) & 524287) << (u32)5) | (u32)fcond);
    a64_movn(a, 0, 0, 0);
    a64_patch_u32(a, b_ret, (u32)0x14000000 | (u32)(((a.code_len - b_ret) / 4) & 67108863));
    a64_ldp_sp(a, 21, 22, 16);
    a64_ldp_sp(a, 19, 20, 0);
    a64_u32(a, (u32)0x910003BF);
    a64_u32(a, (u32)0xA8C17BFD);
    a64_u32(a, (u32)0xD65F03C0);
}

void a64_emit_all_runtime(struct Arm64* a) {
    a64_emit_rt_write_exit(a);
    if (a.has_print != 0) { a64_emit_rt_print(a); }
    if (a.target == 4 || a.target == 5) {
        a64_emit_rt_reserve_argc(a);
        a64_emit_rt_argv(a);
        a64_emit_rt_rw_file(a, 0);
        a64_emit_rt_rw_file(a, 1);
        a.rt_pos[8] = (u64)a.code_len;
        a64_mov_imm(a, 0, 0);
        a64_u32(a, (u32)0xD65F03C0);
        a.rt_pos[9] = a.rt_pos[8];
    }
    a.rt_pos[10] = (u64)a.code_len;
    if (a.target == 4) { a64_mov_rr(a, 16, 0); } else { a64_mov_rr(a, 8, 0); }
    a64_mov_rr(a, 0, 1);
    a64_mov_rr(a, 1, 2);
    a64_mov_rr(a, 2, 3);
    a64_mov_rr(a, 3, 4);
    a64_mov_rr(a, 4, 5);
    if (a.target == 4) { a64_svc(a, 128); } else { a64_svc(a, 0); }
    a64_u32(a, (u32)0xD65F03C0);
    if (a.target == 6) {
        a.entry_off = (int)a.fn_pos[a.main_fn];
        return;
    }
    a.entry_off = a.code_len;
    if (a.target == 4 || a.target == 5) {
        if (a.target == 5) {
            a64_ldr_sp(a, 0, 0);
            a64_add_imm(a, 1, 31, 8);
        }
        a64_adrp_add(a, 16, 9, 0);
        a64_str_reg(a, 0, 16, 8);
        a64_u32(a, (u32)0xF9000601);
    }
    if (a.main_fn >= 0) {
        a64_add_fix(a, a.code_len, 3, a.main_fn);
        a64_u32(a, (u32)0x94000000);
    }
    a64_add_fix(a, a.code_len, 7, 6);
    a64_u32(a, (u32)0x14000000);
}