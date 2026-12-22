struct Arm64 {
    struct Ir* ir;
    struct Ast* ast;
    struct Tokens* tokens;
    struct Files* files;
    struct Out* err;
    int target;
    u8* code;
    int code_len;
    int code_cap;
    u8* rodata;
    int rodata_len;
    int rodata_cap;
    u64* fn_pos;
    u64* blk_pos;
    u64* blk_next;
    u64* blk_slot;
    u64* fix_pos;
    u64* fix_kind;
    u64* fix_target;
    int fix_len;
    u8* local_reg;
    u64* local_slot;
    u8* local_addr;
    u64* local_uses;
    u32* local_first;
    u32* local_last;
    u32* val_use;
    u8* val_skip;
    u32* val_slot;
    u8* val_reg;
    u32* blk_weight;
    u32* blk_start;
    u64* reg_end;
    u8* fn_reach;
    u64* fn_q;
    u64* rt_pos;
    u64* sha_w;
    u8* sha_pad;
    u8* sha_dig;
    int cur_frame;
    int cur_saved;
    int cur_fsaved;
    int cur_fbase;
    int cur_is_leaf;
    int cur_spill_base;
    int cur_out_bytes;
    int has_print;
    int entry_off;
    int rt_print_off;
    int main_fn;
    int had_error;
}

void a64_init(struct Arm64* a, struct Arena* arena, struct Ir* ir, struct Tokens* tokens, struct Out* err, int target) {
    a.ir = ir;
    a.ast = ir.ast;
    a.tokens = tokens;
    a.files = ir.files;
    a.err = err;
    a.target = target;
    a.code_cap = limit_code_bytes();
    a.code = arena_bytes(arena, a.code_cap);
    a.code_len = 0;
    a.rodata_cap = limit_rodata_bytes();
    a.rodata = arena_bytes(arena, a.rodata_cap);
    a.rodata_len = 0;
    a.fn_pos = arena_words(arena, limit_functions());
    a.blk_pos = arena_words(arena, limit_ir_blocks());
    a.blk_next = arena_words(arena, limit_ir_blocks());
    a.blk_slot = arena_words(arena, limit_ir_blocks());
    a.fix_pos = arena_words(arena, limit_fixups());
    a.fix_kind = arena_words(arena, limit_fixups());
    a.fix_target = arena_words(arena, limit_fixups());
    a.fix_len = 0;
    a.local_reg = arena_bytes(arena, limit_locals());
    a.local_slot = arena_words(arena, limit_locals());
    a.local_addr = arena_bytes(arena, limit_locals());
    a.local_uses = arena_words(arena, limit_locals());
    a.local_first = arena_u32s(arena, limit_locals());
    a.local_last = arena_u32s(arena, limit_locals());
    a.val_use = arena_u32s(arena, limit_ir_insts());
    a.val_skip = arena_bytes(arena, limit_ir_insts());
    a.val_slot = arena_u32s(arena, limit_ir_insts());
    a.val_reg = arena_bytes(arena, limit_ir_insts());
    a.blk_weight = arena_u32s(arena, limit_ir_blocks());
    a.blk_start = arena_u32s(arena, limit_ir_blocks());
    a.reg_end = arena_words(arena, 16);
    a.fn_reach = arena_bytes(arena, limit_functions());
    a.fn_q = arena_words(arena, limit_functions());
    a.rt_pos = arena_words(arena, 16);
    a.sha_w = arena_words(arena, 80);
    a.sha_pad = arena_bytes(arena, 64);
    a.sha_dig = arena_bytes(arena, 32);
    a.cur_frame = 0;
    a.cur_saved = 0;
    a.cur_fsaved = 0;
    a.cur_fbase = 8;
    a.cur_is_leaf = 0;
    a.cur_spill_base = 0;
    a.cur_out_bytes = 0;
    a.has_print = 0;
    a.entry_off = 0;
    a.rt_print_off = 0;
    a.main_fn = -1;
    a.had_error = 0;
}

void a64_u32(struct Arm64* a, u32 insn) {
    if (a.code_len + 4 > a.code_cap) { fail_capacity("arm64 code", a.code_cap); }
    let v = (int)insn;
    a.code[a.code_len] = (u8)(v & 255);
    a.code[a.code_len + 1] = (u8)((v >> 8) & 255);
    a.code[a.code_len + 2] = (u8)((v >> 16) & 255);
    a.code[a.code_len + 3] = (u8)((v >> 24) & 255);
    a.code_len += 4;
}

