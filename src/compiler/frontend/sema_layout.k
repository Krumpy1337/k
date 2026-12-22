struct Sema {
    struct Ast* ast;
    struct Tokens* tokens;
    struct Files* files;
    struct Out* err;
    int had_error;
    int cur_fn;
    int scope_depth;
    int frame_bytes;
    int const_done;
    int loop_depth;
    int break_depth;

    u64* wk_kind;
    u64* wk_id;
    u64* wk_extra;
    int wk_len;

    u64* stk_kind;
    u64* stk_id;
    u64* stk_scope;
    int stk_len;

    u32* fn_ht;
    u32* gl_ht;
    u32* cn_ht;
    int ht_ready;
}

void sema_init(struct Sema* s, struct Arena* arena, struct Ast* ast, struct Tokens* tokens, struct Files* files, struct Out* err) {
    s.ast = ast;
    s.tokens = tokens;
    s.files = files;
    s.err = err;
    s.had_error = 0;
    s.cur_fn = -1;
    s.scope_depth = 0;
    s.frame_bytes = 0;
    s.const_done = 0;

    let ec = limit_eval_stack();
    s.wk_kind = arena_words(arena, ec);
    s.wk_id = arena_words(arena, ec);
    s.wk_extra = arena_words(arena, ec);
    s.wk_len = 0;

    let sc = limit_parse_stack();
    s.stk_kind = arena_words(arena, sc);
    s.stk_id = arena_words(arena, sc);
    s.stk_scope = arena_words(arena, sc);
    s.stk_len = 0;

    s.fn_ht = arena_u32s(arena, 16384);
    s.gl_ht = arena_u32s(arena, 8192);
    s.cn_ht = arena_u32s(arena, 16384);
    s.ht_ready = 0;
}

int sema_hash_span(struct Files* files, int fid, int st, int en) {
    let src = file_source(files, fid);
    let h = 216613626;
    let i = st;
    for (_ in 0..limit_message_bytes()) {
        if (i >= en) { return h & 0x7FFFFFFF; }
        h = (h ^ (int)src[i]) * 16777619;
        i += 1;
    }
    return h & 0x7FFFFFFF;
}

void sema_ht_zero(u32* ht, int n) {
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_blocks()) {
        steps += 1;
        if (i >= n) { return; }
        ht[i] = (u32)0;
        i += 1;
    }
    fail_steps("sema ht zero", limit_ir_blocks());
}

void sema_ht_insert(struct Sema* s, u32* ht, int mask, int kind, int idx, int f, int st, int en) {
    let slot = sema_hash_span(s.files, f, st, en) & mask;
    for (_ in 0..limit_message_bytes()) {
        let cur = (int)ht[slot];
        if (cur == 0) { ht[slot] = (u32)(idx + 1); return; }
        let ci = cur - 1;
        let eq = false;
        if (kind == 0) { eq = span_equal(s.files, f, st, en, (int)s.ast.fn_file[ci], (int)s.ast.fn_start[ci], (int)s.ast.fn_end[ci]); }
        if (kind == 1) { eq = span_equal(s.files, f, st, en, (int)s.ast.global_file[ci], (int)s.ast.global_start[ci], (int)s.ast.global_end[ci]); }
        if (kind == 2) {
            let ct = (int)s.ast.const_tok[ci];
            eq = span_equal(s.files, f, st, en, (int)s.tokens.file[ct], (int)s.tokens.start[ct], (int)s.tokens.end[ct]);
        }
        if (eq) { return; }
        slot = (slot + 1) & mask;
    }
    fail_steps("sema ht insert", limit_message_bytes());
}

