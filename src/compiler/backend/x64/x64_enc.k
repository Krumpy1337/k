int x_reg_arg(int target, int idx) {
    if (target == 2 || target == 3) {
        if (idx == 0) { return 1; }
        if (idx == 1) { return 2; }
        if (idx == 2) { return 8; }
        return 9;
    }
    if (idx == 0) { return 7; }
    if (idx == 1) { return 6; }
    if (idx == 2) { return 2; }
    if (idx == 3) { return 1; }
    if (idx == 4) { return 8; }
    return 9;
}

int x_reg_scratch(int target) {
    if (target == 2 || target == 3) {
        return 10;
    }
    return 7;
}

void x_rex(struct X64* x, int w, int r, int b) {
    let v = 64;
    if (w != 0) { v = v + 8; }
    if (r >= 8) { v = v + 4; }
    if (b >= 8) { v = v + 1; }
    x_u8(x, v);
}

void x_rex_opt(struct X64* x, int r, int b) {
    if (r >= 8) {
        x_rex(x, 0, r, b);
        return;
    }
    if (b >= 8) {
        x_rex(x, 0, r, b);
    }
}

void x_push_r(struct X64* x, int reg) {
    if (reg >= 8) {
        x_u8(x, 65);
    }
    x_u8(x, 80 + (reg & 7));
    if (reg == 0) {
        x.last_push_rax = x.code_len;
    } else {
        x.last_push_rax = -1;
    }
}

void x_pop_r(struct X64* x, int reg) {
    if (x.last_push_rax == x.code_len) {
        x.code_len = x.code_len - 1;
        x.last_push_rax = -1;
        if (reg != 0) {
            x_mov_rr(x, reg, 0);
        }
        return;
    }
    x.last_push_rax = -1;
    if (reg >= 8) {
        x_u8(x, 65);
    }
    x_u8(x, 88 + (reg & 7));
}

void x_mov_rr(struct X64* x, int dst, int src) {
    if (dst == src) {
        return;
    }
    x_rex(x, 1, src, dst);
    x_u8(x, 137);
    x_u8(x, 192 + ((src & 7) * 8) + (dst & 7));
}

void x_mov_ri64(struct X64* x, int reg, int imm) {
    if (imm == 0) {
        x_rex_opt(x, reg, reg);
        x_u8(x, 49);
        x_u8(x, 192 + ((reg & 7) * 8) + (reg & 7));
        return;
    }
    if (imm > 0) {
        if (imm <= 2147483647) {
            x_mov_ri32(x, reg, imm);
            return;
        }
    }
    if (imm >= -2147483648) {
        if (imm < 0) {
            x_rex(x, 1, 0, reg);
            x_u8(x, 199);
            x_u8(x, 192 + (reg & 7));
            x_u32(x, imm);
            return;
        }
    }
    x_rex(x, 1, 0, reg);
    x_u8(x, 184 + (reg & 7));
    x_u64(x, imm);
}

void x_mov_ri32(struct X64* x, int reg, int imm) {
    if (imm == 0) {
        x_rex_opt(x, reg, reg);
        x_u8(x, 49);
        x_u8(x, 192 + ((reg & 7) * 8) + (reg & 7));
        return;
    }
    if (reg >= 8) {
        x_u8(x, 65);
    }
    x_u8(x, 184 + (reg & 7));
    x_u32(x, imm);
}

void x_push_imm(struct X64* x, int imm) {
    if (imm >= -128) {
        if (imm <= 127) {
            x_u8(x, 106);
            x_u8(x, imm & 255);
            return;
        }
    }
    x_mov_ri64(x, 0, imm);
    x_push_r(x, 0);
}

bool x_fits_i8(int v) {
    return v >= -128 && v <= 127;
}

bool x_fits_i32(int v) {
    return v >= -2147483648 && v <= 2147483647;
}

void x_alu_ri(struct X64* x, int digit, int reg, int imm) {
    x_rex(x, 1, 0, reg);
    if (x_fits_i8(imm)) {
        x_u8(x, 131);
        x_u8(x, 192 + digit * 8 + (reg & 7));
        x_u8(x, imm & 255);
        return;
    }
    x_u8(x, 129);
    x_u8(x, 192 + digit * 8 + (reg & 7));
    x_u32(x, imm);
}

void x_add_ri32(struct X64* x, int reg, int imm) {
    x_alu_ri(x, 0, reg, imm);
}

