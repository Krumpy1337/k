struct Codegen {
    struct Ast* ast;
    struct Tokens* tokens;
    struct Files* files;
    struct Out* out;
    struct Out* err;
    int target;
    int had_error;
    int next_label;
    int return_label;
    int stack_depth;
    int loop_cond_lbl;
    int loop_end_lbl;

    u64* str_tok;
    int str_len;

    u64* ek_kind;
    u64* ek_id;
    u64* ek_flag;
    int ek_len;

    u64* sk_kind;
    u64* sk_a;
    u64* sk_b;
    int sk_len;
}

void cg_init(struct Codegen* cg, struct Arena* arena, struct Ast* ast, struct Tokens* tokens, struct Files* files, struct Out* out, struct Out* err, int target) {
    cg.ast = ast;
    cg.tokens = tokens;
    cg.files = files;
    cg.out = out;
    cg.err = err;
    cg.target = target;
    cg.had_error = 0;
    cg.next_label = 0;
    cg.return_label = 0;
    cg.stack_depth = 0;
    cg.loop_cond_lbl = -1;
    cg.loop_end_lbl = -1;

    cg.str_tok = arena_words(arena, limit_strings());
    cg.str_len = 0;

    let ec = limit_eval_stack();
    cg.ek_kind = arena_words(arena, ec);
    cg.ek_id = arena_words(arena, ec);
    cg.ek_flag = arena_words(arena, ec);
    cg.ek_len = 0;

    let sc = limit_parse_stack();
    cg.sk_kind = arena_words(arena, sc);
    cg.sk_a = arena_words(arena, sc);
    cg.sk_b = arena_words(arena, sc);
    cg.sk_len = 0;
}

int cg_fresh_label(struct Codegen* cg) {
    let id = cg.next_label;
    cg.next_label = id + 1;
    return id;
}

int abi_reg_count(int target) {
    if (target == 2 || target == 3) {
        return 4;
    }
    return 6;
}

int abi_shadow(int target) {
    if (target == 2 || target == 3) {
        return 32;
    }
    return 0;
}

char* abi_scratch(int target) {
    if (target == 2) {
        return "r10";
    }
    return "rdi";
}

char* abi_reg_name(int target, int idx) {
    if (target == 2) {
        if (idx == 0) { return "rcx"; }
        if (idx == 1) { return "rdx"; }
        if (idx == 2) { return "r8"; }
        return "r9";
    }
    if (idx == 0) { return "rdi"; }
    if (idx == 1) { return "rsi"; }
    if (idx == 2) { return "rdx"; }
    if (idx == 3) { return "rcx"; }
    if (idx == 4) { return "r8"; }
    return "r9";
}

void cg_emit_span(struct Codegen* cg, int file, int start, int end) {
    out_span(cg.out, file_source(cg.files, file), start, end, end - start + 1);
}

void cg_emit_load_addr(struct Codegen* cg, int ty, char* addr_text) {
    let sz = ast_type_size(cg.ast, ty);
    if (sz == 1) {
        out_text(cg.out, "  movzx eax, BYTE PTR [");
        out_text(cg.out, addr_text);
        out_text(cg.out, "]\n");
        return;
    }
    if (sz == 2) {
        out_text(cg.out, "  movzx eax, WORD PTR [");
        out_text(cg.out, addr_text);
        out_text(cg.out, "]\n");
        return;
    }
    if (sz == 4) {
        if (ty_is_signed(ty)) {
            out_text(cg.out, "  movsxd rax, DWORD PTR [");
        } else {
            out_text(cg.out, "  mov eax, DWORD PTR [");
        }
        out_text(cg.out, addr_text);
        out_text(cg.out, "]\n");
        return;
    }
    out_text(cg.out, "  mov rax, QWORD PTR [");
    out_text(cg.out, addr_text);
    out_text(cg.out, "]\n");
}

void cg_emit_store_addr(struct Codegen* cg, int ty, char* addr_text) {
    let sz = ast_type_size(cg.ast, ty);
    if (sz == 1) {
        out_text(cg.out, "  mov BYTE PTR [");
        out_text(cg.out, addr_text);
        out_text(cg.out, "], al\n");
        return;
    }
    if (sz == 2) {
        out_text(cg.out, "  mov WORD PTR [");
        out_text(cg.out, addr_text);
        out_text(cg.out, "], ax\n");
        return;
    }
    if (sz == 4) {
        out_text(cg.out, "  mov DWORD PTR [");
        out_text(cg.out, addr_text);
        out_text(cg.out, "], eax\n");
        return;
    }
    out_text(cg.out, "  mov QWORD PTR [");
    out_text(cg.out, addr_text);
    out_text(cg.out, "], rax\n");
}