void sema_build_sym_tables(struct Sema* s) {
    sema_ht_zero(s.fn_ht, 16384);
    sema_ht_zero(s.gl_ht, 8192);
    sema_ht_zero(s.cn_ht, 16384);
    let ast = s.ast;
    for (i in 0..limit_functions()) {
        if (i >= ast.fn_len) { break; }
        sema_ht_insert(s, s.fn_ht, 16383, 0, i, (int)ast.fn_file[i], (int)ast.fn_start[i], (int)ast.fn_end[i]);
    }
    for (i in 0..limit_globals()) {
        if (i >= ast.global_len) { break; }
        sema_ht_insert(s, s.gl_ht, 8191, 1, i, (int)ast.global_file[i], (int)ast.global_start[i], (int)ast.global_end[i]);
    }
    for (i in 0..limit_consts()) {
        if (i >= ast.const_len) { break; }
        let ct = (int)ast.const_tok[i];
        sema_ht_insert(s, s.cn_ht, 16383, 2, i, (int)s.tokens.file[ct], (int)s.tokens.start[ct], (int)s.tokens.end[ct]);
    }
    s.ht_ready = 1;
}

void sema_error(struct Sema* s, int tok, char* msg) {
    if (s.had_error != 0) {
        return;
    }
    s.had_error = 1;
    out_text(s.err, "type error at ");
    if (tok >= 0) {
        out_decimal(s.err, (int)s.tokens.start[tok]);
        out_text(s.err, "..");
        out_decimal(s.err, (int)s.tokens.end[tok]);
    } else {
        out_text(s.err, "0..0");
    }
    out_text(s.err, ": ");
    out_text(s.err, msg);
    out_text(s.err, "\n");
}

bool sema_layout_one_struct(struct Sema* s, int sid) {
    let ast = s.ast;
    let fstart = (int)ast.struct_field_start[sid];
    let flen = (int)ast.struct_field_len[sid];
    let packed = (int)ast.struct_packed[sid];
    let min_al = (int)ast.struct_min_align[sid];
    let offset = 0;
    let max_align = 1;
    let i = 0;
    let steps = 0;
    while (steps < limit_fields()) {
        steps = steps + 1;
        if (i >= flen) {
            if (min_al > max_align) {
                max_align = min_al;
            }
            ast.struct_size[sid] = (u64)align_up(offset, max_align);
            ast.struct_align[sid] = (u64)max_align;
            return true;
        }
        let fid = fstart + i;
        let fty = (int)ast.field_type[fid];
        let fa = ast_type_align(ast, fty);
        if (fa == 0) { return false; }
        if (packed != 0) {
            fa = 1;
        }
        let fs = ast_type_size(ast, fty);
        if (fa > max_align) {
            max_align = fa;
        }
        offset = align_up(offset, fa);
        ast.field_offset[fid] = (u64)offset;
        offset = offset + fs;
        i = i + 1;
    }
    fail_steps("layout struct", limit_fields());
    return false;
}

void sema_layout_globals(struct Sema* s) {
    let ast = s.ast;
    let off = 0;
    let i = 0;
    let steps = 0;
    while (steps < limit_globals()) {
        steps = steps + 1;
        if (i >= ast.global_len) {
            ast.bss_size = align_up(off, 16);
            return;
        }
        let gty = (int)ast.global_type[i];
        let esz = ast_type_size(ast, gty);
        let eal = ast_type_align(ast, gty);
        if ((int)ast.global_align[i] > eal) {
            eal = (int)ast.global_align[i];
        }
        off = align_up(off, eal);
        ast.global_offset[i] = (u64)off;
        off = off + esz * (int)ast.global_count[i];
        i = i + 1;
    }
    fail_steps("layout globals", limit_globals());
}

int sema_find_global(struct Sema* s, int tok) {
    let f = (int)s.tokens.file[tok];
    let st = (int)s.tokens.start[tok];
    let en = (int)s.tokens.end[tok];
    let ast = s.ast;
    if (s.ht_ready != 0) {
        let slot = sema_hash_span(s.files, f, st, en) & 8191;
        for (_ in 0..limit_message_bytes()) {
            let cur = (int)s.gl_ht[slot];
            if (cur == 0) { return -1; }
            let ci = cur - 1;
            if (span_equal(s.files, f, st, en, (int)ast.global_file[ci], (int)ast.global_start[ci], (int)ast.global_end[ci])) { return ci; }
            slot = (slot + 1) & 8191;
        }
        fail_steps("find global ht", limit_message_bytes());
    }
    let i = 0;
    let steps = 0;
    while (steps < limit_globals()) {
        steps = steps + 1;
        if (i >= ast.global_len) {
            return -1;
        }
        let gf = (int)ast.global_file[i];
        let gs = (int)ast.global_start[i];
        let ge = (int)ast.global_end[i];
        if (span_equal(s.files, f, st, en, gf, gs, ge)) {
            return i;
        }
        i = i + 1;
    }
    fail_steps("find global", limit_globals());
    return -1;
}

