char* pe_import_name(int idx) {
    if (idx == 0) { return "GetCommandLineA"; }
    if (idx == 1) { return "GetStdHandle"; }
    if (idx == 2) { return "WriteFile"; }
    if (idx == 3) { return "ReadFile"; }
    if (idx == 4) { return "CreateFileA"; }
    if (idx == 5) { return "GetFileSizeEx"; }
    if (idx == 6) { return "CloseHandle"; }
    if (idx == 7) { return "VirtualAlloc"; }
    if (idx == 8) { return "ExitProcess"; }
    if (idx == 9) { return "LoadLibraryA"; }
    return "GetProcAddress";
}

int pe_import_name_len(int idx) {
    if (idx == 0) { return 15; }
    if (idx == 1) { return 12; }
    if (idx == 2) { return 9; }
    if (idx == 3) { return 8; }
    if (idx == 4) { return 11; }
    if (idx == 5) { return 13; }
    if (idx == 6) { return 11; }
    if (idx == 7) { return 12; }
    if (idx == 8) { return 11; }
    if (idx == 9) { return 12; }
    return 14;
}

int pe_hn_offset(int idx) {
    let off = 0;
    let i = 0;
    let steps = 0;
    while (steps < limit_ptr_depth()) {
        steps = steps + 1;
        if (i >= idx) {
            return off;
        }
        off = align_up(off + 2 + pe_import_name_len(i) + 1, 2);
        i = i + 1;
    }
    fail_steps("pe hn offset", limit_ptr_depth());
    return off;
}

void pe_emit_dos_coff_arch(struct Out* out, int machine) {
    out_byte(out, 77);
    out_byte(out, 90);
    out_zeros(out, 58);
    out_u32(out, 64);
    out_byte(out, 80);
    out_byte(out, 69);
    out_u16(out, 0);
    out_u16(out, machine);
    out_u16(out, 3);
    out_u32(out, 0);
    out_u32(out, 0);
    out_u32(out, 0);
    out_u16(out, 240);
    out_u16(out, 34);
}

void pe_emit_dos_coff(struct Out* out) {
    pe_emit_dos_coff_arch(out, 34404);
}

void pe_emit_opt_hdr_sub(struct Out* out, int entry_rva, int text_sz, int img_sz, int idt_rva, int iat_rva, int subsys) {
    out_u16(out, 523);
    out_byte(out, 1);
    out_byte(out, 0);
    out_u32(out, text_sz);
    out_u32(out, 0);
    out_u32(out, 0);
    out_u32(out, entry_rva);
    out_u32(out, 4096);
    out_u64(out, 5368709120);
    out_u32(out, 4096);
    out_u32(out, 512);
    out_u16(out, 6);
    out_u16(out, 0);
    out_u16(out, 0);
    out_u16(out, 0);
    out_u16(out, 6);
    out_u16(out, 0);
    out_u32(out, 0);
    out_u32(out, img_sz);
    out_u32(out, 512);
    out_u32(out, 0);
    out_u16(out, subsys);
    if (subsys == 10) { out_u16(out, 0); } else { out_u16(out, 352); }
    out_u64(out, 1048576);
    out_u64(out, 262144);
    out_u64(out, 1048576);
    out_u64(out, 4096);
    out_u32(out, 0);
    out_u32(out, 16);
    out_u64(out, 0);
    out_u32(out, idt_rva);
    if (idt_rva != 0) { out_u32(out, 40); } else { out_u32(out, 0); }
    out_zeros(out, 80);
    out_u32(out, iat_rva);
    if (iat_rva != 0) { out_u32(out, 96); } else { out_u32(out, 0); }
    out_zeros(out, 24);
}

void pe_emit_opt_hdr(struct Out* out, int entry_rva, int text_sz, int img_sz, int idt_rva, int iat_rva) {
    pe_emit_opt_hdr_sub(out, entry_rva, text_sz, img_sz, idt_rva, iat_rva, 3);
}

void pe_emit_sec_hdr(struct Out* out, char* name, int vsz, int rva, int rsz, int rptr, int ch) {
    let start = out.len;
    out_text(out, name);
    out_zeros(out, 8 - (out.len - start));
    out_u32(out, vsz);
    out_u32(out, rva);
    out_u32(out, rsz);
    out_u32(out, rptr);
    out_u32(out, 0);
    out_u32(out, 0);
    out_u16(out, 0);
    out_u16(out, 0);
    out_u32(out, ch);
}

void pe_emit_thunk_table(struct Out* out, int hn_base_rva) {
    let i = 0;
    let steps = 0;
    while (steps < limit_ptr_depth()) {
        steps = steps + 1;
        if (i >= 11) {
            out_u64(out, 0);
            return;
        }
        out_u64(out, hn_base_rva + pe_hn_offset(i));
        i = i + 1;
    }
    fail_steps("pe thunk table", limit_ptr_depth());
}

void pe_emit_hn_table(struct Out* out) {
    let i = 0;
    let steps = 0;
    while (steps < limit_ptr_depth()) {
        steps = steps + 1;
        if (i >= 11) {
            return;
        }
        out_u16(out, 0);
        out_text(out, pe_import_name(i));
        out_byte(out, 0);
        if ((out.len & 1) != 0) {
            out_byte(out, 0);
        }
        i = i + 1;
    }
    fail_steps("pe hn table", limit_ptr_depth());
}