void a64_patch_u32(struct Arm64* a, int off, u32 insn) {
    let v = (int)insn;
    a.code[off] = (u8)(v & 255);
    a.code[off + 1] = (u8)((v >> 8) & 255);
    a.code[off + 2] = (u8)((v >> 16) & 255);
    a.code[off + 3] = (u8)((v >> 24) & 255);
}

void a64_add_fix(struct Arm64* a, int pos, int kind, int target) {
    if (a.fix_len >= limit_fixups()) { fail_capacity("arm64 fixups", limit_fixups()); }
    a.fix_pos[a.fix_len] = (u64)pos;
    a.fix_kind[a.fix_len] = (u64)kind;
    a.fix_target[a.fix_len] = (u64)target;
    a.fix_len += 1;
}

void a64_movz(struct Arm64* a, int rd, int imm16, int hw) {
    let op = (u32)0xD2800000 | ((u32)(hw & 3) << (u32)21) | ((u32)(imm16 & 65535) << (u32)5) | (u32)(rd & 31);
    a64_u32(a, op);
}

void a64_movn(struct Arm64* a, int rd, int imm16, int hw) {
    let op = (u32)0x92800000 | ((u32)(hw & 3) << (u32)21) | ((u32)(imm16 & 65535) << (u32)5) | (u32)(rd & 31);
    a64_u32(a, op);
}

void a64_movk(struct Arm64* a, int rd, int imm16, int hw) {
    let op = (u32)0xF2800000 | ((u32)(hw & 3) << (u32)21) | ((u32)(imm16 & 65535) << (u32)5) | (u32)(rd & 31);
    a64_u32(a, op);
}

void a64_mov_imm(struct Arm64* a, int rd, int val) {
    if (val < 0 && val >= -65536) {
        a64_movn(a, rd, (~val) & 65535, 0);
        return;
    }
    let u = (u64)val;
    a64_movz(a, rd, (int)(u & (u64)65535), 0);
    let h1 = (int)((u >> (u64)16) & (u64)65535);
    let h2 = (int)((u >> (u64)32) & (u64)65535);
    let h3 = (int)((u >> (u64)48) & (u64)65535);
    if (h1 != 0) { a64_movk(a, rd, h1, 1); }
    if (h2 != 0) { a64_movk(a, rd, h2, 2); }
    if (h3 != 0) { a64_movk(a, rd, h3, 3); }
}

void a64_mov_rr(struct Arm64* a, int rd, int rm) {
    if (rd == rm) { return; }
    let op = (u32)0xAA0003E0 | ((u32)(rm & 31) << (u32)16) | (u32)(rd & 31);
    a64_u32(a, op);
}

void a64_alu_rr(struct Arm64* a, u32 base_op, int rd, int rn, int rm) {
    let op = base_op | ((u32)(rm & 31) << (u32)16) | ((u32)(rn & 31) << (u32)5) | (u32)(rd & 31);
    a64_u32(a, op);
}

void a64_msub(struct Arm64* a, int rd, int rn, int rm, int ra) {
    let op = (u32)0x9B008000 | ((u32)(rm & 31) << (u32)16) | ((u32)(ra & 31) << (u32)10) | ((u32)(rn & 31) << (u32)5) | (u32)(rd & 31);
    a64_u32(a, op);
}

void a64_cmp_rr(struct Arm64* a, int rn, int rm) {
    let op = (u32)0xEB00001F | ((u32)(rm & 31) << (u32)16) | ((u32)(rn & 31) << (u32)5);
    a64_u32(a, op);
}

void a64_cmp_imm(struct Arm64* a, int rn, int imm12) {
    let op = (u32)0xF100001F | ((u32)(imm12 & 4095) << (u32)10) | ((u32)(rn & 31) << (u32)5);
    a64_u32(a, op);
}

void a64_add_imm(struct Arm64* a, int rd, int rn, int imm12) {
    let op = (u32)0x91000000 | ((u32)(imm12 & 4095) << (u32)10) | ((u32)(rn & 31) << (u32)5) | (u32)(rd & 31);
    a64_u32(a, op);
}

void a64_add_lsl(struct Arm64* a, int rd, int rn, int rm, int shift) {
    let op = (u32)0x8B000000 | ((u32)(rm & 31) << (u32)16) | ((u32)(shift & 63) << (u32)10) | ((u32)(rn & 31) << (u32)5) | (u32)(rd & 31);
    a64_u32(a, op);
}

