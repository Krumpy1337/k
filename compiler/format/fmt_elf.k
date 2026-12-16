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
