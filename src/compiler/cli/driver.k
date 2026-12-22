int driver_check_lex_errors(struct Tokens* tokens, struct Out* err, int start, int end) {
    let j = start;
    let steps = 0;
    while (steps < limit_tokens()) {
        steps = steps + 1;
        if (j >= end) {
            return 0;
        }
        if ((int)tokens.kind[j] == 49) {
            dump_error(err, tokens, j);
            return 1;
        }
        j = j + 1;
    }
    fail_steps("check lex errors", limit_tokens());
    return 1;
}

int driver_lex_all(struct Tokens* tokens, struct Files* files, struct Out* err) {
    let i = 0;
    let steps = 0;
    while (steps < limit_source_files()) {
        steps = steps + 1;
        if (i >= files.len) {
            token_push(tokens, 48, 0, 0, 0, 0);
            return 0;
        }
        let start = tokens.len;
        let end = lex_file(tokens, files, i);
        if (driver_check_lex_errors(tokens, err, start, end) != 0) {
            return 1;
        }
        if (tokens.len > start) {
            if ((int)tokens.kind[tokens.len - 1] == 48) {
                tokens.len = tokens.len - 1;
            }
        }
        i = i + 1;
    }
    fail_steps("lex all", limit_source_files());
    return 1;
}

int driver_emit_arm64(struct Arena* arena, struct Ir* ir, struct Tokens* tokens, struct Out* out, struct Out* err, int target) {
    struct Arm64 a;
    a64_init(&a, arena, ir, tokens, err, target);
    a64_emit_all(&a);
    if (a.main_fn < 0) {
        out_text(err, "error: missing `main` function for arm64 build\n");
        return 1;
    }
    if (target == 4) { fmt_emit_macho64_arm64(&a, out); return a.had_error; }
    if (target == 6) { fmt_emit_uefi_pe64_arm64(&a, out); return a.had_error; }
    if (target == 7) { fmt_emit_krumpyos_elf_arm64(&a, out); return a.had_error; }
    if (target == 9) { fmt_emit_elf64_arm64_at(&a, out, 1073741824); return a.had_error; }
    fmt_emit_elf64_arm64(&a, out);
    return a.had_error;
}

int driver_emit_native(struct Arena* arena, struct Ast* ast, struct Tokens* tokens, struct Files* files, struct Out* out, struct Out* err, int target, int trace) {
    struct Ir ir;
    ir_init(&ir, arena, ast, files, target);
    ir_lower_all(&ir);
    if (trace == 0) { ir_opt_all(&ir); }
    if ((target >= 4 && target <= 7) || target == 9) {
        return driver_emit_arm64(arena, &ir, tokens, out, err, target);
    }
    struct X64 x;
    x64_init_ir(&x, arena, &ir, tokens, err, target);
    x.trace_enabled = trace;
    x_ir_emit_all_fns(&x);
    if (x.main_fn < 0) {
        out_text(err, "error: missing `main` function for executable build\n");
        return 1;
    }
    if (target == 3) {
        x.entry_off = (int)x.fn_pos[x.main_fn];
        fmt_emit_uefi_pe64(&x, out);
        return x.had_error;
    }
    if (target == 2) {
        x_emit_win_runtime(&x);
        fmt_emit_pe64(&x, out);
        return x.had_error;
    }
    if (target == 1) {
        x_emit_krumpyos_runtime(&x);
        fmt_emit_krumpyos_elf(&x, out);
        return x.had_error;
    }
    if (target == 8) {
        x_emit_linux_runtime(&x);
        fmt_emit_kos_user_elf64(&x, out);
        return x.had_error;
    }
    x_emit_linux_runtime(&x);
    fmt_emit_elf64(&x, out);
    return x.had_error;
}

int driver_dispatch(struct Arena* arena, struct Ast* ast, struct Tokens* tokens, struct Files* files, struct Out* out, struct Out* err, int target, int emit_asm) {
    if (emit_asm == 0) {
        return 0;
    }
    if (emit_asm == 3) {
        struct Linter linter;
        lint_init(&linter, arena, ast, tokens, files, err);
        if (lint_run_all(&linter) == 0) {
            return 0;
        }
        return 1;
    }
    if (emit_asm == 5) {
        dbg_dump_ast(out, ast, files);
        return 0;
    }
    if (emit_asm == 6) {
        return dbg_dump_asm(out, arena, ast, tokens, files, err, target);
    }
    if (emit_asm == 8) {
        struct Ir ir;
        ir_init(&ir, arena, ast, files, target);
        ir_lower_all(&ir);
        ir_opt_all(&ir);
        ir_dump_all(out, &ir);
        return 0;
    }
    if (emit_asm == 2) {
        return driver_emit_native(arena, ast, tokens, files, out, err, target, 0);
    }
    if (emit_asm == 7) {
        return driver_emit_native(arena, ast, tokens, files, out, err, target, 1);
    }
    struct Codegen cg;
    cg_init(&cg, arena, ast, tokens, files, out, err, target);
    cg_emit_all(&cg);
    return cg.had_error;
}