void x_sub_ri32(struct X64* x, int reg, int imm) {
    x_alu_ri(x, 5, reg, imm);
}

void x_shift_ri8(struct X64* x, int digit, int reg, int count) {
    x_rex(x, 1, 0, reg);
    x_u8(x, 193);
    x_u8(x, 192 + digit * 8 + (reg & 7));
    x_u8(x, count & 63);
}

void x_mov32_rr(struct X64* x, int dst, int src) {
    x_rex_opt(x, src, dst);
    x_u8(x, 137);
    x_u8(x, 192 + ((src & 7) * 8) + (dst & 7));
}

void x_imul_ri32(struct X64* x, int reg, int imm) {
    if (imm == 1) { return; }
    if (imm == 2) { x_alu_rr(x, 1, reg, reg); return; }
    if (imm == 3 && reg != 4) { x_lea_sib_disp(x, reg, reg, reg, 2, 0); return; }
    if (imm == 4) { x_shift_ri8(x, 4, reg, 2); return; }
    if (imm == 5 && reg != 4) { x_lea_sib_disp(x, reg, reg, reg, 4, 0); return; }
    if (imm == 8) { x_shift_ri8(x, 4, reg, 3); return; }
    if (imm == 9 && reg != 4) { x_lea_sib_disp(x, reg, reg, reg, 8, 0); return; }
    if (imm == 16) { x_shift_ri8(x, 4, reg, 4); return; }
    if (x_fits_i8(imm)) {
        x_rex(x, 1, reg, reg);
        x_u8(x, 107);
        x_u8(x, 192 + ((reg & 7) * 8) + (reg & 7));
        x_u8(x, imm & 255);
        return;
    }
    x_rex(x, 1, reg, reg);
    x_u8(x, 105);
    x_u8(x, 192 + ((reg & 7) * 8) + (reg & 7));
    x_u32(x, imm);
}

void x_rbp_modrm(struct X64* x, int reg, int disp) {
    if (disp >= -128) {
        if (disp <= 127) {
            x_u8(x, 69 + ((reg & 7) * 8));
            x_u8(x, disp & 255);
            return;
        }
    }
    x_u8(x, 133 + ((reg & 7) * 8));
    x_u32(x, disp);
}

void x_lea_rbp(struct X64* x, int reg, int disp) {
    x_rex(x, 1, reg, 5);
    x_u8(x, 141);
    x_rbp_modrm(x, reg, disp);
}

void x_lea_rip(struct X64* x, int reg, int kind, int target) {
    x_rex(x, 1, reg, 0);
    x_u8(x, 141);
    x_u8(x, 5 + ((reg & 7) * 8));
    x_add_fix(x, x.code_len, kind, target);
    x_u32(x, 0);
}

void x_mov_rbp_load(struct X64* x, int sz, bool is_signed, int disp) {
    x_mov_rbp_load_r(x, 0, sz, is_signed, disp);
}

void x_load_op(struct X64* x, int reg, int sz, bool is_signed) {
    if (sz == 1 || sz == 2) {
        x_rex_opt(x, reg, 0);
        x_u8(x, 15);
        if (sz == 1) { x_u8(x, 182); } else { x_u8(x, 183); }
        return;
    }
    if (sz == 4 && !is_signed) {
        x_rex_opt(x, reg, 0);
        x_u8(x, 139);
        return;
    }
    x_rex(x, 1, reg, 0);
    if (sz == 4) { x_u8(x, 99); } else { x_u8(x, 139); }
}

void x_mov_rbp_load_r(struct X64* x, int reg, int sz, bool is_signed, int disp) {
    x_load_op(x, reg, sz, is_signed);
    x_rbp_modrm(x, reg, disp);
}

void x_load_rsp_slot(struct X64* x, int reg, int disp, int sz, bool is_signed) {
    x_load_op(x, reg, sz, is_signed);
    if (disp == 0) {
        x_u8(x, 4 + (reg & 7) * 8);
        x_u8(x, 36);
        return;
    }
    if (disp < 128) {
        x_u8(x, 68 + (reg & 7) * 8);
        x_u8(x, 36);
        x_u8(x, disp);
        return;
    }
    x_u8(x, 132 + (reg & 7) * 8);
    x_u8(x, 36);
    x_u32(x, disp);
}

