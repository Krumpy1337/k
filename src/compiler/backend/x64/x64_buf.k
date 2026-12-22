struct X64 {
    struct Ir* ir;
    struct Ast* ast;
    struct Tokens* tokens;
    struct Files* files;
    struct Out* err;
    int target;
    int had_error;
    int next_label;
    int return_label;
    int stack_depth;
    int entry_off;
    int main_fn;
    int last_push_rax;
    int trace_enabled;
    int loop_cond_lbl;
    int loop_end_lbl;
    int used_callee_mask;
    int used_xmm_mask;
    int xmm_save_off;
    int ro_f64_len;
    int inline_marked;
    int ra_nonleaf;
    int inl_fid;
    int inl_base_depth;
    int cur_frame;
    int cur_out_bytes;
    int cur_fn_start;
    int cur_fn_count;
    int fn_has_intrin;
    int fn_has_call;
    int frameless;
    int fn_has_xmm_local;
    int slot_in_rax;
    int slot_in_rax_end;

    u8* code;
    int code_len;
    int code_cap;

    u8* rodata;
    int rodata_len;
    int rodata_cap;

    u64* label_pos;
    u64* fn_pos;
    u64* rt_pos;

    u64* fix_off;
    u64* fix_kind;
    u64* fix_target;
    int fix_len;

    u64* ek_kind;
    u64* ek_id;
    u64* ek_flag;
    int ek_len;

    u64* sk_kind;
    u64* sk_a;
    u64* sk_b;
    int sk_len;

    u8* local_reg;
    u8* local_xmm;
    u64* local_slot;
    u8* local_addr;
    u64* local_uses;
    u32* local_first;
    u32* local_last;
    u64* ro_f64_bits;
    u32* ro_f64_off;
    u32* val_use;
    u8* val_skip;
    u32* val_slot;
    u8* val_reg;
    u64* blk_next;
    u64* blk_slot;
    u32* blk_weight;
    u32* blk_start;
    u64* arg_vals;

    u64* fn_inline;
    u8* fn_reach;
    u8* fn_emitted;
    u64* opt_tok_owner;
    u64* opt_edge_start;
    u64* opt_edge_fill;
    u64* opt_edge_to;
    u64* opt_work;
    int opt_work_len;
}

void x64_init_tables(struct X64* x, struct Arena* arena) {
    x.code_cap = limit_code_bytes();
    x.code = arena_bytes(arena, x.code_cap);
    x.code_len = 0;

    x.rodata_cap = limit_rodata_bytes();
    x.rodata = arena_bytes(arena, x.rodata_cap);
    x.rodata_len = 0;
    x.ro_f64_bits = arena_words(arena, 64);
    x.ro_f64_off = arena_u32s(arena, 64);
    x.ro_f64_len = 0;

    x.label_pos = arena_words(arena, limit_labels());
    x.fn_pos = arena_words(arena, limit_functions());
    x.rt_pos = arena_words(arena, 16);

    let fc = limit_fixups();
    x.fix_off = arena_words(arena, fc);
    x.fix_kind = arena_words(arena, fc);
    x.fix_target = arena_words(arena, fc);
    x.fix_len = 0;

    let fnc = limit_functions();
    x.fn_inline = arena_words(arena, fnc);
    x.fn_reach = arena_bytes(arena, fnc);
    x.fn_emitted = arena_bytes(arena, fnc);
    x.opt_tok_owner = arena_words(arena, limit_tokens());
    x.opt_edge_start = arena_words(arena, fnc + 1);
    x.opt_edge_fill = arena_words(arena, fnc);
    x.opt_edge_to = arena_words(arena, limit_exprs());
    x.opt_work = arena_words(arena, fnc);
    x.opt_work_len = 0;

    x.local_reg = arena_bytes(arena, limit_locals());
    x.local_xmm = arena_bytes(arena, limit_locals());
    x.local_slot = arena_words(arena, limit_locals());
    x.local_addr = arena_bytes(arena, limit_locals());
    x.local_uses = arena_words(arena, limit_locals());
    x.local_first = arena_u32s(arena, limit_locals());
    x.local_last = arena_u32s(arena, limit_locals());
    x.val_use = arena_u32s(arena, limit_ir_insts());
    x.val_skip = arena_bytes(arena, limit_ir_insts());
    x.val_slot = arena_u32s(arena, limit_ir_insts());
    x.val_reg = arena_bytes(arena, limit_ir_insts());
    x.blk_next = arena_words(arena, limit_ir_blocks());
    x.blk_slot = arena_words(arena, limit_ir_blocks());
    x.blk_weight = arena_u32s(arena, limit_ir_blocks());
    x.blk_start = arena_u32s(arena, limit_ir_blocks());
    x.arg_vals = arena_words(arena, 8);
}