bool sema_layout_pass(struct Sema* s) {
    let ast = s.ast;
    let progress = false;
    let i = 0;
    let steps = 0;
    while (steps < limit_structs()) {
        steps = steps + 1;
        if (i >= ast.struct_len) {
            return progress;
        }
        if (ast.struct_align[i] == (u64)0 && sema_layout_one_struct(s, i)) { progress = true; }
        i = i + 1;
    }
    fail_steps("layout pass", limit_structs());
    return false;
}

void sema_layout_structs(struct Sema* s) {
    let ast = s.ast;
    for (i in 0..limit_structs()) {
        if (i >= ast.struct_len) { break; }
        if ((int)ast.struct_defined[i] == 0) {
            sema_error(s, -1, "undefined struct type");
            return;
        }
    }
    for (_ in 0..limit_structs()) {
        if (!sema_layout_pass(s)) { break; }
    }
    for (i in 0..limit_structs()) {
        if (i >= ast.struct_len) { return; }
        if (ast.struct_align[i] == (u64)0) {
            sema_error(s, -1, "struct contains itself");
            return;
        }
    }
}

int sema_find_const(struct Sema* s, int tok) {
    let f = (int)s.tokens.file[tok];
    let st = (int)s.tokens.start[tok];
    let en = (int)s.tokens.end[tok];
    let ast = s.ast;
    if (s.ht_ready != 0) {
        let slot = sema_hash_span(s.files, f, st, en) & 16383;
        for (_ in 0..limit_message_bytes()) {
            let cur = (int)s.cn_ht[slot];
            if (cur == 0) { return -1; }
            let ci = cur - 1;
            let ct = (int)ast.const_tok[ci];
            if (span_equal(s.files, f, st, en, (int)s.tokens.file[ct], (int)s.tokens.start[ct], (int)s.tokens.end[ct])) { return ci; }
            slot = (slot + 1) & 16383;
        }
        fail_steps("find const ht", limit_message_bytes());
    }
    let i = 0;
    let steps = 0;
    while (steps < limit_consts()) {
        steps = steps + 1;
        if (i >= ast.const_len) {
            return -1;
        }
        let ct = (int)ast.const_tok[i];
        if (span_equal(s.files, f, st, en, (int)s.tokens.file[ct], (int)s.tokens.start[ct], (int)s.tokens.end[ct])) {
            return i;
        }
        i = i + 1;
    }
    fail_steps("find const", limit_consts());
    return -1;
}

int sema_find_fn(struct Sema* s, int tok) {
    let f = (int)s.tokens.file[tok];
    let st = (int)s.tokens.start[tok];
    let en = (int)s.tokens.end[tok];
    let ast = s.ast;
    if (s.ht_ready != 0) {
        let slot = sema_hash_span(s.files, f, st, en) & 16383;
        for (_ in 0..limit_message_bytes()) {
            let cur = (int)s.fn_ht[slot];
            if (cur == 0) { return -1; }
            let ci = cur - 1;
            if (span_equal(s.files, f, st, en, (int)ast.fn_file[ci], (int)ast.fn_start[ci], (int)ast.fn_end[ci])) { return ci; }
            slot = (slot + 1) & 16383;
        }
        fail_steps("find fn ht", limit_message_bytes());
    }
    let i = 0;
    let steps = 0;
    while (steps < limit_functions()) {
        steps = steps + 1;
        if (i >= ast.fn_len) {
            return -1;
        }
        let ff = (int)ast.fn_file[i];
        let fs = (int)ast.fn_start[i];
        let fe = (int)ast.fn_end[i];
        if (span_equal(s.files, f, st, en, ff, fs, fe)) {
            return i;
        }
        i = i + 1;
    }
    fail_steps("find fn", limit_functions());
    return -1;
}