void x_alu_r_rbp(struct X64* x, int opcode, int reg, int disp) {
    x_rex(x, 1, reg, 0);
    x_u8(x, opcode);
    x_rbp_modrm(x, reg, disp);
}

void x_norm_rax(struct X64* x, int sz, bool is_signed) {
    if (sz == 1) {
        x_u8(x, 15);
        x_u8(x, 182);
        x_u8(x, 192);
        return;
    }
    if (sz == 2) {
        x_u8(x, 15);
        x_u8(x, 183);
        x_u8(x, 192);
        return;
    }
    if (sz != 4) {
        return;
    }
    if (is_signed) {
        x_u8(x, 72);
        x_u8(x, 99);
        x_u8(x, 192);
        return;
    }
    x_u8(x, 137);
    x_u8(x, 192);
}

void x_mov_rbp_store(struct X64* x, int sz, int disp) {
    if (sz == 1) {
        x_u8(x, 136);
        x_rbp_modrm(x, 0, disp);
        return;
    }
    if (sz == 2) {
        x_u8(x, 102);
        x_u8(x, 137);
        x_rbp_modrm(x, 0, disp);
        return;
    }
    if (sz == 4) {
        x_u8(x, 137);
        x_rbp_modrm(x, 0, disp);
        return;
    }
    x_u8(x, 72);
    x_u8(x, 137);
    x_rbp_modrm(x, 0, disp);
}

void x_mov_mem_load(struct X64* x, int sz, bool is_signed, int base) {
    if (sz == 1) {
        x_rex_opt(x, 0, base);
        x_u8(x, 15);
        x_u8(x, 182);
        x_u8(x, base & 7);
        return;
    }
    if (sz == 2) {
        x_rex_opt(x, 0, base);
        x_u8(x, 15);
        x_u8(x, 183);
        x_u8(x, base & 7);
        return;
    }
    if (sz == 4) {
        if (is_signed) {
            x_rex(x, 1, 0, base);
            x_u8(x, 99);
        } else {
            x_rex_opt(x, 0, base);
            x_u8(x, 139);
        }
        x_u8(x, base & 7);
        return;
    }
    x_rex(x, 1, 0, base);
    x_u8(x, 139);
    x_u8(x, base & 7);
}

void x_mov_mem_store(struct X64* x, int sz, int base) {
    if (sz == 1) {
        x_rex_opt(x, 0, base);
        x_u8(x, 136);
        x_u8(x, base & 7);
        return;
    }
    if (sz == 2) {
        x_u8(x, 102);
        x_rex_opt(x, 0, base);
        x_u8(x, 137);
        x_u8(x, base & 7);
        return;
    }
    if (sz == 4) {
        x_rex_opt(x, 0, base);
        x_u8(x, 137);
        x_u8(x, base & 7);
        return;
    }
    x_rex(x, 1, 0, base);
    x_u8(x, 137);
    x_u8(x, base & 7);
}

void x_emit_store_imm_bytes(struct X64* x, int sz, int imm) {
    if (sz == 1) { x_u8(x, imm & 255); return; }
    if (sz == 2) { x_u16(x, imm & 65535); return; }
    x_u32(x, imm);
}

void x_mov_mem_store_imm(struct X64* x, int sz, int base, int imm) {
    if (sz == 2) { x_u8(x, 102); }
    if (sz == 8) { x_rex(x, 1, 0, base); } else { x_rex_opt(x, 0, base); }
    if (sz == 1) { x_u8(x, 198); } else { x_u8(x, 199); }
    x_u8(x, base & 7);
    x_emit_store_imm_bytes(x, sz, imm);
}

void x_mov_mem_store_r(struct X64* x, int sz, int base, int src) {
    if (sz == 2) { x_u8(x, 102); }
    if (sz == 8) { x_rex(x, 1, src, base); }
    else if (src >= 8 || base >= 8 || (sz == 1 && src >= 4)) {
        let r = 64;
        if (src >= 8) { r += 4; }
        if (base >= 8) { r += 1; }
        x_u8(x, r);
    }
    if (sz == 1) { x_u8(x, 136); } else { x_u8(x, 137); }
    x_u8(x, ((src & 7) * 8) + (base & 7));
}

