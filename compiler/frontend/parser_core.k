struct Parser {
    struct Tokens* tokens;
    struct Files* files;
    struct Ast* ast;
    struct Out* err;
    int pos;
    int end;
    int had_error;

    u64* op_kind;
    u64* op_a;
    u64* op_b;
    u64* op_c;
    u64* op_d;
    u64* op_tok;
    int op_len;

    u64* val_stack;
    int val_len;

    u64* blk_kind;
    u64* blk_owner;
    u64* blk_first;
    u64* blk_last;
    int blk_len;
}

void parser_init(struct Parser* p, struct Arena* arena, struct Tokens* tokens, struct Files* files, struct Ast* ast, struct Out* err) {
    p.tokens = tokens;
    p.files = files;
    p.ast = ast;
    p.err = err;
    p.pos = 0;
    p.end = tokens.len;
    p.had_error = 0;

    let sc = limit_parse_stack();
    p.op_kind = arena_words(arena, sc);
    p.op_a = arena_words(arena, sc);
    p.op_b = arena_words(arena, sc);
    p.op_c = arena_words(arena, sc);
    p.op_d = arena_words(arena, sc);
    p.op_tok = arena_words(arena, sc);
    p.op_len = 0;

    p.val_stack = arena_words(arena, sc);
    p.val_len = 0;

    p.blk_kind = arena_words(arena, sc);
    p.blk_owner = arena_words(arena, sc);
    p.blk_first = arena_words(arena, sc);
    p.blk_last = arena_words(arena, sc);
    p.blk_len = 0;
}

int p_kind_at(struct Parser* p, int at) {
    if (at >= p.end) {
        return 48;
    }
    return (int)p.tokens.kind[at];
}

int p_kind(struct Parser* p) {
    return p_kind_at(p, p.pos);
}

void p_error(struct Parser* p, char* msg) {
    if (p.had_error != 0) {
        return;
    }
    p.had_error = 1;
    out_text(p.err, "parse error at ");
    if (p.pos < p.end) {
        out_decimal(p.err, (int)p.tokens.start[p.pos]);
        out_text(p.err, "..");
        out_decimal(p.err, (int)p.tokens.end[p.pos]);
    } else {
        out_text(p.err, "eof");
    }
    out_text(p.err, ": ");
    out_text(p.err, msg);
    out_text(p.err, "\n");
}

bool p_expect(struct Parser* p, int kind, char* msg) {
    if (p_kind(p) != kind) {
        p_error(p, msg);
        return false;
    }
    p.pos = p.pos + 1;
    return true;
}

bool p_tok_is(struct Parser* p, int tok, char* word) {
    let f = (int)p.tokens.file[tok];
    let s = (int)p.tokens.start[tok];
    let e = (int)p.tokens.end[tok];
    return span_is_text(p.files, f, s, e, word);
}

int p_find_struct(struct Parser* p, int tok) {
    let f = (int)p.tokens.file[tok];
    let s = (int)p.tokens.start[tok];
    let e = (int)p.tokens.end[tok];
    let ast = p.ast;
    let i = 0;
    let steps = 0;
    while (steps < limit_structs()) {
        steps = steps + 1;
        if (i >= ast.struct_len) {
            return -1;
        }
        let sf = (int)ast.struct_file[i];
        let ss = (int)ast.struct_start[i];
        let se = (int)ast.struct_end[i];
        if (span_equal(p.files, f, s, e, sf, ss, se)) {
            return i;
        }
        i = i + 1;
    }
    fail_steps("find struct", limit_structs());
    return -1;
}

int p_intern_struct(struct Parser* p, int tok) {
    let existing = p_find_struct(p, tok);
    if (existing >= 0) {
        return existing;
    }
    let ast = p.ast;
    if (ast.struct_len >= limit_structs()) {
        fail_capacity("structs", limit_structs());
    }
    let id = ast.struct_len;
    ast.struct_file[id] = p.tokens.file[tok];
    ast.struct_start[id] = p.tokens.start[tok];
    ast.struct_end[id] = p.tokens.end[tok];
    ast.struct_field_start[id] = (u64)0;
    ast.struct_field_len[id] = (u64)0;
    ast.struct_size[id] = (u64)0;
    ast.struct_align[id] = (u64)1;
    ast.struct_defined[id] = (u64)0;
    ast.struct_packed[id] = (u64)0;
    ast.struct_min_align[id] = (u64)1;
    ast.struct_len = id + 1;
    return id;
}

int p_parse_type_quals(struct Parser* p) {
    let quals = 0;
    let steps = 0;
    while (steps < limit_ptr_depth()) {
        steps += 1;
        if (p_kind(p) != 0) { return quals; }
        if (p_tok_is(p, p.pos, "volatile")) { quals = quals | 16777216; p.pos += 1; }
        else if (p_tok_is(p, p.pos, "const")) { quals = quals | 33554432; p.pos += 1; }
        else { return quals; }
    }
    fail_steps("parse type quals", limit_ptr_depth());
    return quals;
}

int p_parse_base_type(struct Parser* p) {
    let k = p_kind(p);
    let prim = ty_from_keyword(k);
    if (prim != 0) {
        p.pos = p.pos + 1;
        return prim;
    }
    if (k == 0) {
        if (p_tok_is(p, p.pos, "void")) {
            p.pos = p.pos + 1;
            return ty_void();
        }
        if (p_tok_is(p, p.pos, "f64")) {
            p.pos = p.pos + 1;
            return ty_f64();
        }
    }
    if (k == 13) {
        p.pos = p.pos + 1;
        if (p_kind(p) != 0) {
            p_error(p, "expected struct name");
            return 0;
        }
        let sid = p_intern_struct(p, p.pos);
        p.pos = p.pos + 1;
        return ty_struct_base() + sid;
    }
    p_error(p, "expected type name");
    return 0;
}

int p_parse_type(struct Parser* p) {
    let quals = p_parse_type_quals(p);
    let base = p_parse_base_type(p);
    if (base == 0) {
        return 0;
    }
    let depth = 0;
    let steps = 0;
    while (steps < limit_ptr_depth()) {
        steps = steps + 1;
        if (p_kind(p) != 24) {
            return ty_make(base, depth) | quals;
        }
        p.pos = p.pos + 1;
        depth = depth + 1;
    }
    p_error(p, "pointer depth exceeds 16");
    return 0;
}

int p_digit_val(int b) {
    if (b >= 48) {
        if (b <= 57) { return b - 48; }
    }
    if (b >= 65) {
        if (b <= 70) { return b - 55; }
    }
    if (b >= 97) {
        if (b <= 102) { return b - 87; }
    }
    return -1;
}

int p_parse_int_literal(struct Parser* p, int tok) {
    let f = (int)p.tokens.file[tok];
    let s = (int)p.tokens.start[tok];
    let e = (int)p.tokens.end[tok];
    let src = file_source(p.files, f);
    let base = 10;
    let at = s;
    if (e - s >= 2) {
        if ((int)src[s] == 48) {
            let c1 = (int)src[s + 1];
            if (c1 == 120) { base = 16; at = s + 2; }
            if (c1 == 88) { base = 16; at = s + 2; }
            if (c1 == 98) { base = 2; at = s + 2; }
            if (c1 == 66) { base = 2; at = s + 2; }
        }
    }
    let val = 0;
    let steps = 0;
    while (steps < limit_int_digits()) {
        steps = steps + 1;
        if (at >= e) {
            return val;
        }
        let b = (int)src[at];
        if (b != 95) {
            val = val * base + p_digit_val(b);
        }
        at = at + 1;
    }
    p_error(p, "integer literal too long");
    return val;
}