void a64_ldr_idx(struct Arm64* a, int rt, int rn, int rm, int sz, int scaled) {
    let base = (u32)0xF8606800;
    if (sz == 1) { base = (u32)0x38606800; }
    if (sz == 2) { base = (u32)0x78606800; }
    if (sz == 4) { base = (u32)0xB8606800; }
    if (scaled != 0 && sz > 1) { base = base | (u32)0x00001000; }
    a64_u32(a, base | ((u32)(rm & 31) << (u32)16) | ((u32)(rn & 31) << (u32)5) | (u32)(rt & 31));
}

void a64_str_idx(struct Arm64* a, int rt, int rn, int rm, int sz, int scaled) {
    let base = (u32)0xF8206800;
    if (sz == 1) { base = (u32)0x38206800; }
    if (sz == 2) { base = (u32)0x78206800; }
    if (sz == 4) { base = (u32)0xB8206800; }
    if (scaled != 0 && sz > 1) { base = base | (u32)0x00001000; }
    a64_u32(a, base | ((u32)(rm & 31) << (u32)16) | ((u32)(rn & 31) << (u32)5) | (u32)(rt & 31));
}

void a64_lsl_imm(struct Arm64* a, int rd, int rn, int k) {
    if (k == 0) { a64_mov_rr(a, rd, rn); return; }
    let immr = (64 - k) & 63;
    let imms = (63 - k) & 63;
    let op = (u32)0xD3400000 | ((u32)immr << (u32)16) | ((u32)imms << (u32)10) | ((u32)(rn & 31) << (u32)5) | (u32)(rd & 31);
    a64_u32(a, op);
}

void a64_lsr_imm(struct Arm64* a, int rd, int rn, int k) {
    if (k == 0) { a64_mov_rr(a, rd, rn); return; }
    let op = (u32)0xD340FC00 | ((u32)(k & 63) << (u32)16) | ((u32)(rn & 31) << (u32)5) | (u32)(rd & 31);
    a64_u32(a, op);
}

void a64_asr_imm(struct Arm64* a, int rd, int rn, int k) {
    if (k == 0) { a64_mov_rr(a, rd, rn); return; }
    let op = (u32)0x9340FC00 | ((u32)(k & 63) << (u32)16) | ((u32)(rn & 31) << (u32)5) | (u32)(rd & 31);
    a64_u32(a, op);
}

int a64_mask_run_bits(int mask) {
    if (mask == 0 || mask == -1) { return -1; }
    let lo = 0;
    for (k in 0..64) {
        if (((mask >> k) & 1) != 0) { lo = k; break; }
    }
    let run = mask >> lo;
    if (lo > 0) { run = run & ((1 << (64 - lo)) - 1); }
    let len = 0;
    for (k in 0..64) {
        if (((run >> k) & 1) == 0) { break; }
        len = k + 1;
    }
    if (len < 64 && run != (1 << len) - 1) { return -1; }
    return (((64 - lo) & 63) << 6) | (len - 1);
}

bool a64_and_mask_imm(struct Arm64* a, u32 base_op, int rd, int rn, int mask) {
    let bits = a64_mask_run_bits(mask);
    if (bits < 0) { return false; }
    a64_u32(a, base_op | ((u32)bits << (u32)10) | ((u32)(rn & 31) << (u32)5) | (u32)(rd & 31));
    return true;
}

void a64_sub_imm(struct Arm64* a, int rd, int rn, int imm12) {
    let op = (u32)0xD1000000 | ((u32)(imm12 & 4095) << (u32)10) | ((u32)(rn & 31) << (u32)5) | (u32)(rd & 31);
    a64_u32(a, op);
}

void a64_ldr_sp(struct Arm64* a, int rt, int off) {
    let idx = (off / 8) & 4095;
    let op = (u32)0xF94003E0 | ((u32)idx << (u32)10) | (u32)(rt & 31);
    a64_u32(a, op);
}

void a64_str_sp(struct Arm64* a, int rt, int off) {
    let idx = (off / 8) & 4095;
    let op = (u32)0xF90003E0 | ((u32)idx << (u32)10) | (u32)(rt & 31);
    a64_u32(a, op);
}

void a64_stp_sp(struct Arm64* a, int rt1, int rt2, int off) {
    let imm7 = (off / 8) & 127;
    let op = (u32)0xA90003E0 | ((u32)imm7 << (u32)15) | ((u32)(rt2 & 31) << (u32)10) | (u32)(rt1 & 31);
    a64_u32(a, op);
}