void x_mem_modrm(struct X64* x, int reg, int base, int disp) {
    let r = (reg & 7) * 8;
    if (base < 0) {
        x_u8(x, 5 + r);
        x_add_fix(x, x.code_len, 6, disp);
        x_u32(x, 0);
        return;
    }
    let mode = 128;
    if (x_fits_i8(disp)) { mode = 64; }
    if (disp == 0 && (base & 7) != 5) { mode = 0; }
    x_u8(x, mode + r + (base & 7));
    if ((base & 7) == 4) { x_u8(x, 36); }
    if (mode == 64) { x_u8(x, disp & 255); }
    if (mode == 128) { x_u32(x, disp); }
}

void x_mem_rex(struct X64* x, int sz, int reg, int base) {
    let v = 64;
    if (sz == 8) { v += 8; }
    if (reg >= 8) { v += 4; }
    if (base >= 8) { v += 1; }
    if (v != 64 || (sz == 1 && reg >= 4)) { x_u8(x, v); }
}

void x_mem_load(struct X64* x, int sz, bool is_signed, int dst, int base, int disp) {
    if (sz == 1 || sz == 2) {
        x_mem_rex(x, 4, dst, base);
        x_u8(x, 15);
        if (sz == 1) { x_u8(x, 182); } else { x_u8(x, 183); }
    } else if (sz == 4 && is_signed) {
        x_mem_rex(x, 8, dst, base);
        x_u8(x, 99);
    } else {
        x_mem_rex(x, sz, dst, base);
        x_u8(x, 139);
    }
    x_mem_modrm(x, dst, base, disp);
}

void x_mem_store(struct X64* x, int sz, int src, int base, int disp) {
    if (sz == 2) { x_u8(x, 102); }
    x_mem_rex(x, sz, src, base);
    if (sz == 1) { x_u8(x, 136); } else { x_u8(x, 137); }
    x_mem_modrm(x, src, base, disp);
}

void x_mem_store_imm(struct X64* x, int sz, int imm, int base, int disp) {
    assert(base >= 0);
    if (sz == 2) { x_u8(x, 102); }
    x_mem_rex(x, sz, 0, base);
    if (sz == 1) { x_u8(x, 198); } else { x_u8(x, 199); }
    x_mem_modrm(x, 0, base, disp);
    x_emit_store_imm_bytes(x, sz, imm);
}

int x_scale_bits(int esz) {
    if (esz == 1) { return 0; }
    if (esz == 2) { return 1; }
    if (esz == 4) { return 2; }
    assert(esz == 8);
    return 3;
}

void x_sib_rex(struct X64* x, int w, int reg, int base, int idx) {
    assert(idx != 4);
    let rex = 0;
    if (w != 0) { rex = rex + 8; }
    if (reg >= 8) { rex = rex + 4; }
    if (idx >= 8) { rex = rex + 2; }
    if (base >= 8) { rex = rex + 1; }
    if (rex != 0) { x_u8(x, 64 + rex); }
}

void x_sib_modrm(struct X64* x, int reg, int base, int idx, int esz) {
    let sib = x_scale_bits(esz) * 64 + (idx & 7) * 8 + (base & 7);
    if ((base & 7) == 5) {
        x_u8(x, 68 + (reg & 7) * 8);
        x_u8(x, sib);
        x_u8(x, 0);
        return;
    }
    x_u8(x, 4 + (reg & 7) * 8);
    x_u8(x, sib);
}

void x_mov_sib_load(struct X64* x, int esz, bool is_signed, int base, int idx) {
    if (esz == 1 || esz == 2) {
        x_sib_rex(x, 0, 0, base, idx);
        x_u8(x, 15);
        if (esz == 1) { x_u8(x, 182); } else { x_u8(x, 183); }
    } else if (esz == 4 && !is_signed) {
        x_sib_rex(x, 0, 0, base, idx);
        x_u8(x, 139);
    } else {
        x_sib_rex(x, 1, 0, base, idx);
        if (esz == 4) { x_u8(x, 99); } else { x_u8(x, 139); }
    }
    x_sib_modrm(x, 0, base, idx, esz);
}

void x_mov_sib_store(struct X64* x, int esz, int base, int idx) {
    if (esz == 2) { x_u8(x, 102); }
    let w = 0;
    if (esz == 8) { w = 1; }
    x_sib_rex(x, w, 0, base, idx);
    if (esz == 1) { x_u8(x, 136); } else { x_u8(x, 137); }
    x_sib_modrm(x, 0, base, idx, esz);
}

