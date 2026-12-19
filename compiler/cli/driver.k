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
        let count = lex_file(tokens, files, i);
        if (driver_check_lex_errors(tokens, err, start, start + count) != 0) {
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

int driver_emit_native(struct Arena* arena, struct Ast* ast, struct Tokens* tokens, struct Files* files, struct Out* out, struct Out* err, int target, int trace) {
    struct X64 x;
    x64_init(&x, arena, ast, tokens, files, err, target);
    x.trace_enabled = trace;
    x_emit_all_fns(&x);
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
        ir_init(&ir, arena, ast, files);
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

int driver_run(struct Arena* arena, struct Files* files, struct Out* out, struct Out* err, int target, int emit_asm) {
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