int sema_find_builtin_mmio(struct Sema* s, int f, int st, int en) {
    if (span_is_text(s.files, f, st, en, "mmio_read8")) { return -45; }
    if (span_is_text(s.files, f, st, en, "mmio_read16")) { return -46; }
    if (span_is_text(s.files, f, st, en, "mmio_read32")) { return -47; }
    if (span_is_text(s.files, f, st, en, "mmio_read64")) { return -48; }
    if (span_is_text(s.files, f, st, en, "mmio_write8")) { return -49; }
    if (span_is_text(s.files, f, st, en, "mmio_write16")) { return -50; }
    if (span_is_text(s.files, f, st, en, "mmio_write32")) { return -51; }
    if (span_is_text(s.files, f, st, en, "mmio_write64")) { return -52; }
    if (span_is_text(s.files, f, st, en, "wfi")) { return -53; }
    if (span_is_text(s.files, f, st, en, "ic_iallu")) { return -54; }
    if (span_is_text(s.files, f, st, en, "read_cntfrq")) { return -55; }
    if (span_is_text(s.files, f, st, en, "psci_call")) { return -56; }
    return 0;
}

int sema_find_builtin(struct Sema* s, int tok) {
    let f = (int)s.tokens.file[tok];
    let st = (int)s.tokens.start[tok];
    let en = (int)s.tokens.end[tok];
    if (span_is_text(s.files, f, st, en, "print")) { return -10; }
    if (span_is_text(s.files, f, st, en, "outb")) { return -11; }
    if (span_is_text(s.files, f, st, en, "inb")) { return -12; }
    if (span_is_text(s.files, f, st, en, "cli")) { return -13; }
    if (span_is_text(s.files, f, st, en, "sti")) { return -14; }
    if (span_is_text(s.files, f, st, en, "hlt")) { return -15; }
    if (span_is_text(s.files, f, st, en, "pause")) { return -16; }
    if (span_is_text(s.files, f, st, en, "read_cr0")) { return -17; }
    if (span_is_text(s.files, f, st, en, "read_cr2")) { return -18; }
    if (span_is_text(s.files, f, st, en, "read_cr3")) { return -19; }
    if (span_is_text(s.files, f, st, en, "read_cr4")) { return -20; }
    if (span_is_text(s.files, f, st, en, "write_cr0")) { return -21; }
    if (span_is_text(s.files, f, st, en, "write_cr3")) { return -22; }
    if (span_is_text(s.files, f, st, en, "lidt")) { return -23; }
    if (span_is_text(s.files, f, st, en, "sidt")) { return -24; }
    if (span_is_text(s.files, f, st, en, "invlpg")) { return -25; }
    if (span_is_text(s.files, f, st, en, "rdmsr")) { return -26; }
    if (span_is_text(s.files, f, st, en, "wrmsr")) { return -27; }
    if (span_is_text(s.files, f, st, en, "assert")) { return -28; }
    if (span_is_text(s.files, f, st, en, "outw")) { return -29; }
    if (span_is_text(s.files, f, st, en, "inw")) { return -30; }
    if (span_is_text(s.files, f, st, en, "outl")) { return -31; }
    if (span_is_text(s.files, f, st, en, "inl")) { return -32; }
    if (span_is_text(s.files, f, st, en, "lgdt")) { return -33; }
    if (span_is_text(s.files, f, st, en, "ltr")) { return -34; }
    if (span_is_text(s.files, f, st, en, "call_fn")) { return -35; }
    if (span_is_text(s.files, f, st, en, "rdtsc")) { return -36; }
    if (span_is_text(s.files, f, st, en, "mfence")) { return -37; }
    if (span_is_text(s.files, f, st, en, "lfence")) { return -38; }
    if (span_is_text(s.files, f, st, en, "sfence")) { return -39; }
    if (span_is_text(s.files, f, st, en, "swapgs")) { return -40; }
    if (span_is_text(s.files, f, st, en, "read_rsp")) { return -41; }
    if (span_is_text(s.files, f, st, en, "xchg64")) { return -42; }
    if (span_is_text(s.files, f, st, en, "cmpxchg64")) { return -43; }
    if (span_is_text(s.files, f, st, en, "cpuid_eax")) { return -44; }
    return sema_find_builtin_mmio(s, f, st, en);
}