void x_mov_sib_store_imm(struct X64* x, int esz, int base, int idx, int imm) {
    if (esz == 2) { x_u8(x, 102); }
    let w = 0;
    if (esz == 8) { w = 1; }
    x_sib_rex(x, w, 0, base, idx);
    if (esz == 1) { x_u8(x, 198); } else { x_u8(x, 199); }
    x_sib_modrm(x, 0, base, idx, esz);
    x_emit_store_imm_bytes(x, esz, imm);
}

void x_mov_sib_store_r(struct X64* x, int esz, int base, int idx, int src) {
    assert(idx != 4);
    if (esz == 2) { x_u8(x, 102); }
    let rex = 0;
    if (esz == 8) { rex += 8; }
    if (src >= 8) { rex += 4; }
    if (idx >= 8) { rex += 2; }
    if (base >= 8) { rex += 1; }
    if (rex != 0 || (esz == 1 && src >= 4)) { x_u8(x, 64 + rex); }
    if (esz == 1) { x_u8(x, 136); } else { x_u8(x, 137); }
    x_sib_modrm(x, src, base, idx, esz);
}

void x_mov_byte_sib_imm(struct X64* x, int base, int idx, int scale_esz, int imm8) {
    x_sib_rex(x, 0, 0, base, idx);
    x_u8(x, 198);
    x_sib_modrm(x, 0, base, idx, scale_esz);
    x_u8(x, imm8 & 255);
}

void x_lea_sib_disp(struct X64* x, int dst, int base, int idx, int esz, int disp) {
    assert(idx != 4);
    x_sib_rex(x, 1, dst, base, idx);
    x_u8(x, 141);
    let sib = x_scale_bits(esz) * 64 + (idx & 7) * 8 + (base & 7);
    if (disp == 0 && (base & 7) != 5) {
        x_u8(x, 4 + (dst & 7) * 8);
        x_u8(x, sib);
        return;
    }
    if (x_fits_i8(disp)) {
        x_u8(x, 68 + (dst & 7) * 8);
        x_u8(x, sib);
        x_u8(x, disp & 255);
        return;
    }
    x_u8(x, 132 + (dst & 7) * 8);
    x_u8(x, sib);
    x_u32(x, disp);
}

void x_test_ri(struct X64* x, int reg, int mask) {
    if (mask <= 127) {
        if (reg >= 8) { x_u8(x, 65); } else if (reg >= 4) { x_u8(x, 64); }
        x_u8(x, 246);
        x_u8(x, 192 + (reg & 7));
        x_u8(x, mask);
        return;
    }
    x_rex(x, 1, 0, reg);
    x_u8(x, 247);
    x_u8(x, 192 + (reg & 7));
    x_u32(x, mask);
}

void x_rep_stosb(struct X64* x) {
    x_u8(x, 243);
    x_u8(x, 170);
}

void x_movdqu_sib(struct X64* x, int op_byte, int xmm, int base, int idx, int esz, int disp) {
    assert(idx != 4 && x_fits_i8(disp));
    x_u8(x, 243);
    x_sib_rex(x, 0, xmm, base, idx);
    x_u8(x, 15);
    x_u8(x, op_byte);
    x_u8(x, 68 + (xmm & 7) * 8);
    x_u8(x, x_scale_bits(esz) * 64 + (idx & 7) * 8 + (base & 7));
    x_u8(x, disp & 255);
}

void x_movdqu_load_sib(struct X64* x, int xmm, int base, int idx, int esz, int disp) {
    x_movdqu_sib(x, 111, xmm, base, idx, esz, disp);
}

void x_movdqu_store_sib(struct X64* x, int xmm, int base, int idx, int esz, int disp) {
    x_movdqu_sib(x, 127, xmm, base, idx, esz, disp);
}

void x_sse2_xx(struct X64* x, int op_byte, int dst, int src) {
    x_u8(x, 102);
    x_rex_opt(x, dst, src);
    x_u8(x, 15);
    x_u8(x, op_byte);
    x_u8(x, 192 + ((dst & 7) * 8) + (src & 7));
}

void x_psrldq_xi8(struct X64* x, int xmm, int bytes) {
    x_u8(x, 102);
    x_rex_opt(x, 0, xmm);
    x_u8(x, 15);
    x_u8(x, 115);
    x_u8(x, 216 + (xmm & 7));
    x_u8(x, bytes & 255);
}