void cg_emit_local_load(struct Codegen* cg, int lid) {
    let off = (int)cg.ast.local_offset[lid];
    let ty = (int)cg.ast.local_type[lid];
    let sz = ast_type_size(cg.ast, ty);
    if (sz == 1) {
        out_text(cg.out, "  movzx eax, BYTE PTR [rbp-");
        out_decimal(cg.out, off);
        out_text(cg.out, "]\n");
        return;
    }
    if (sz == 2) {
        out_text(cg.out, "  movzx eax, WORD PTR [rbp-");
        out_decimal(cg.out, off);
        out_text(cg.out, "]\n");
        return;
    }
    if (sz == 4) {
        if (ty_is_signed(ty)) {
            out_text(cg.out, "  movsxd rax, DWORD PTR [rbp-");
        } else {
            out_text(cg.out, "  mov eax, DWORD PTR [rbp-");
        }
        out_decimal(cg.out, off);
        out_text(cg.out, "]\n");
        return;
    }
    out_text(cg.out, "  mov rax, QWORD PTR [rbp-");
    out_decimal(cg.out, off);
    out_text(cg.out, "]\n");
}

void cg_emit_local_store(struct Codegen* cg, int lid) {
    let off = (int)cg.ast.local_offset[lid];
    let ty = (int)cg.ast.local_type[lid];
    let sz = ast_type_size(cg.ast, ty);
    if (sz == 1) {
        out_text(cg.out, "  mov BYTE PTR [rbp-");
        out_decimal(cg.out, off);
        out_text(cg.out, "], al\n");
        return;
    }
    if (sz == 2) {
        out_text(cg.out, "  mov WORD PTR [rbp-");
        out_decimal(cg.out, off);
        out_text(cg.out, "], ax\n");
        return;
    }
    if (sz == 4) {
        out_text(cg.out, "  mov DWORD PTR [rbp-");
        out_decimal(cg.out, off);
        out_text(cg.out, "], eax\n");
        return;
    }
    out_text(cg.out, "  mov QWORD PTR [rbp-");
    out_decimal(cg.out, off);
    out_text(cg.out, "], rax\n");
}

void cg_emit_cast(struct Codegen* cg, int ty) {
    if (ty_is_ptr(ty)) {
        return;
    }
    let b = ty_base(ty);
    if (b == 9) {
        out_text(cg.out, "  cmp rax, 0\n  setne al\n  movzx eax, al\n");
        return;
    }
    if (b == 2) {
        out_text(cg.out, "  movzx eax, al\n");
        return;
    }
    if (b == 3) {
        out_text(cg.out, "  movzx eax, al\n");
        return;
    }
    if (b == 4) {
        out_text(cg.out, "  movzx eax, ax\n");
        return;
    }
    if (b == 5) {
        out_text(cg.out, "  mov eax, eax\n");
        return;
    }
    if (b == 7) {
        out_text(cg.out, "  movsxd rax, eax\n");
    }
}

int cg_add_string(struct Codegen* cg, int tok) {
    if (cg.str_len >= limit_strings()) {
        fail_capacity("strings", limit_strings());
    }
    let id = cg.str_len;
    cg.str_tok[id] = (u64)tok;
    cg.str_len = id + 1;
    return id;
}

void cg_emit_str_bytes(struct Codegen* cg, u8* src, int start, int end, int fuel) {
    let at = start;
    let steps = 0;
    while (steps < fuel) {
        steps = steps + 1;
        if (at >= end) {
            return;
        }
        if ((int)src[at] == 92) {
            out_decimal(cg.out, escape_value((int)src[at + 1], 34));
            out_text(cg.out, ", ");
            at = at + 2;
        } else {
            out_decimal(cg.out, (int)src[at]);
            out_text(cg.out, ", ");
            at = at + 1;
        }
    }
    fail_steps("rodata string", fuel);
}

int cg_str_byte_len_loop(u8* src, int s, int e, int fuel) {
    let at = s;
    let count = 0;
    let steps = 0;
    while (steps < fuel) {
        steps = steps + 1;
        if (at >= e) {
            return count;
        }
        if ((int)src[at] == 92) {
            at = at + 2;
        } else {
            at = at + 1;
        }
        count = count + 1;
    }
    fail_steps("string len", fuel);
    return count;
}

int cg_str_byte_len(struct Codegen* cg, int tok) {
    let f = (int)cg.tokens.file[tok];
    let s = (int)cg.tokens.start[tok] + 1;
    let e = (int)cg.tokens.end[tok] - 1;
    return cg_str_byte_len_loop(file_source(cg.files, f), s, e, e - s + 1);
}

void cg_emit_rodata(struct Codegen* cg) {
    if (cg.str_len == 0) {
        return;
    }
    if (cg.target == 2) {
        out_text(cg.out, ".section .rdata,\"dr\"\n");
    } else {
        out_text(cg.out, ".section .rodata\n");
    }
    let i = 0;
    let steps = 0;
    while (steps < limit_strings()) {
        steps = steps + 1;
        if (i >= cg.str_len) {
            return;
        }
        let tok = (int)cg.str_tok[i];
        let f = (int)cg.tokens.file[tok];
        let s = (int)cg.tokens.start[tok] + 1;
        let e = (int)cg.tokens.end[tok] - 1;
        out_text(cg.out, ".Lstr_");
        out_decimal(cg.out, i);
        out_text(cg.out, ":\n  .byte ");
        cg_emit_str_bytes(cg, file_source(cg.files, f), s, e, e - s + 1);
        out_text(cg.out, "0\n");
        i = i + 1;
    }
    fail_steps("emit rodata", limit_strings());
}