int driver_copy_dir(struct Files* files, int fid, u8* out) {
    let ps = (int)files.path_start[fid];
    let pl = (int)files.path_len[fid];
    let last_sep = -1;
    let i = 0;
    let steps = 0;
    while (steps < limit_message_bytes()) {
        steps += 1;
        if (i >= pl) {
            if (last_sep < 0) { return 0; }
            return last_sep + 1;
        }
        let c = (int)files.paths[ps + i];
        out[i] = (u8)c;
        if (c == 47 || c == 92) { last_sep = i; }
        i += 1;
    }
    fail_steps("driver copy dir", limit_message_bytes());
    return 0;
}

bool driver_try_src_import(struct Files* files, u8* src, int start, int len, u8* scratch) {
    if (len + 4 >= 250) { return false; }
    scratch[0] = (u8)115; scratch[1] = (u8)114;
    scratch[2] = (u8)99; scratch[3] = (u8)47;
    let i = 0;
    let steps = 0;
    while (steps < limit_message_bytes()) {
        steps += 1;
        if (i >= len) { return file_load_path(files, scratch, 4 + len) >= 0; }
        scratch[4 + i] = src[start + i];
        i += 1;
    }
    fail_steps("driver src import", limit_message_bytes());
    return false;
}

void driver_load_import(struct Files* files, int fid, u8* src, int start, int len, u8* scratch) {
    let dlen = driver_copy_dir(files, fid, scratch);
    let i = 0;
    let steps = 0;
    while (steps < limit_message_bytes()) {
        steps += 1;
        if (i >= len) {
            if (dlen > 0 && file_load_path(files, scratch, dlen + len) >= 0) { return; }
            if (file_load_path(files, (u8*)((int)src + start), len) >= 0) { return; }
            if (driver_try_src_import(files, src, start, len, scratch)) { return; }
            fail_read((u8*)((int)src + start), len);
            return;
        }
        if (dlen + i < 250) { scratch[dlen + i] = src[start + i]; }
        i += 1;
    }
    fail_steps("driver load import", limit_message_bytes());
}

int driver_scan_import_line(struct Files* files, int fid, u8* src, int slen, int pos, u8* scratch) {
    if (pos + 8 >= slen) { return pos + 1; }
    if (bytes_equal_text(src, pos, 8, "import \"", 9) == false) { return pos + 1; }
    let s0 = pos + 8;
    let e = s0;
    let steps = 0;
    while (steps < limit_message_bytes()) {
        steps += 1;
        if (e >= slen) { return e; }
        if ((int)src[e] == 34) {
            driver_load_import(files, fid, src, s0, e - s0, scratch);
            return e + 1;
        }
        e += 1;
    }
    fail_steps("driver scan import", limit_message_bytes());
    return slen;
}

void driver_scan_file_imports(struct Files* files, int fid, u8* scratch) {
    let src = file_source(files, fid);
    let slen = file_length(files, fid);
    let pos = 0;
    let at_sol = 1;
    let steps = 0;
    while (steps < limit_source_bytes()) {
        steps += 1;
        if (pos >= slen) { return; }
        if (at_sol != 0 && (int)src[pos] == 105) {
            pos = driver_scan_import_line(files, fid, src, slen, pos, scratch);
            at_sol = 0;
        } else {
            let c = (int)src[pos];
            at_sol = 0;
            if (c == 10) { at_sol = 1; }
            pos += 1;
        }
    }
    fail_steps("driver scan file imports", limit_source_bytes());
}

void driver_resolve_imports(struct Arena* arena, struct Files* files) {
    let scratch = arena_bytes(arena, 256);
    let i = 0;
    let steps = 0;
    while (steps < limit_source_files()) {
        steps += 1;
        if (i >= files.len) { return; }
        driver_scan_file_imports(files, i, scratch);
        i += 1;
    }
    fail_steps("driver resolve imports", limit_source_files());
}

int driver_run(struct Arena* arena, struct Files* files, struct Out* out, struct Out* err, int target, int emit_asm) {
    driver_resolve_imports(arena, files);
    struct Tokens tokens;
    tokens_init(&tokens, arena);
    if (driver_lex_all(&tokens, files, err) != 0) {
        return 1;
    }
    if (emit_asm == 4) {
        dbg_dump_tokens(out, &tokens, files);
        return 0;
    }
    struct Ast ast;
    ast_init(&ast, arena);
    struct Parser parser;
    parser_init(&parser, arena, &tokens, files, &ast, err);
    p_parse_all(&parser);
    if (parser.had_error != 0) {
        return 1;
    }
    struct Sema sema;
    sema_init(&sema, arena, &ast, &tokens, files, err);
    sema_check_all(&sema);
    if (sema.had_error != 0) {
        return 1;
    }
    return driver_dispatch(arena, &ast, &tokens, files, out, err, target, emit_asm);
}