void x_cmovcc_rr(struct X64* x, int jcc_byte, int dst, int src) {
    x_rex(x, 1, dst, src);
    x_u8(x, 15);
    x_u8(x, jcc_byte - 64);
    x_u8(x, 192 + ((dst & 7) * 8) + (src & 7));
}

void x_lea_reg_disp(struct X64* x, int dst, int base, int disp) {
    x_rex(x, 1, dst, base);
    x_u8(x, 141);
    if (x_fits_i8(disp)) {
        x_u8(x, 64 + ((dst & 7) * 8) + (base & 7));
        if ((base & 7) == 4) { x_u8(x, 36); }
        x_u8(x, disp & 255);
        return;
    }
    x_u8(x, 128 + ((dst & 7) * 8) + (base & 7));
    if ((base & 7) == 4) { x_u8(x, 36); }
    x_u32(x, disp);
}

void x_load_rsp(struct X64* x, int reg, int disp) {
    x_rex(x, 1, reg, 4);
    x_u8(x, 139);
    x_u8(x, 132 + ((reg & 7) * 8));
    x_u8(x, 36);
    x_u32(x, disp);
}

void x_store_rsp(struct X64* x, int disp, int reg) {
    x_rex(x, 1, reg, 4);
    x_u8(x, 137);
    x_u8(x, 132 + ((reg & 7) * 8));
    x_u8(x, 36);
    x_u32(x, disp);
}

void x_alu_rr(struct X64* x, int opcode, int dst, int src) {
    x_rex(x, 1, src, dst);
    x_u8(x, opcode);
    x_u8(x, 192 + ((src & 7) * 8) + (dst & 7));
}

void x_imul_rr(struct X64* x, int dst, int src) {
    x_rex(x, 1, dst, src);
    x_u8(x, 15);
    x_u8(x, 175);
    x_u8(x, 192 + ((dst & 7) * 8) + (src & 7));
}

void x_div_r(struct X64* x, int reg, bool is_signed) {
    if (is_signed) {
        x_u8(x, 72);
        x_u8(x, 153);
        x_rex(x, 1, 0, reg);
        x_u8(x, 247);
        x_u8(x, 248 + (reg & 7));
        return;
    }
    x_u8(x, 49);
    x_u8(x, 210);
    x_rex(x, 1, 0, reg);
    x_u8(x, 247);
    x_u8(x, 240 + (reg & 7));
}

void x_setcc_al(struct X64* x, int cc_byte) {
    x_u8(x, 15);
    x_u8(x, cc_byte);
    x_u8(x, 192);
    x_u8(x, 15);
    x_u8(x, 182);
    x_u8(x, 192);
}

bool x_try_short_back(struct X64* x, int op_byte, int lbl) {
    let pos = x.label_pos[lbl];
    if (pos == (u64)0 - (u64)1) { return false; }
    let disp = (int)pos - (x.code_len + 2);
    if (disp < -128 || disp > 0) { return false; }
    x_u8(x, op_byte);
    x_u8(x, disp & 255);
    return true;
}

void x_jmp_label(struct X64* x, int lbl) {
    if (x_try_short_back(x, 235, lbl)) { return; }
    x_u8(x, 233);
    x_add_fix(x, x.code_len, 1, lbl);
    x_u32(x, 0);
}

void x_je_label(struct X64* x, int lbl) {
    x_u8(x, 15);
    x_u8(x, 132);
    x_add_fix(x, x.code_len, 1, lbl);
    x_u32(x, 0);
}

void x_jne_label(struct X64* x, int lbl) {
    x_u8(x, 15);
    x_u8(x, 133);
    x_add_fix(x, x.code_len, 1, lbl);
    x_u32(x, 0);
}

void x_call_rel(struct X64* x, int kind, int target) {
    x_u8(x, 232);
    x_add_fix(x, x.code_len, kind, target);
    x_u32(x, 0);
}

void x_call_iat(struct X64* x, int slot) {
    x_u8(x, 255);
    x_u8(x, 21);
    x_add_fix(x, x.code_len, 5, slot);
    x_u32(x, 0);
}

void x_mov_rip_store(struct X64* x, int data_off, int reg) {
    x_rex(x, 1, reg, 0);
    x_u8(x, 137);
    x_u8(x, 5 + ((reg & 7) * 8));
    x_add_fix(x, x.code_len, 6, data_off);
    x_u32(x, 0);
}

