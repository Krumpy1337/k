void out_u16(struct Out* out, int v) {
    out_byte(out, v & 255);
    out_byte(out, (v >> 8) & 255);
}

void out_u32(struct Out* out, int v) {
    out_byte(out, v & 255);
    out_byte(out, (v >> 8) & 255);
    out_byte(out, (v >> 16) & 255);
    out_byte(out, (v >> 24) & 255);
}

void out_u64(struct Out* out, int v) {
    out_u32(out, v);
    out_u32(out, (int)((u64)v >> (u64)32));
}

void out_zeros(struct Out* out, int count) {
    let i = 0;
    let steps = 0;
    while (steps < limit_output_bytes()) {
        steps = steps + 1;
        if (i >= count) {
            return;
        }
        out_byte(out, 0);
        i = i + 1;
    }
    fail_steps("out zeros", limit_output_bytes());
}

void out_copy_bytes(struct Out* out, u8* src, int count) {
    let i = 0;
    let steps = 0;
    while (steps < limit_output_bytes()) {
        steps = steps + 1;
        if (i >= count) {
            return;
        }
        out_byte(out, (int)src[i]);
        i = i + 1;
    }
    fail_steps("out copy", limit_output_bytes());
}

void elf_emit_phdr(struct Out* out, int flags, int foff, int vaddr, int fsz, int msz) {
    out_u32(out, 1);
    out_u32(out, flags);
    out_u64(out, foff);
    out_u64(out, vaddr);
    out_u64(out, vaddr);
    out_u64(out, fsz);
    out_u64(out, msz);
    out_u64(out, 4096);
}

void elf_emit_ehdr(struct Out* out, int entry_vaddr) {
    out_byte(out, 127);
    out_byte(out, 69);
    out_byte(out, 76);
    out_byte(out, 70);
    out_byte(out, 2);
    out_byte(out, 1);
    out_byte(out, 1);
    out_zeros(out, 9);
    out_u16(out, 2);
    out_u16(out, 62);
    out_u32(out, 1);
    out_u64(out, entry_vaddr);
    out_u64(out, 64);
    out_u64(out, 0);
    out_u32(out, 0);
    out_u16(out, 64);
    out_u16(out, 56);
    out_u16(out, 3);
    out_u16(out, 0);
    out_u16(out, 0);
    out_u16(out, 0);
}

void fmt_emit_elf64(struct X64* x, struct Out* out) {
    let base = 4194304;
    let text_off = 4096;
    let text_sz = x.code_len;
    let ro_off = align_up(text_off + text_sz, 4096);
    let ro_sz = x.rodata_len;
    if (ro_sz == 0) {
        ro_sz = 1;
    }
    let data_off = align_up(ro_off + ro_sz, 4096);
    let data_msz = 4096 + align_up(x.ast.bss_size, 4096);
    x_patch_all(x, text_off, ro_off, data_off, 0);

    elf_emit_ehdr(out, base + text_off + x.entry_off);
    elf_emit_phdr(out, 5, text_off, base + text_off, text_sz, text_sz);
    elf_emit_phdr(out, 4, ro_off, base + ro_off, ro_sz, ro_sz);
    elf_emit_phdr(out, 6, data_off, base + data_off, 0, data_msz);

    out_zeros(out, text_off - out.len);
    out_copy_bytes(out, x.code, text_sz);
    out_zeros(out, ro_off - out.len);
    if (x.rodata_len > 0) {
        out_copy_bytes(out, x.rodata, x.rodata_len);
    } else {
        out_byte(out, 0);
    }
}

void fmt_emit_kos_user_elf64(struct X64* x, struct Out* out) {
    let base = 1073741824;
    let text_off = 256;
    let text_sz = x.code_len;
    let ro_foff = align_up(text_off + text_sz, 16);
    let ro_sz = x.rodata_len;
    if (ro_sz == 0) { ro_sz = 1; }
    let ro_rva = 262144 + (ro_foff & 4095);
    let data_rva = 524288;
    let data_msz = 4096 + align_up(x.ast.bss_size, 4096);
    x_patch_all(x, text_off, ro_rva, data_rva, 0);

    elf_emit_ehdr(out, base + text_off + x.entry_off);
    elf_emit_phdr(out, 5, 0, base, text_off + text_sz, text_off + text_sz);
    elf_emit_phdr(out, 4, ro_foff, base + ro_rva, ro_sz, ro_sz);
    elf_emit_phdr(out, 6, 0, base + data_rva, 0, data_msz);

    out_zeros(out, text_off - out.len);
    out_copy_bytes(out, x.code, text_sz);
    out_zeros(out, ro_foff - out.len);
    if (x.rodata_len > 0) {
        out_copy_bytes(out, x.rodata, x.rodata_len);
    } else {
        out_byte(out, 0);
    }
}

void elf32_emit_ehdr(struct Out* out, int entry_vaddr) {
    out_byte(out, 127); out_byte(out, 69); out_byte(out, 76); out_byte(out, 70);
    out_byte(out, 1); out_byte(out, 1); out_byte(out, 1);
    out_zeros(out, 9);
    out_u16(out, 2);
    out_u16(out, 3);
    out_u32(out, 1);
    out_u32(out, entry_vaddr);
    out_u32(out, 52);
    out_u32(out, 0);
    out_u32(out, 0);
    out_u16(out, 52);
    out_u16(out, 32);
    out_u16(out, 3);
    out_u16(out, 0);
    out_u16(out, 0);
    out_u16(out, 0);
}

