void macho_put_name16(struct Out* out, char* name) {
    let i = 0;
    let steps = 0;
    while (steps < limit_ptr_depth()) {
        steps += 1;
        if (i >= 16) { return; }
        let c = (int)name[i];
        if (c == 0) {
            out_zeros(out, 16 - i);
            return;
        }
        out_byte(out, c);
        i += 1;
    }
    fail_steps("macho name16", limit_ptr_depth());
}

void macho_put_cstr_pad(struct Out* out, char* s, int total) {
    let i = 0;
    let steps = 0;
    while (steps < limit_message_bytes()) {
        steps += 1;
        if (i >= total) { return; }
        let c = (int)s[i];
        if (c == 0) {
            out_zeros(out, total - i);
            return;
        }
        out_byte(out, c);
        i += 1;
    }
    fail_steps("macho cstr", limit_message_bytes());
}

void macho_out_u32_be(struct Out* out, u32 v) {
    out_byte(out, (int)sha256_shr(v, 24) & 255);
    out_byte(out, (int)sha256_shr(v, 16) & 255);
    out_byte(out, (int)sha256_shr(v, 8) & 255);
    out_byte(out, (int)v & 255);
}

void macho_out_u64_be(struct Out* out, int v) {
    let u = (u64)v;
    macho_out_u32_be(out, (u32)(u >> (u64)32));
    macho_out_u32_be(out, (u32)(u & (u64)0xFFFFFFFF));
}

void macho_emit_seg_hdr(struct Out* out, char* name, int vmaddr, int vmsz, int foff, int fsz, int prot, int nsects) {
    out_u32(out, 25);
    out_u32(out, 72 + nsects * 80);
    macho_put_name16(out, name);
    out_u64(out, vmaddr);
    out_u64(out, vmsz);
    out_u64(out, foff);
    out_u64(out, fsz);
    out_u32(out, prot);
    out_u32(out, prot);
    out_u32(out, nsects);
    out_u32(out, 0);
}

void macho_emit_text_seg(struct Out* out, int code_off, int code_sz, int seg_sz) {
    macho_emit_seg_hdr(out, "__TEXT", 4294967296, seg_sz, 0, seg_sz, 5, 1);
    macho_put_name16(out, "__text");
    macho_put_name16(out, "__TEXT");
    out_u64(out, 4294967296 + code_off);
    out_u64(out, code_sz);
    out_u32(out, code_off);
    out_u32(out, 2);
    out_u32(out, 0);
    out_u32(out, 0);
    out_u32(out, (int)(u32)0x80000400);
    out_u32(out, 0);
    out_u32(out, 0);
    out_u32(out, 0);
}

void macho_emit_dyld_cmds(struct Out* out, int entry_file_off, int text_seg_sz, int cs_sz) {
    out_u32(out, (int)(u32)0x80000022);
    out_u32(out, 48);
    out_zeros(out, 40);
    out_u32(out, 2);
    out_u32(out, 24);
    out_zeros(out, 16);
    out_u32(out, 11);
    out_u32(out, 80);
    out_zeros(out, 72);
    out_u32(out, 14);
    out_u32(out, 32);
    out_u32(out, 12);
    macho_put_cstr_pad(out, "/usr/lib/dyld", 20);
    out_u32(out, 50);
    out_u32(out, 24);
    out_u32(out, 1);
    out_u32(out, (int)(u32)0x000B0000);
    out_u32(out, (int)(u32)0x000B0000);
    out_u32(out, 0);
    out_u32(out, (int)(u32)0x80000028);
    out_u32(out, 24);
    out_u64(out, entry_file_off);
    out_u64(out, 0);
    out_u32(out, 12);
    out_u32(out, 56);
    out_u32(out, 24);
    out_u32(out, 2);
    out_u32(out, (int)(u32)0x051F0000);
    out_u32(out, (int)(u32)0x00010000);
    macho_put_cstr_pad(out, "/usr/lib/libSystem.B.dylib", 32);
    out_u32(out, 29);
    out_u32(out, 16);
    out_u32(out, text_seg_sz);
    out_u32(out, cs_sz);
}

void macho_emit_codesig(struct Arm64* a, struct Out* out, int text_seg_sz, int cs_sz) {
    let n_slots = text_seg_sz / 4096;
    let cd_sz = 94 + n_slots * 32;
    macho_out_u32_be(out, (u32)0xFADE0CC0);
    macho_out_u32_be(out, (u32)(20 + cd_sz));
    macho_out_u32_be(out, (u32)1);
    macho_out_u32_be(out, (u32)0);
    macho_out_u32_be(out, (u32)20);
    macho_out_u32_be(out, (u32)0xFADE0C02);
    macho_out_u32_be(out, (u32)cd_sz);
    macho_out_u32_be(out, (u32)0x00020400);
    macho_out_u32_be(out, (u32)0x00020002);
    macho_out_u32_be(out, (u32)94);
    macho_out_u32_be(out, (u32)88);
    macho_out_u32_be(out, (u32)0);
    macho_out_u32_be(out, (u32)n_slots);
    macho_out_u32_be(out, (u32)text_seg_sz);
    out_byte(out, 32);
    out_byte(out, 2);
    out_byte(out, 0);
    out_byte(out, 12);
    macho_out_u32_be(out, (u32)0);
    macho_out_u32_be(out, (u32)0);
    macho_out_u32_be(out, (u32)0);
    macho_out_u32_be(out, (u32)0);
    macho_out_u64_be(out, 0);
    macho_out_u64_be(out, 0);
    macho_out_u64_be(out, text_seg_sz);
    macho_out_u64_be(out, 1);
    macho_put_cstr_pad(out, "k_bin", 6);
    let i = 0;
    let steps = 0;
    while (steps < limit_structs()) {
        steps += 1;
        if (i >= n_slots) {
            out_zeros(out, cs_sz - (20 + cd_sz));
            return;
        }
        sha256_page_4k(out.bytes, i * 4096, a.sha_w, a.sha_pad, a.sha_dig);
        out_copy_bytes(out, a.sha_dig, 32);
        i += 1;
    }
    fail_steps("macho codesig", limit_structs());
}

void fmt_emit_macho64_arm64(struct Arm64* a, struct Out* out) {
    let code_off = 4096;
    let total_code = a.code_len + a.rodata_len;
    let seg_sz = align_up(code_off + total_code, 16384);
    let n_slots = seg_sz / 4096;
    let cs_sz = align_up(20 + 94 + n_slots * 32, 16);
    let sizeofcmds = 600;
    out_u32(out, (int)(u32)0xFEEDFACF);
    out_u32(out, 16777228);
    out_u32(out, 0);
    out_u32(out, 2);
    out_u32(out, 11);
    out_u32(out, sizeofcmds);
    out_u32(out, (int)(u32)0x00200085);
    out_u32(out, 0);
    macho_emit_seg_hdr(out, "__PAGEZERO", 0, 4294967296, 0, 0, 0, 0);
    macho_emit_text_seg(out, code_off, total_code, seg_sz);
    macho_emit_seg_hdr(out, "__LINKEDIT", 4294967296 + seg_sz, align_up(cs_sz, 16384), seg_sz, cs_sz, 1, 0);
    macho_emit_dyld_cmds(out, code_off + a.entry_off, seg_sz, cs_sz);
    out_zeros(out, code_off - out.len);
    out_copy_bytes(out, a.code, a.code_len);
    out_copy_bytes(out, a.rodata, a.rodata_len);
    out_zeros(out, seg_sz - out.len);
    macho_emit_codesig(a, out, seg_sz, cs_sz);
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