void a64_ldp_sp(struct Arm64* a, int rt1, int rt2, int off) {
    let imm7 = (off / 8) & 127;
    let op = (u32)0xA94003E0 | ((u32)imm7 << (u32)15) | ((u32)(rt2 & 31) << (u32)10) | (u32)(rt1 & 31);
    a64_u32(a, op);
}

void a64_b_cond(struct Arm64* a, int cond, int tgt_blk) {
    a64_add_fix(a, a.code_len, 6, tgt_blk);
    a64_u32(a, (u32)0x54000000 | (u32)(cond & 15));
}

void a64_svc(struct Arm64* a, int imm16) {
    let op = (u32)0xD4000001 | ((u32)(imm16 & 65535) << (u32)5);
    a64_u32(a, op);
}

void a64_ldr_reg(struct Arm64* a, int rt, int rn, int sz) {
    let base = (u32)0xF9400000;
    if (sz == 1) { base = (u32)0x39400000; }
    if (sz == 2) { base = (u32)0x79400000; }
    if (sz == 4) { base = (u32)0xB9400000; }
    a64_u32(a, base | ((u32)(rn & 31) << (u32)5) | (u32)(rt & 31));
}

void a64_str_reg(struct Arm64* a, int rt, int rn, int sz) {
    let base = (u32)0xF9000000;
    if (sz == 1) { base = (u32)0x39000000; }
    if (sz == 2) { base = (u32)0x79000000; }
    if (sz == 4) { base = (u32)0xB9000000; }
    a64_u32(a, base | ((u32)(rn & 31) << (u32)5) | (u32)(rt & 31));
}

int a64_intern_str(struct Arm64* a, int tok) {
    let off = a.rodata_len;
    let f = (int)a.tokens.file[tok];
    let st = (int)a.tokens.start[tok] + 1;
    let en = (int)a.tokens.end[tok] - 1;
    let src = file_source(a.files, f);
    let p = st;
    let steps = 0;
    while (steps < limit_message_bytes()) {
        steps += 1;
        if (p >= en) {
            a.rodata[a.rodata_len] = (u8)0;
            a.rodata_len += 1;
            return off;
        }
        let ch = (int)src[p];
        if (ch == 92 && p + 1 < en) {
            ch = escape_value((int)src[p + 1], 34);
            p += 2;
        } else {
            p += 1;
        }
        if (a.rodata_len + 2 >= a.rodata_cap) { fail_capacity("arm64 rodata", a.rodata_cap); }
        a.rodata[a.rodata_len] = (u8)ch;
        a.rodata_len += 1;
    }
    fail_steps("a64 intern str", limit_message_bytes());
    return off;
}

void a64_ldr_sp_any(struct Arm64* a, int rt, int off) {
    if (off >= 0 && off < 32760 && (off & 7) == 0) {
        a64_ldr_sp(a, rt, off);
        return;
    }
    a64_add_imm(a, 17, 31, 0);
    a64_mov_imm(a, 16, off);
    a64_alu_rr(a, (u32)0x8B000000, 17, 17, 16);
    a64_ldr_reg(a, rt, 17, 8);
}

void a64_str_sp_any(struct Arm64* a, int rt, int off) {
    if (off >= 0 && off < 32760 && (off & 7) == 0) {
        a64_str_sp(a, rt, off);
        return;
    }
    a64_add_imm(a, 17, 31, 0);
    a64_mov_imm(a, 16, off);
    a64_alu_rr(a, (u32)0x8B000000, 17, 17, 16);
    a64_str_reg(a, rt, 17, 8);
}

void a64_add_sp_any(struct Arm64* a, int rd, int off) {
    if (off >= 0 && off <= 4095) {
        a64_add_imm(a, rd, 31, off);
        return;
    }
    a64_add_imm(a, rd, 31, 0);
    a64_mov_imm(a, 17, off);
    a64_alu_rr(a, (u32)0x8B000000, rd, rd, 17);
}

void a64_ldr_mem_sz(struct Arm64* a, int rt, int rn, int sz, bool is_signed) {
    if (sz == 4 && is_signed) {
        a64_u32(a, (u32)0xB9800000 | ((u32)(rn & 31) << (u32)5) | (u32)(rt & 31));
        return;
    }
    a64_ldr_reg(a, rt, rn, sz);
}

