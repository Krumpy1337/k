struct Sema {
    struct Ast* ast;
    struct Tokens* tokens;
    struct Files* files;
    struct Out* err;
    int had_error;
    int cur_fn;
    int scope_depth;
    int frame_bytes;

    u64* wk_kind;
    u64* wk_id;
    u64* wk_extra;
    int wk_len;

    u64* stk_kind;
    u64* stk_id;
    u64* stk_scope;
    int stk_len;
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

void sema_layout_one_struct(struct Sema* s, int sid) {
    let ast = s.ast;
    let fstart = (int)ast.struct_field_start[sid];
    let flen = (int)ast.struct_field_len[sid];
    let offset = 0;
    let max_align = 1;
    let i = 0;
    let steps = 0;
    while (steps < limit_fields()) {
        steps = steps + 1;
        if (i >= flen) {
            ast.struct_size[sid] = (u64)align_up(offset, max_align);
            ast.struct_align[sid] = (u64)max_align;
            return;
        }
        let fid = fstart + i;
        let fty = (int)ast.field_type[fid];
        let fa = ast_type_align(ast, fty);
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
}

void sema_layout_structs(struct Sema* s) {
    let ast = s.ast;
    let i = 0;
    let steps = 0;
    while (steps < limit_structs()) {
        steps = steps + 1;
        if (i >= ast.struct_len) {
            return;
        }
        if ((int)ast.struct_defined[i] == 0) {
            sema_error(s, -1, "undefined struct type");
            return;
        }
        sema_layout_one_struct(s, i);
        i = i + 1;
    }
    fail_steps("layout structs", limit_structs());
}

int sema_find_fn(struct Sema* s, int tok) {
    let f = (int)s.tokens.file[tok];
    let st = (int)s.tokens.start[tok];
    let en = (int)s.tokens.end[tok];
    let ast = s.ast;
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
    return 0;
}

int sema_builtin_ret(int bid) {
    if (bid == -12) { return ty_u8(); }
    if (bid == -17) { return ty_u64(); }
    if (bid == -18) { return ty_u64(); }
    if (bid == -19) { return ty_u64(); }
    if (bid == -20) { return ty_u64(); }
    if (bid == -26) { return ty_u64(); }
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