void elf32_emit_phdr(struct Out* out, int flags, int foff, int vaddr, int fsz, int msz) {
    out_u32(out, 1);
    out_u32(out, foff);
    out_u32(out, vaddr);
    out_u32(out, vaddr);
    out_u32(out, fsz);
    out_u32(out, msz);
    out_u32(out, flags);
    out_u32(out, 4096);
}

void kboot_emit_trampoline(struct Out* out, int pg_base, int stub_vaddr, int entry64_vaddr) {
    // Bytes 0..15: Multiboot1 header + NOP pad
    out_u32(out, 464367618);
    out_u32(out, 0);
    out_u32(out, 0 - 464367618);
    out_u32(out, 2425393296);
    // Bytes 16..39: GDT64 (null, code64, data64)
    out_u64(out, 0);
    out_u32(out, 65535);
    out_u32(out, 11508224);
    out_u32(out, 65535);
    out_u32(out, 11506176);
    // Bytes 40..47: GDTR (limit=23, base=stub_vaddr+16)
    out_u16(out, 23);
    out_u32(out, stub_vaddr + 16);
    out_u16(out, 0);
    // Bytes 48..: 32-bit Multiboot -> Long Mode entry
    out_byte(out, 250);
    out_byte(out, 191); out_u32(out, pg_base);
    out_byte(out, 184); out_u32(out, pg_base + 4099);
    out_byte(out, 137); out_byte(out, 7);
    out_byte(out, 184); out_u32(out, pg_base + 8195);
    out_byte(out, 137); out_byte(out, 135); out_u32(out, 4096);
    out_byte(out, 199); out_byte(out, 135); out_u32(out, 8192); out_u32(out, 131);
    out_byte(out, 199); out_byte(out, 135); out_u32(out, 8200); out_u32(out, 2097283);
    out_byte(out, 15); out_byte(out, 34); out_byte(out, 223);
    out_byte(out, 15); out_byte(out, 32); out_byte(out, 224);
    out_byte(out, 131); out_byte(out, 200); out_byte(out, 32);
    out_byte(out, 15); out_byte(out, 34); out_byte(out, 224);
    out_byte(out, 185); out_u32(out, -1073741696);
    out_byte(out, 15); out_byte(out, 50);
    out_byte(out, 13); out_u32(out, 256);
    out_byte(out, 15); out_byte(out, 48);
    out_byte(out, 15); out_byte(out, 32); out_byte(out, 192);
    out_byte(out, 13); out_u32(out, -2147483647);
    out_byte(out, 15); out_byte(out, 34); out_byte(out, 192);
    out_byte(out, 15); out_byte(out, 1); out_byte(out, 21); out_u32(out, stub_vaddr + 40);
    out_byte(out, 234); out_u32(out, stub_vaddr + 192); out_u16(out, 8);
    // Pad to offset 192: 64-bit Long Mode landing stub
    out_zeros(out, 192 - (out.len - 4096));
    out_byte(out, 102); out_byte(out, 184); out_u16(out, 16);
    out_byte(out, 142); out_byte(out, 216);
    out_byte(out, 142); out_byte(out, 192);
    out_byte(out, 142); out_byte(out, 208);
    out_byte(out, 72); out_byte(out, 188); out_u64(out, pg_base + 28672);
    out_byte(out, 233); out_u32(out, entry64_vaddr - (stub_vaddr + 217));
    out_zeros(out, 256 - (out.len - 4096));
}

void fmt_emit_krumpyos_elf(struct X64* x, struct Out* out) {
    let base = 1048576;
    let stub_off = 4096;
    let text_off = 4096 + 256;
    let text_sz = x.code_len;
    let ro_off = align_up(text_off + text_sz, 4096);
    let ro_sz = x.rodata_len;
    if (ro_sz == 0) {
        ro_sz = 1;
    }
    let bss_off = align_up(ro_off + ro_sz, 4096);
    let bss_msz = 28672 + align_up(x.ast.bss_size, 4096);
    x_patch_all(x, text_off, ro_off, bss_off + 24576, 0);

    elf32_emit_ehdr(out, base + stub_off + 48);
    elf32_emit_phdr(out, 5, stub_off, base + stub_off, 256 + text_sz, 256 + text_sz);
    elf32_emit_phdr(out, 4, ro_off, base + ro_off, ro_sz, ro_sz);
    elf32_emit_phdr(out, 6, bss_off, base + bss_off, 0, bss_msz);

    out_zeros(out, stub_off - out.len);
    kboot_emit_trampoline(out, base + bss_off, base + stub_off, base + text_off + x.entry_off);
    out_copy_bytes(out, x.code, text_sz);
    out_zeros(out, ro_off - out.len);
    if (x.rodata_len > 0) {
        out_copy_bytes(out, x.rodata, x.rodata_len);
    } else {
        out_byte(out, 0);
    }
}