void x_mov_rip_load(struct X64* x, int reg, int data_off) {
    x_rex(x, 1, reg, 0);
    x_u8(x, 139);
    x_u8(x, 5 + ((reg & 7) * 8));
    x_add_fix(x, x.code_len, 6, data_off);
    x_u32(x, 0);
}

void x_syscall(struct X64* x) {
    x_u8(x, 15);
    x_u8(x, 5);
}

void x_jcc_label(struct X64* x, int cc_byte, int lbl) {
    if (x_try_short_back(x, cc_byte - 16, lbl)) { return; }
    x_u8(x, 15);
    x_u8(x, cc_byte);
    x_add_fix(x, x.code_len, 1, lbl);
    x_u32(x, 0);
}

void x_prologue(struct X64* x, int frame) {
    x_push_r(x, 5);
    x_mov_rr(x, 5, 4);
    if (frame != 0) {
        x_sub_ri32(x, 4, frame);
    }
}

void x_epilogue(struct X64* x) {
    x_u8(x, 201);
    x_u8(x, 195);
}

void x_norm_rr(struct X64* x, int dst, int src, int sz, bool is_signed) {
    if (sz != 1 && sz != 2 && sz != 4) { x_mov_rr(x, dst, src); return; }
    if (sz == 4 && is_signed) {
        x_rex(x, 1, dst, src);
        x_u8(x, 99);
    } else if (sz == 4) {
        x_rex(x, 0, src, dst);
        x_u8(x, 137);
        x_u8(x, 192 + ((src & 7) * 8) + (dst & 7));
        return;
    } else {
        x_rex(x, 0, dst, src);
        x_u8(x, 15);
        if (sz == 2) { x_u8(x, 183); } else { x_u8(x, 182); }
    }
    x_u8(x, 192 + ((dst & 7) * 8) + (src & 7));
}

int x_callee_reg_at(int slot) {
    if (slot == 0) { return 3; }
    if (slot == 1) { return 12; }
    if (slot == 2) { return 13; }
    if (slot == 3) { return 14; }
    if (slot == 4) { return 15; }
    if (slot == 5) { return 6; }
    return 7;
}

int x_push_saved(struct X64* x, int mask) {
    let n = 0;
    for (slot in 0..7) {
        if ((mask & (1 << slot)) != 0) { x_push_r(x, x_callee_reg_at(slot)); n = n + 1; }
    }
    return n;
}

int x_count_saved(int mask) {
    let n = 0;
    for (slot in 0..7) {
        if ((mask & (1 << slot)) != 0) { n = n + 1; }
    }
    return n;
}

void x_pop_saved(struct X64* x, int mask) {
    for (k in 0..7) {
        if ((mask & (1 << (6 - k))) != 0) { x_pop_r(x, x_callee_reg_at(6 - k)); }
    }
}

int x_frameless_pad(struct X64* x, int mask, int out_bytes) {
    if (x.fn_has_call == 0) { return 0; }
    if ((x_count_saved(mask) & 1) == 0) { return out_bytes + 8; }
    return out_bytes;
}

void x_prologue_saved(struct X64* x, int frame, int mask, int out_bytes) {
    if (x.frameless != 0) {
        let _n = x_push_saved(x, mask);
        let pad = x_frameless_pad(x, mask, out_bytes);
        if (pad > 0) { x_sub_ri32(x, 4, pad); }
        x.last_push_rax = -1;
        return;
    }
    x_prologue(x, frame);
    let extra = out_bytes;
    if ((x_push_saved(x, mask) & 1) != 0) { extra = extra + 8; }
    if (extra > 0) { x_sub_ri32(x, 4, extra); }
    x.last_push_rax = -1;
}

void x_epilogue_saved(struct X64* x, int frame, int mask, int out_bytes) {
    if (x.frameless != 0) {
        let pad = x_frameless_pad(x, mask, out_bytes);
        if (pad > 0) { x_add_ri32(x, 4, pad); }
        x_pop_saved(x, mask);
        x_u8(x, 195);
        return;
    }
    if (mask != 0) {
        x_lea_rbp(x, 4, 0 - (frame + x_count_saved(mask) * 8));
        x_pop_saved(x, mask);
    }
    x_epilogue(x);
}