void fmt_emit_pe64(struct X64* x, struct Out* out) {
    let text_rva = 4096;
    let text_vsz = x.code_len;
    let text_rsz = align_up(text_vsz, 512);
    let rdata_rva = align_up(text_rva + text_vsz, 4096);
    let ro_aligned = align_up(x.rodata_len, 16);
    let iat_rva = rdata_rva + ro_aligned;
    let ilt_rva = iat_rva + 96;
    let idt_rva = ilt_rva + 96;
    let dll_rva = idt_rva + 40;
    let hn_rva = dll_rva + 16;
    let rdata_vsz = ro_aligned + 96 + 96 + 40 + 16 + pe_hn_offset(11);
    let rdata_rsz = align_up(rdata_vsz, 512);
    let data_rva = align_up(rdata_rva + rdata_vsz, 4096);
    let data_vsz = 4096 + align_up(x.ast.bss_size, 4096);
    let img_sz = data_rva + data_vsz;

    x_patch_all(x, text_rva, rdata_rva, data_rva, iat_rva);

    pe_emit_dos_coff(out);
    pe_emit_opt_hdr(out, text_rva + x.entry_off, text_rsz, img_sz, idt_rva, iat_rva);
    pe_emit_sec_hdr(out, ".text", text_vsz, text_rva, text_rsz, 512, 1610612768);
    pe_emit_sec_hdr(out, ".rdata", rdata_vsz, rdata_rva, rdata_rsz, 512 + text_rsz, 1073741888);
    pe_emit_sec_hdr(out, ".data", data_vsz, data_rva, 512, 512 + text_rsz + rdata_rsz, -1073741760);

    out_zeros(out, 512 - out.len);
    out_copy_bytes(out, x.code, x.code_len);
    out_zeros(out, text_rsz - x.code_len);

    let rdata_start = out.len;
    out_copy_bytes(out, x.rodata, x.rodata_len);
    out_zeros(out, ro_aligned - x.rodata_len);
    pe_emit_thunk_table(out, hn_rva);
    pe_emit_thunk_table(out, hn_rva);
    out_u32(out, ilt_rva);
    out_u32(out, 0);
    out_u32(out, 0);
    out_u32(out, dll_rva);
    out_u32(out, iat_rva);
    out_zeros(out, 20);
    out_text(out, "KERNEL32.dll");
    out_zeros(out, 4);
    pe_emit_hn_table(out);
    out_zeros(out, rdata_rsz - (out.len - rdata_start));
    out_zeros(out, 512);
}

void fmt_emit_uefi_pe64(struct X64* x, struct Out* out) {
    let text_rva = 4096;
    let text_vsz = x.code_len;
    let text_rsz = align_up(text_vsz, 512);
    let rdata_rva = align_up(text_rva + text_vsz, 4096);
    let rdata_vsz = align_up(x.rodata_len + 1, 16);
    let rdata_rsz = align_up(rdata_vsz, 512);
    let data_rva = align_up(rdata_rva + rdata_vsz, 4096);
    let data_vsz = 4096 + align_up(x.ast.bss_size, 4096);
    let img_sz = data_rva + data_vsz;

    x_patch_all(x, text_rva, rdata_rva, data_rva, 0);

    pe_emit_dos_coff(out);
    pe_emit_opt_hdr_sub(out, text_rva + x.entry_off, text_rsz, img_sz, 0, 0, 10);
    pe_emit_sec_hdr(out, ".text", text_vsz, text_rva, text_rsz, 512, 1610612768);
    pe_emit_sec_hdr(out, ".rdata", rdata_vsz, rdata_rva, rdata_rsz, 512 + text_rsz, 1073741888);
    pe_emit_sec_hdr(out, ".data", data_vsz, data_rva, 512, 512 + text_rsz + rdata_rsz, -1073741760);

    out_zeros(out, 512 - out.len);
    out_copy_bytes(out, x.code, x.code_len);
    out_zeros(out, text_rsz - x.code_len);
    out_copy_bytes(out, x.rodata, x.rodata_len);
    out_zeros(out, rdata_rsz - x.rodata_len);
    out_zeros(out, 512);
}

void fmt_emit_uefi_pe64_arm64(struct Arm64* a, struct Out* out) {
    let text_rva = 4096;
    let text_vsz = a.code_len;
    let text_rsz = align_up(text_vsz, 512);
    let rdata_rva = align_up(text_rva + text_vsz, 4096);
    let rdata_vsz = align_up(a.rodata_len + 1, 16);
    let rdata_rsz = align_up(rdata_vsz, 512);
    let data_rva = align_up(rdata_rva + rdata_vsz, 4096);
    let data_vsz = 4096 + align_up(a.ast.bss_size, 4096);
    let img_sz = data_rva + data_vsz;

    a64_patch_fixups(a, text_rva, rdata_rva, data_rva);

    pe_emit_dos_coff_arch(out, 43620);
    pe_emit_opt_hdr_sub(out, text_rva + a.entry_off, text_rsz, img_sz, 0, 0, 10);
    pe_emit_sec_hdr(out, ".text", text_vsz, text_rva, text_rsz, 512, 1610612768);
    pe_emit_sec_hdr(out, ".rdata", rdata_vsz, rdata_rva, rdata_rsz, 512 + text_rsz, 1073741888);
    pe_emit_sec_hdr(out, ".data", data_vsz, data_rva, 512, 512 + text_rsz + rdata_rsz, -1073741760);

    out_zeros(out, 512 - out.len);
    out_copy_bytes(out, a.code, a.code_len);
    out_zeros(out, text_rsz - a.code_len);
    out_copy_bytes(out, a.rodata, a.rodata_len);
    out_zeros(out, rdata_rsz - a.rodata_len);
    out_zeros(out, 512);
}