void x64_init(struct X64* x, struct Arena* arena, struct Ast* ast, struct Tokens* tokens, struct Files* files, struct Out* err, int target) {
    x.ast = ast;
    x.tokens = tokens;
    x.files = files;
    x.err = err;
    x.target = target;
    x.had_error = 0;
    x.next_label = 0;
    x.return_label = 0;
    x.stack_depth = 0;
    x.entry_off = 0;
    x.main_fn = -1;
    x.last_push_rax = -1;
    x.trace_enabled = 0;
    x.loop_cond_lbl = -1;
    x.loop_end_lbl = -1;
    x.used_callee_mask = 0;
    x.used_xmm_mask = 0;
    x.xmm_save_off = 0;
    x.inline_marked = 0;
    x.ra_nonleaf = 0;
    x.inl_fid = -1;
    x.inl_base_depth = 0;

    x.cur_frame = 0;
    x.cur_out_bytes = 0;
    x.cur_fn_start = 0;
    x.cur_fn_count = 0;
    x.fn_has_intrin = 0;
    x.fn_has_call = 0;
    x64_init_tables(x, arena);

    let ec = limit_eval_stack();
    x.ek_kind = arena_words(arena, ec);
    x.ek_id = arena_words(arena, ec);
    x.ek_flag = arena_words(arena, ec);
    x.ek_len = 0;

    let sc = limit_parse_stack();
    x.sk_kind = arena_words(arena, sc);
    x.sk_a = arena_words(arena, sc);
    x.sk_b = arena_words(arena, sc);
    x.sk_len = 0;
}

void x_u8(struct X64* x, int v) {
    if (x.code_len >= x.code_cap) {
        fail_capacity("x64 code", x.code_cap);
    }
    x.code[x.code_len] = (u8)(v & 255);
    x.code_len = x.code_len + 1;
}

void x_u16(struct X64* x, int v) {
    x_u8(x, v & 255);
    x_u8(x, (v >> 8) & 255);
}

void x_u32(struct X64* x, int v) {
    x_u8(x, v & 255);
    x_u8(x, (v >> 8) & 255);
    x_u8(x, (v >> 16) & 255);
    x_u8(x, (v >> 24) & 255);
}

void x_u64(struct X64* x, int v) {
    x_u32(x, v);
    x_u32(x, (int)((u64)v >> (u64)32));
}

void x_patch_u32(struct X64* x, int off, int v) {
    x.code[off] = (u8)(v & 255);
    x.code[off + 1] = (u8)((v >> 8) & 255);
    x.code[off + 2] = (u8)((v >> 16) & 255);
    x.code[off + 3] = (u8)((v >> 24) & 255);
}

int x_fresh_label(struct X64* x) {
    if (x.next_label >= limit_labels()) {
        fail_capacity("x64 labels", limit_labels());
    }
    let id = x.next_label;
    x.label_pos[id] = (u64)0 - (u64)1;
    x.next_label = id + 1;
    return id;
}

void x_mark_label(struct X64* x, int id) {
    x.label_pos[id] = (u64)x.code_len;
    x.last_push_rax = -1;
    x.slot_in_rax_end = -1;
}

void x_add_fix(struct X64* x, int off, int kind, int target) {
    if (x.fix_len >= limit_fixups()) {
        fail_capacity("x64 fixups", limit_fixups());
    }
    let id = x.fix_len;
    x.fix_off[id] = (u64)off;
    x.fix_kind[id] = (u64)kind;
    x.fix_target[id] = (u64)target;
    x.fix_len = id + 1;
}

void x_ro_u8(struct X64* x, int v) {
    if (x.rodata_len >= x.rodata_cap) {
        fail_capacity("x64 rodata", x.rodata_cap);
    }
    x.rodata[x.rodata_len] = (u8)(v & 255);
    x.rodata_len = x.rodata_len + 1;
}

void x_ro_append_str(struct X64* x, u8* src, int s, int e, int fuel) {
    let at = s;
    let steps = 0;
    while (steps < fuel) {
        steps = steps + 1;
        if (at >= e) {
            x_ro_u8(x, 0);
            return;
        }
        if ((int)src[at] == 92) {
            x_ro_u8(x, escape_value((int)src[at + 1], 34));
            at = at + 2;
        } else {
            x_ro_u8(x, (int)src[at]);
            at = at + 1;
        }
    }
    fail_steps("x64 rodata str", fuel);
}

int x_add_str_tok(struct X64* x, int tok) {
    let off = x.rodata_len;
    let f = (int)x.tokens.file[tok];
    let s = (int)x.tokens.start[tok] + 1;
    let e = (int)x.tokens.end[tok] - 1;
    x_ro_append_str(x, file_source(x.files, f), s, e, e - s + 1);
    return off;
}

int x_str_len_tok(struct X64* x, int tok) {
    let f = (int)x.tokens.file[tok];
    let s = (int)x.tokens.start[tok] + 1;
    let e = (int)x.tokens.end[tok] - 1;
    return cg_str_byte_len_loop(file_source(x.files, f), s, e, e - s + 1);
}

void x_ro_text(struct X64* x, char* text) {
    let steps = 0;
    while (steps < limit_message_bytes()) {
        steps = steps + 1;
        if ((int)text[steps - 1] == 0) {
            return;
        }
        x_ro_u8(x, (int)text[steps - 1]);
    }
    fail_steps("x64 ro text", limit_message_bytes());
}