void x_movapd_xx(struct X64* x, int dst, int src) {
    if (dst == src) { return; }
    x_u8(x, 102);
    x_rex_opt(x, dst, src);
    x_u8(x, 15);
    x_u8(x, 40);
    x_u8(x, 192 + ((dst & 7) * 8) + (src & 7));
}

void x_xorpd_xx(struct X64* x, int dst, int src) {
    x_u8(x, 102);
    x_rex_opt(x, dst, src);
    x_u8(x, 15);
    x_u8(x, 87);
    x_u8(x, 192 + ((dst & 7) * 8) + (src & 7));
}

void x_movq_xmm_r(struct X64* x, int xmm, int gpr) {
    x_u8(x, 102);
    x_rex(x, 1, xmm, gpr);
    x_u8(x, 15);
    x_u8(x, 110);
    x_u8(x, 192 + ((xmm & 7) * 8) + (gpr & 7));
}

void x_movq_r_xmm(struct X64* x, int gpr, int xmm) {
    x_u8(x, 102);
    x_rex(x, 1, xmm, gpr);
    x_u8(x, 15);
    x_u8(x, 126);
    x_u8(x, 192 + ((xmm & 7) * 8) + (gpr & 7));
}

void x_sd_xx(struct X64* x, int op_byte, int dst, int src) {
    x_u8(x, 242);
    x_rex_opt(x, dst, src);
    x_u8(x, 15);
    x_u8(x, op_byte);
    x_u8(x, 192 + ((dst & 7) * 8) + (src & 7));
}

void x_sd_rip(struct X64* x, int op_byte, int dst, int ro_off) {
    x_u8(x, 242);
    x_rex_opt(x, dst, 0);
    x_u8(x, 15);
    x_u8(x, op_byte);
    x_u8(x, 5 + ((dst & 7) * 8));
    x_add_fix(x, x.code_len, 3, ro_off);
    x_u32(x, 0);
}

void x_sd_rbp(struct X64* x, int op_byte, int dst, int disp) {
    x_u8(x, 242);
    x_rex_opt(x, dst, 0);
    x_u8(x, 15);
    x_u8(x, op_byte);
    x_rbp_modrm(x, dst, disp);
}

void x_ucomisd_xx(struct X64* x, int a, int b) {
    x_u8(x, 102);
    x_rex_opt(x, a, b);
    x_u8(x, 15);
    x_u8(x, 46);
    x_u8(x, 192 + ((a & 7) * 8) + (b & 7));
}

void x_ucomisd_rip(struct X64* x, int a, int ro_off) {
    x_u8(x, 102);
    x_rex_opt(x, a, 0);
    x_u8(x, 15);
    x_u8(x, 46);
    x_u8(x, 5 + ((a & 7) * 8));
    x_add_fix(x, x.code_len, 3, ro_off);
    x_u32(x, 0);
}

void x_ucomisd_rbp(struct X64* x, int a, int disp) {
    x_u8(x, 102);
    x_rex_opt(x, a, 0);
    x_u8(x, 15);
    x_u8(x, 46);
    x_rbp_modrm(x, a, disp);
}

void x_cvtsi2sd_xr(struct X64* x, int xmm, int gpr) {
    x_u8(x, 242);
    x_rex(x, 1, xmm, gpr);
    x_u8(x, 15);
    x_u8(x, 42);
    x_u8(x, 192 + ((xmm & 7) * 8) + (gpr & 7));
}

void x_movdqu_rbp(struct X64* x, int op_byte, int xmm, int disp) {
    x_u8(x, 243);
    x_rex_opt(x, xmm, 0);
    x_u8(x, 15);
    x_u8(x, op_byte);
    x_rbp_modrm(x, xmm, disp);
}

void x_save_xmm_regs(struct X64* x, int mask, int save_off) {
    if (mask == 0) { return; }
    let off = save_off;
    for (slot in 0..8) {
        if ((mask & (1 << slot)) != 0) {
            off += 16;
            x_movdqu_rbp(x, 127, 6 + slot, 0 - off);
        }
    }
}

void x_restore_xmm_regs(struct X64* x, int mask, int save_off) {
    if (mask == 0) { return; }
    let off = save_off;
    for (slot in 0..8) {
        if ((mask & (1 << slot)) != 0) {
            off += 16;
            x_movdqu_rbp(x, 111, 6 + slot, 0 - off);
        }
    }
}