int sema_builtin_ret(int bid) {
    if (bid == -12 || bid == -45) { return ty_u8(); }
    if (bid == -17) { return ty_u64(); }
    if (bid == -18) { return ty_u64(); }
    if (bid == -19) { return ty_u64(); }
    if (bid == -20) { return ty_u64(); }
    if (bid == -26) { return ty_u64(); }
    if (bid == -30 || bid == -46) { return ty_u16(); }
    if (bid == -32 || bid == -47) { return ty_u32(); }
    if (bid == -35 || bid == -48 || bid == -55 || bid == -56) { return ty_u64(); }
    if (bid == -36) { return ty_u64(); }
    if (bid == -41) { return ty_u64(); }
    if (bid == -42) { return ty_u64(); }
    if (bid == -43) { return ty_u64(); }
    if (bid == -44) { return ty_u32(); }
    return ty_void();
}

int sema_find_field(struct Sema* s, int sid, int tok) {
    let f = (int)s.tokens.file[tok];
    let st = (int)s.tokens.start[tok];
    let en = (int)s.tokens.end[tok];
    let ast = s.ast;
    let fstart = (int)ast.struct_field_start[sid];
    let flen = (int)ast.struct_field_len[sid];
    let i = 0;
    let steps = 0;
    while (steps < limit_fields()) {
        steps = steps + 1;
        if (i >= flen) {
            return -1;
        }
        let fid = fstart + i;
        let ff = (int)ast.field_file[fid];
        let fs = (int)ast.field_start[fid];
        let fe = (int)ast.field_end[fid];
        if (span_equal(s.files, f, st, en, ff, fs, fe)) {
            return fid;
        }
        i = i + 1;
    }
    fail_steps("find field", limit_fields());
    return -1;
}

int sema_add_local(struct Sema* s, int f, int st, int en, int ty) {
    let ast = s.ast;
    if (ast.local_len >= limit_locals()) {
        fail_capacity("locals", limit_locals());
    }
    let sz = ast_type_size(ast, ty);
    if (sz < 8) {
        sz = 8;
    }
    let slot_sz = align_up(sz, 8);
    s.frame_bytes = s.frame_bytes + slot_sz;
    let id = ast.local_len;
    ast.local_file[id] = (u64)f;
    ast.local_start[id] = (u64)st;
    ast.local_end[id] = (u64)en;
    ast.local_type[id] = (u64)ty;
    ast.local_offset[id] = (u64)s.frame_bytes;
    ast.local_scope[id] = (u64)s.scope_depth;
    ast.local_len = id + 1;
    return id;
}

int sema_find_local(struct Sema* s, int tok) {
    let f = (int)s.tokens.file[tok];
    let st = (int)s.tokens.start[tok];
    let en = (int)s.tokens.end[tok];
    let ast = s.ast;
    let lstart = (int)ast.fn_local_start[s.cur_fn];
    let idx = ast.local_len - 1;
    let steps = 0;
    while (steps < limit_locals()) {
        steps = steps + 1;
        if (idx < lstart) {
            return -1;
        }
        if ((int)ast.local_scope[idx] >= 0) {
            let lf = (int)ast.local_file[idx];
            let ls = (int)ast.local_start[idx];
            let le = (int)ast.local_end[idx];
            if (span_equal(s.files, f, st, en, lf, ls, le)) {
                return idx;
            }
        }
        idx = idx - 1;
    }
    fail_steps("find local", limit_locals());
    return -1;
}

void sema_pop_scope(struct Sema* s, int depth) {
    let ast = s.ast;
    let lstart = (int)ast.fn_local_start[s.cur_fn];
    let idx = ast.local_len - 1;
    let steps = 0;
    while (steps < limit_locals()) {
        steps = steps + 1;
        if (idx < lstart) {
            return;
        }
        if ((int)ast.local_scope[idx] >= depth) {
            ast.local_scope[idx] = (u64)0 - (u64)1;
        }
        idx = idx - 1;
    }
    fail_steps("pop scope", limit_locals());
}