void x_ro_span(struct X64* x, u8* src, int start, int end, int fuel) {
    let at = start;
    let steps = 0;
    while (steps < fuel) {
        steps = steps + 1;
        if (at >= end) {
            return;
        }
        x_ro_u8(x, (int)src[at]);
        at = at + 1;
    }
    fail_steps("x64 ro span", fuel);
}

void x_ro_decimal(struct X64* x, int value) {
    let divisor = decimal_divisor(value, limit_number_digits());
    let rest = value;
    let steps = 0;
    while (steps < limit_number_digits()) {
        steps = steps + 1;
        if (divisor == 0) {
            return;
        }
        x_ro_u8(x, 48 + rest / divisor);
        rest = rest - rest / divisor * divisor;
        divisor = divisor / 10;
    }
    fail_steps("x64 ro dec", limit_number_digits());
}

int x_ro_assert_msg(struct X64* x, int tok) {
    let off = x.rodata_len;
    let f = (int)x.tokens.file[tok];
    let s = (int)x.tokens.start[tok];
    let ps = (int)x.files.path_start[f];
    let pl = (int)x.files.path_len[f];
    let line = lint_count_newlines(file_source(x.files, f), 0, s, s + 1) + 1;
    x_ro_text(x, "assertion failed at ");
    x_ro_span(x, x.files.paths, ps, ps + pl, pl + 1);
    x_ro_u8(x, 58);
    x_ro_decimal(x, line);
    x_ro_u8(x, 10);
    x_ro_u8(x, 0);
    return off;
}

int x_intern_ro_u64(struct X64* x, int bits) {
    let i = 0;
    for (_ in 0..64) {
        if (i >= x.ro_f64_len) { break; }
        if (x.ro_f64_bits[i] == (u64)bits) { return (int)x.ro_f64_off[i]; }
        i += 1;
    }
    for (_ in 0..8) {
        if ((x.rodata_len & 7) == 0) { break; }
        x_ro_u8(x, 0);
    }
    let off = x.rodata_len;
    let v = (u64)bits;
    for (b in 0..8) {
        x_ro_u8(x, (int)((v >> (u64)(b * 8)) & (u64)255));
    }
    if (x.ro_f64_len < 64) {
        x.ro_f64_bits[x.ro_f64_len] = (u64)bits;
        x.ro_f64_off[x.ro_f64_len] = (u32)off;
        x.ro_f64_len += 1;
    }
    return off;
}

int x_ro_trace_msg(struct X64* x, char* prefix, int ff, int fs, int fe) {
    let off = x.rodata_len;
    x_ro_text(x, prefix);
    x_ro_span(x, file_source(x.files, ff), fs, fe, fe - fs + 1);
    x_ro_u8(x, 10);
    x_ro_u8(x, 0);
    return off;
}

int x_intern_ro_u64(struct X64* x, int bits) {
    let i = 0;
    for (_ in 0..64) {
        if (i >= x.ro_f64_len) { break; }
        if (x.ro_f64_bits[i] == (u64)bits) { return (int)x.ro_f64_off[i]; }
        i += 1;
    }
    for (_ in 0..8) {
        if ((x.rodata_len & 7) == 0) { break; }
        x_ro_u8(x, 0);
    }
    let off = x.rodata_len;
    let v = (u64)bits;
    for (b in 0..8) {
        x_ro_u8(x, (int)((v >> (u64)(b * 8)) & (u64)255));
    }
    if (x.ro_f64_len < 64) {
        x.ro_f64_bits[x.ro_f64_len] = (u64)bits;
        x.ro_f64_off[x.ro_f64_len] = (u32)off;
        x.ro_f64_len += 1;
    }
    return off;
}

void x_patch_all(struct X64* x, int text_rva, int rodata_rva, int data_rva, int iat_rva) {
    let i = 0;
    let steps = 0;
    while (steps < limit_fixups()) {
        steps = steps + 1;
        if (i >= x.fix_len) {
            return;
        }
        let off = (int)x.fix_off[i];
        let kind = (int)x.fix_kind[i];
        let tgt = (int)x.fix_target[i];
        let pc = text_rva + off + 4;
        if (kind == 1) {
            x_patch_u32(x, off, (text_rva + (int)x.label_pos[tgt]) - pc);
        }
        if (kind == 2) {
            assert(tgt >= 0 && tgt < x.ast.fn_len);
            assert((int)x.fn_emitted[tgt] != 0);
            x_patch_u32(x, off, (text_rva + (int)x.fn_pos[tgt]) - pc);
        }
        if (kind == 3) {
            x_patch_u32(x, off, (rodata_rva + tgt) - pc);
        }
        if (kind == 4) {
            x_patch_u32(x, off, (text_rva + (int)x.rt_pos[tgt]) - pc);
        }
        if (kind == 5) {
            x_patch_u32(x, off, (iat_rva + tgt * 8) - pc);
        }
        if (kind == 6) {
            x_patch_u32(x, off, (data_rva + tgt) - pc);
        }
        i = i + 1;
    }
    fail_steps("x64 patch fixups", limit_fixups());
}
