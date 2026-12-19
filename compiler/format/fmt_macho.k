void macho_put_name16(struct Out* out, char* name) {
    let i = 0;
    let steps = 0;
    while (steps < limit_ptr_depth()) {
        steps += 1;
        if (i >= 16) { return; }
        let c = 0;
        if (i < 16) { c = (int)name[i]; }
        if (c == 0) {
            out_zeros(out, 16 - i);
            return;
        }
        out_byte(out, c);
        i += 1;
    }
    fail_steps("macho name16", limit_ptr_depth());
}

void macho_emit_pagezero(struct Out* out) {
    out_u32(out, 25);
    out_u32(out, 72);
    macho_put_name16(out, "__PAGEZERO");
    out_u64(out, 0);
    out_u64(out, 4294967296);
    out_u64(out, 0);
    out_u64(out, 0);
    out_u32(out, 0);
    out_u32(out, 0);
    out_u32(out, 0);
    out_u32(out, 0);
}

void macho_emit_text_seg(struct Out* out, int code_off, int code_sz, int seg_sz) {
    out_u32(out, 25);
    out_u32(out, 152);
    macho_put_name16(out, "__TEXT");
    out_u64(out, 4294967296);
    out_u64(out, seg_sz);
    out_u64(out, 0);
    out_u64(out, seg_sz);
    out_u32(out, 7);
    out_u32(out, 5);
    out_u32(out, 1);
    out_u32(out, 0);
    macho_put_name16(out, "__text");
    macho_put_name16(out, "__TEXT");
    out_u64(out, 4294967296 + code_off);
    out_u64(out, code_sz);
    out_u32(out, code_off);
    out_u32(out, 2);
    out_u32(out, 0);
    out_u32(out, 0);
    out_u32(out, 2147484672);
    out_u32(out, 0);
    out_u32(out, 0);
    out_u32(out, 0);
}

void fmt_emit_macho64_arm64(struct Arm64* a, struct Out* out) {
    let code_off = 4096;
    let total_code = a.code_len + a.rodata_len;
    let seg_sz = align_up(code_off + total_code, 16384);
    let ncmds = 3;
    let sizeofcmds = 72 + 152 + 24;
    out_u32(out, (int)(u32)0xFEEDFACF);
    out_u32(out, 16777228);
    out_u32(out, 0);
    out_u32(out, 2);
    out_u32(out, ncmds);
    out_u32(out, sizeofcmds);
    out_u32(out, 1);
    out_u32(out, 0);
    macho_emit_pagezero(out);
    macho_emit_text_seg(out, code_off, total_code, seg_sz);
    out_u32(out, (int)(u32)0x80000028);
    out_u32(out, 24);
    out_u64(out, code_off + a.entry_off);
    out_u64(out, 0);
    out_zeros(out, code_off - out.len);
    out_copy_bytes(out, a.code, a.code_len);
    out_copy_bytes(out, a.rodata, a.rodata_len);
    out_zeros(out, seg_sz - out.len);
}

void fmt_emit_elf64_arm64(struct Arm64* a, struct Out* out) {
    let base = 4194304;
    let code_off = 4096;
    let file_sz = code_off + a.code_len + a.rodata_len;
    out_byte(out, 127); out_byte(out, 69); out_byte(out, 76); out_byte(out, 70);
    out_byte(out, 2); out_byte(out, 1); out_byte(out, 1); out_byte(out, 0);
    out_zeros(out, 8);
    out_u16(out, 2);
    out_u16(out, 183);
    out_u32(out, 1);
    out_u64(out, base + code_off + a.entry_off);
    out_u64(out, 64);
    out_u64(out, 0);
    out_u32(out, 0);
    out_u16(out, 64);
    out_u16(out, 56);
    out_u16(out, 1);
    out_u16(out, 0);
    out_u16(out, 0);
    out_u16(out, 0);
    out_u32(out, 1);
    out_u32(out, 5);
    out_u64(out, 0);
    out_u64(out, base);
    out_u64(out, base);
    out_u64(out, file_sz);
    out_u64(out, file_sz);
    out_u64(out, 4096);
    out_zeros(out, code_off - out.len);
    out_copy_bytes(out, a.code, a.code_len);
    out_copy_bytes(out, a.rodata, a.rodata_len);
}