void a64_ldr_idx_sz(struct Arm64* a, int rt, int rn, int rm, int sz, int scaled, bool is_signed) {
    if (sz == 4 && is_signed) {
        let base = (u32)0xB8A06800;
        if (scaled != 0) { base = base | (u32)0x00001000; }
        a64_u32(a, base | ((u32)(rm & 31) << (u32)16) | ((u32)(rn & 31) << (u32)5) | (u32)(rt & 31));
        return;
    }
    a64_ldr_idx(a, rt, rn, rm, sz, scaled);
}

void a64_adrp_add(struct Arm64* a, int rd, int kind, int tgt) {
    a64_add_fix(a, a.code_len, kind, tgt);
    a64_u32(a, (u32)0x90000000 | (u32)(rd & 31));
    a64_u32(a, (u32)0x91000000 | ((u32)(rd & 31) << (u32)5) | (u32)(rd & 31));
}

void a64_blr(struct Arm64* a, int rn) {
    a64_u32(a, (u32)0xD63F0000 | ((u32)(rn & 31) << (u32)5));
}

void a64_fmov_dx(struct Arm64* a, int dd, int xn) {
    a64_u32(a, (u32)0x9E670000 | ((u32)(xn & 31) << (u32)5) | (u32)(dd & 31));
}

void a64_fmov_xd(struct Arm64* a, int xd, int dn) {
    a64_u32(a, (u32)0x9E660000 | ((u32)(dn & 31) << (u32)5) | (u32)(xd & 31));
}

void a64_fop_dd(struct Arm64* a, u32 base_op, int dd, int dn, int dm) {
    a64_u32(a, base_op | ((u32)(dm & 31) << (u32)16) | ((u32)(dn & 31) << (u32)5) | (u32)(dd & 31));
}

void a64_fcmp(struct Arm64* a, int dn, int dm) {
    a64_u32(a, (u32)0x1E602000 | ((u32)(dm & 31) << (u32)16) | ((u32)(dn & 31) << (u32)5));
}

void a64_ro_text(struct Arm64* a, char* msg) {
    let i = 0;
    let steps = 0;
    while (steps < limit_message_bytes()) {
        steps += 1;
        if ((int)msg[i] == 0) { return; }
        if (a.rodata_len + 4 >= a.rodata_cap) { fail_capacity("arm64 rodata", a.rodata_cap); }
        a.rodata[a.rodata_len] = (u8)msg[i];
        a.rodata_len += 1;
        i += 1;
    }
    fail_steps("a64 ro text", limit_message_bytes());
}

int a64_ro_assert_msg(struct Arm64* a, int tok) {
    let off = a.rodata_len;
    let f = (int)a.tokens.file[tok];
    let s = (int)a.tokens.start[tok];
    let ps = (int)a.files.path_start[f];
    let pl = (int)a.files.path_len[f];
    let line = lint_count_newlines(file_source(a.files, f), 0, s, s + 1) + 1;
    a64_ro_text(a, "assertion failed at ");
    a64_ro_span(a, a.files.paths, ps, ps + pl);
    a.rodata[a.rodata_len] = (u8)58; a.rodata_len += 1;
    a64_ro_dec(a, line);
    a.rodata[a.rodata_len] = (u8)10; a.rodata_len += 1;
    a.rodata[a.rodata_len] = (u8)0; a.rodata_len += 1;
    return off;
}

void a64_ro_span(struct Arm64* a, u8* src, int s, int e) {
    let p = s;
    let steps = 0;
    while (steps < limit_message_bytes()) {
        steps += 1;
        if (p >= e) { return; }
        if (a.rodata_len + 4 >= a.rodata_cap) { fail_capacity("arm64 rodata", a.rodata_cap); }
        a.rodata[a.rodata_len] = src[p];
        a.rodata_len += 1;
        p += 1;
    }
    fail_steps("a64 ro span", limit_message_bytes());
}

void a64_ro_dec(struct Arm64* a, int value) {
    let div = decimal_divisor(value, limit_number_digits());
    let rest = value;
    let steps = 0;
    while (steps < limit_number_digits()) {
        steps += 1;
        if (div == 0) { return; }
        if (a.rodata_len + 4 >= a.rodata_cap) { fail_capacity("arm64 rodata", a.rodata_cap); }
        a.rodata[a.rodata_len] = (u8)(48 + rest / div);
        a.rodata_len += 1;
        rest = rest - rest / div * div;
        div = div / 10;
    }
    fail_steps("a64 ro dec", limit_number_digits());
}
