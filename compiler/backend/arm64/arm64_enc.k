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
    u64* fix_pos;
    u64* fix_kind;
    u64* fix_target;
    int fix_len;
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
    a.fix_pos = arena_words(arena, limit_fixups());
    a.fix_kind = arena_words(arena, limit_fixups());
    a.fix_target = arena_words(arena, limit_fixups());
    a.fix_len = 0;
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

void a64_movk(struct Arm64* a, int rd, int imm16, int hw) {
    let op = (u32)0xF2800000 | ((u32)(hw & 3) << (u32)21) | ((u32)(imm16 & 65535) << (u32)5) | (u32)(rd & 31);
    a64_u32(a, op);
}

void a64_mov_imm(struct Arm64* a, int rd, int val) {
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
    let op = (u32)0xAA0003E0 | ((u32)(rm & 31) << (u32)16) | (u32)(rd & 31);
    a64_u32(a, op);
}

void a64_alu_rr(struct Arm64* a, u32 base_op, int rd, int rn, int rm) {
    let op = base_op | ((u32)(rm & 31) << (u32)16) | ((u32)(rn & 31) << (u32)5) | (u32)(rd & 31);
    a64_u32(a, op);
}

void a64_add_imm(struct Arm64* a, int rd, int rn, int imm12) {
    let op = (u32)0x91000000 | ((u32)(imm12 & 4095) << (u32)10) | ((u32)(rn & 31) << (u32)5) | (u32)(rd & 31);
    a64_u32(a, op);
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

void a64_prologue(struct Arm64* a, int frame) {
    a64_u32(a, (u32)0xA9BF7BFD);
    a64_u32(a, (u32)0x910003FD);
    if (frame > 0) { a64_sub_imm(a, 31, 31, frame); }
}

void a64_epilogue(struct Arm64* a) {
    a64_u32(a, (u32)0x910003BF);
    a64_u32(a, (u32)0xA8C17BFD);
    a64_u32(a, (u32)0xD65F03C0);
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
