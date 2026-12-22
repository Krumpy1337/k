char* keyword_text(int kind) {
    if (kind == 4) { return "int"; }
    if (kind == 5) { return "char"; }
    if (kind == 6) { return "u8"; }
    if (kind == 7) { return "u16"; }
    if (kind == 8) { return "u32"; }
    if (kind == 9) { return "u64"; }
    if (kind == 10) { return "i32"; }
    if (kind == 11) { return "i64"; }
    if (kind == 12) { return "bool"; }
    if (kind == 13) { return "struct"; }
    if (kind == 14) { return "extern"; }
    if (kind == 15) { return "if"; }
    if (kind == 16) { return "else"; }
    if (kind == 17) { return "while"; }
    if (kind == 18) { return "return"; }
    if (kind == 19) { return "let"; }
    if (kind == 20) { return "true"; }
    return "false";
}

char* punct_text(int kind) {
    if (kind == 22) { return "+"; }
    if (kind == 23) { return "-"; }
    if (kind == 24) { return "*"; }
    if (kind == 25) { return "/"; }
    if (kind == 26) { return "="; }
    if (kind == 27) { return "=="; }
    if (kind == 28) { return "!="; }
    if (kind == 29) { return "<"; }
    if (kind == 30) { return "<="; }
    if (kind == 31) { return ">"; }
    if (kind == 32) { return ">="; }
    if (kind == 33) { return "&"; }
    if (kind == 34) { return "|"; }
    if (kind == 35) { return "^"; }
    if (kind == 36) { return "~"; }
    if (kind == 37) { return "<<"; }
    if (kind == 38) { return ">>"; }
    if (kind == 39) { return ";"; }
    if (kind == 40) { return ","; }
    if (kind == 41) { return "("; }
    if (kind == 42) { return ")"; }
    if (kind == 43) { return "{"; }
    if (kind == 44) { return "}"; }
    if (kind == 45) { return "["; }
    if (kind == 46) { return "]"; }
    if (kind == 47) { return "."; }
    if (kind == 50) { return "%"; }
    if (kind == 51) { return "!"; }
    if (kind == 52) { return "&&"; }
    if (kind == 53) { return "||"; }
    if (kind == 54) { return "+="; }
    if (kind == 55) { return "-="; }
    if (kind == 56) { return "*="; }
    if (kind == 57) { return "/="; }
    if (kind == 59) { return "%="; }
    if (kind == 60) { return "&="; }
    if (kind == 61) { return "|="; }
    if (kind == 62) { return "^="; }
    if (kind == 63) { return "<<="; }
    if (kind == 64) { return ">>="; }
    if (kind == 65) { return ".."; }
    return "eof";
}

char* lex_error_text(int code) {
    if (code == 1) { return "unknown character escape `\\"; }
    if (code == 2) { return "unterminated character literal"; }
    if (code == 3) { return "invalid character byte 0x"; }
    if (code == 4) { return "character literal must contain one character"; }
    if (code == 5) { return "unknown string escape `\\"; }
    if (code == 6) { return "unterminated string literal"; }
    if (code == 7) { return "invalid string byte 0x"; }
    return "unexpected byte 0x";
}

void dump_string(struct Out* out, u8* source, int start, int end, int fuel) {
    let at = start;
    let steps = 0;
    while (steps < fuel) {
        steps = steps + 1;
        if (at >= end) {
            return;
        }
        if (at > start) {
            out_text(out, ", ");
        }
        if ((int)source[at] == 92) {
            out_decimal(out, escape_value((int)source[at + 1], 34));
            at = at + 2;
        } else {
            out_decimal(out, (int)source[at]);
            at = at + 1;
        }
    }
    fail_steps("lex output string", fuel);
}

void dump_payload(struct Out* out, struct Tokens* tokens, u8* source, int id) {
    let kind = (int)tokens.kind[id];
    let start = (int)tokens.start[id];
    let end = (int)tokens.end[id];
    if (kind == 0) {
        out_text(out, "identifier(");
        out_span(out, source, start, end, end - start + 1);
        out_text(out, ")");
        return;
    }
    if (kind == 1) {
        out_text(out, "integer(");
        out_span(out, source, start, end, end - start + 1);
        out_text(out, ")");
        return;
    }
    if (kind == 2) {
        out_text(out, "character(");
        out_decimal(out, (int)tokens.value[id]);
        out_text(out, ")");
        return;
    }
    if (kind == 3) {
        out_text(out, "string([");
        dump_string(out, source, start + 1, end - 1, end - start);
        out_text(out, "])");
        return;
    }
    if (kind < 22) {
        out_text(out, keyword_text(kind));
        return;
    }
    out_text(out, punct_text(kind));
}

void dump_span(struct Out* out, struct Tokens* tokens, int id) {
    out_decimal(out, (int)tokens.start[id]);
    out_text(out, "..");
    out_decimal(out, (int)tokens.end[id]);
    out_text(out, ": ");
}

void dump_error(struct Out* err, struct Tokens* tokens, int id) {
    let code = (int)tokens.value[id] / 256;
    let value = (int)tokens.value[id] - code * 256;
    out_text(err, "lex error at ");
    dump_span(err, tokens, id);
    out_text(err, lex_error_text(code));
    if (code == 1) {
        out_decimal(err, value);
        out_text(err, "`");
    }
    if (code == 5) {
        out_decimal(err, value);
        out_text(err, "`");
    }
    if (code == 3) {
        out_hex_byte(err, value);
    }
    if (code == 7) {
        out_hex_byte(err, value);
    }
    if (code == 8) {
        out_hex_byte(err, value);
    }
    out_text(err, "\n");
}

int dump_tokens(struct Out* out, struct Out* err, struct Tokens* tokens, u8* source, int fuel) {
    let id = 0;
    let errors = 0;
    let steps = 0;
    while (steps < fuel) {
        steps = steps + 1;
        if (id == tokens.len) {
            return errors;
        }
        if ((int)tokens.kind[id] == 49) {
            dump_error(err, tokens, id);
            errors = errors + 1;
        } else {
            dump_span(out, tokens, id);
            dump_payload(out, tokens, source, id);
            out_text(out, "\n");
        }
        id = id + 1;
    }
    fail_steps("lex output", fuel);
    return errors;
}

int command_lex(struct Arena* arena, struct Files* files, struct Out* out, struct Out* err) {
    struct Tokens tokens;
    tokens_init(&tokens, arena);
    let file = file_load(files, 2);
    let count = lex_file(&tokens, files, file);
    let errors = dump_tokens(out, err, &tokens, file_source(files, file), count + 1);
    if (errors == 0) {
        out_text(out, "eof\n");
    }
    out_flush(out);
    out_flush(err);
    if (errors == 0) {
        return 0;
    }
    return 1;
}

int parse_target_arg(struct Files* files, int index) {
    if (arg_is(files, index, "x86_64-unknown-linux-gnu")) { return 0; }
    if (arg_is(files, index, "linux-x86_64")) { return 0; }
    if (arg_is(files, index, "x86_64-krumpyos")) { return 1; }
    if (arg_is(files, index, "krumpyos-x86_64")) { return 1; }
    if (arg_is(files, index, "x86_64-windows")) { return 2; }
    if (arg_is(files, index, "windows-x86_64")) { return 2; }
    if (arg_is(files, index, "x86_64-uefi")) { return 3; }
    if (arg_is(files, index, "uefi-x86_64")) { return 3; }
    if (arg_is(files, index, "aarch64-apple-darwin")) { return 4; }
    if (arg_is(files, index, "arm64-macos")) { return 4; }
    if (arg_is(files, index, "aarch64-unknown-linux-gnu")) { return 5; }
    if (arg_is(files, index, "aarch64-linux")) { return 5; }
    if (arg_is(files, index, "aarch64-uefi")) { return 6; }
    if (arg_is(files, index, "uefi-aarch64")) { return 6; }
    if (arg_is(files, index, "aarch64-krumpyos")) { return 7; }
    if (arg_is(files, index, "krumpyos-aarch64")) { return 7; }
    if (arg_is(files, index, "x86_64-kos")) { return 8; }
    if (arg_is(files, index, "kos-x86_64")) { return 8; }
    if (arg_is(files, index, "x86_64-krumpyos-user")) { return 8; }
    if (arg_is(files, index, "aarch64-kos")) { return 9; }
    if (arg_is(files, index, "kos-aarch64")) { return 9; }
    return -1;
}

int command_check(struct Arena* arena, struct Files* files, struct Out* out, struct Out* err, int argc) {
    let i = 2;
    let steps = 0;
    while (steps < limit_source_files()) {
        steps = steps + 1;
        if (i >= argc) {
            let rc = driver_run(arena, files, out, err, 0, 0);
            out_flush(err);
            return rc;
        }
        let fid = file_load(files, i);
        if (fid < 0) {
            return 1;
        }
        i = i + 1;
    }
    fail_steps("cli check args", limit_source_files());
    return 1;
}

int cli_load_or_target(struct Files* files, int index, int cur_target) {
    let t = parse_target_arg(files, index);
    if (t >= 0) {
        return t;
    }
    let fid = file_load(files, index);
    if (fid < 0) {
        return -2;
    }
    return cur_target;
}

int command_compile_from(struct Arena* arena, struct Files* files, struct Out* out, struct Out* err, int argc, int start_i, int emit_mode) {
    let target = 0;
    let out_arg = -1;
    let i = start_i;
    let steps = 0;
    while (steps < limit_source_files()) {
        steps = steps + 1;
        if (i >= argc) {
            return finish_compile(arena, files, out, err, target, out_arg, emit_mode);
        }
        if (arg_is(files, i, "-o")) {
            out_arg = i + 1;
            i = i + 2;
        } else {
            let next_t = cli_load_or_target(files, i, target);
            if (next_t == -2) {
                return 1;
            }
            target = next_t;
            i = i + 1;
        }
    }
    fail_steps("cli compile args", limit_source_files());
    return 1;
}

int command_compile(struct Arena* arena, struct Files* files, struct Out* out, struct Out* err, int argc, int emit_mode) {
    return command_compile_from(arena, files, out, err, argc, 2, emit_mode);
}

int finish_compile(struct Arena* arena, struct Files* files, struct Out* out, struct Out* err, int target, int out_arg, int emit_mode) {
    if (files.len == 0) {
        return fail_usage();
    }
    if (out_arg < 0) {
        return fail_usage();
    }
    let rc = driver_run(arena, files, out, err, target, emit_mode);
    out_flush(err);
    if (rc != 0) {
        return rc;
    }
    let plen = arg_load(files, out_arg);
    let pbase = (u8*)((int)files.paths + files.paths_len);
    if (out_write_file(out, pbase, plen) < 0) {
        write_text(2, "error: cannot write output file\n");
        return 1;
    }
    return 0;
}

void cli_print_ok_files(struct Files* files, struct Out* out) {
    let i = 0;
    let steps = 0;
    while (steps < limit_source_files()) {
        steps = steps + 1;
        if (i >= files.len) {
            out_flush(out);
            return;
        }
        out_text(out, "ok: ");
        let ps = (int)files.path_start[i];
        let pl = (int)files.path_len[i];
        out_span(out, files.paths, ps, ps + pl, pl + 1);
        out_text(out, "\n");
        i = i + 1;
    }
    fail_steps("cli ok files", limit_source_files());
}

int command_lint(struct Arena* arena, struct Files* files, struct Out* out, struct Out* err, int argc) {
    let i = 2;
    let steps = 0;
    while (steps < limit_source_files()) {
        steps = steps + 1;
        if (i >= argc) {
            let rc = driver_run(arena, files, out, err, 0, 3);
            out_flush(err);
            if (rc == 0) {
                cli_print_ok_files(files, out);
            }
            return rc;
        }
        let fid = file_load(files, i);
        if (fid < 0) {
            return 1;
        }
        i = i + 1;
    }
    fail_steps("cli lint args", limit_source_files());
    return 1;
}

int finish_debug_dump(struct Arena* arena, struct Files* files, struct Out* out, struct Out* err, int target, int out_arg, int emit_mode) {
    if (files.len == 0) {
        return fail_usage();
    }
    let rc = driver_run(arena, files, out, err, target, emit_mode);
    out_flush(err);
    if (rc != 0) {
        return rc;
    }
    if (out_arg < 0) {
        out_flush(out);
        return 0;
    }
    let plen = arg_load(files, out_arg);
    let pbase = (u8*)((int)files.paths + files.paths_len);
    if (out_write_file(out, pbase, plen) < 0) {
        write_text(2, "error: cannot write output file\n");
        return 1;
    }
    return 0;
}

int command_debug_dump(struct Arena* arena, struct Files* files, struct Out* out, struct Out* err, int argc, int start_i, int emit_mode) {
    let target = 0;
    let out_arg = -1;
    let i = start_i;
    let steps = 0;
    while (steps < limit_source_files()) {
        steps = steps + 1;
        if (i >= argc) {
            return finish_debug_dump(arena, files, out, err, target, out_arg, emit_mode);
        }
        if (arg_is(files, i, "-o")) {
            out_arg = i + 1;
            i = i + 2;
        } else {
            let next_t = cli_load_or_target(files, i, target);
            if (next_t == -2) {
                return 1;
            }
            target = next_t;
            i = i + 1;
        }
    }
    fail_steps("cli debug args", limit_source_files());
    return 1;
}

int command_debug(struct Arena* arena, struct Files* files, struct Out* out, struct Out* err, int argc) {
    if (arg_is(files, 2, "tokens")) {
        return command_debug_dump(arena, files, out, err, argc, 3, 4);
    }
    if (arg_is(files, 2, "ast")) {
        return command_debug_dump(arena, files, out, err, argc, 3, 5);
    }
    if (arg_is(files, 2, "asm")) {
        return command_debug_dump(arena, files, out, err, argc, 3, 6);
    }
    if (arg_is(files, 2, "ir")) {
        return command_debug_dump(arena, files, out, err, argc, 3, 8);
    }
    if (arg_is(files, 2, "trace")) {
        return command_compile_from(arena, files, out, err, argc, 3, 7);
    }
    return command_compile_from(arena, files, out, err, argc, 2, 7);
}

int command_run_exec(struct Out* out, int is_win, int h_crt) {
    if (is_win != 0) {
        let p = ".k_run.exe";
        if (out_write_file(out, (u8*)p, 10) < 0) {
            write_text(2, "error: cannot write .k_run.exe\n");
            return 1;
        }
        let sys_fn = k_rt_dlsym(h_crt, (int)"system");
        if (sys_fn == 0) { return 1; }
        let rc = (int)call_fn((u64)sys_fn, (u64)p, (u64)0, (u64)0, (u64)0);
        return rc;
    }
    let lp = ".k_run";
    if (out_write_file(out, (u8*)lp, 6) < 0) {
        write_text(2, "error: cannot write .k_run\n");
        return 1;
    }
    write_text(1, "built .k_run\n");
    return 0;
}

int command_run(struct Arena* arena, struct Files* files, struct Out* out, struct Out* err, int argc) {
    let i = 2;
    let steps = 0;
    while (steps < limit_source_files()) {
        steps += 1;
        if (i >= argc) {
            let h_crt = k_rt_dlopen((int)"msvcrt.dll");
            let is_win = 0;
            let target = 0;
            if (h_crt != 0) { is_win = 1; target = 2; }
            let rc = driver_run(arena, files, out, err, target, 2);
            out_flush(err);
            if (rc != 0) { return rc; }
            return command_run_exec(out, is_win, h_crt);
        }
        let fid = file_load(files, i);
        if (fid < 0) { return 1; }
        i += 1;
    }
    fail_steps("cli run args", limit_source_files());
    return 1;
}

int fail_usage() {
    write_text(2, "error: usage: k lex <file> | k check <srcs...> | k lint <srcs...> | k run <srcs...> | k compile <srcs...> -o <out.s> [target] | k build <srcs...> -o <exe> [target] | k debug [tokens|ast|ir|asm|trace] <srcs...> [-o <out>] [target]\n");
    return 2;
}

int cli_run(int base) {
    struct Arena arena;
    arena_init(&arena, base, limit_arena_bytes());
    struct Files files;
    files_init(&files, &arena);
    struct Out out;
    out_init(&out, &arena, limit_output_bytes(), 1, "output bytes");
    struct Out err;
    out_init(&err, &arena, limit_error_bytes(), 2, "error bytes");
    let argc = k_rt_argc();
    if (argc < 2) {
        return fail_usage();
    }
    if (arg_is(&files, 1, "check")) {
        if (argc >= 3) {
            return command_check(&arena, &files, &out, &err, argc);
        }
    }
    if (arg_is(&files, 1, "lint")) {
        if (argc >= 3) {
            return command_lint(&arena, &files, &out, &err, argc);
        }
    }
    if (arg_is(&files, 1, "compile")) {
        if (argc >= 5) {
            return command_compile(&arena, &files, &out, &err, argc, 1);
        }
    }
    if (arg_is(&files, 1, "build")) {
        if (argc >= 5) {
            return command_compile(&arena, &files, &out, &err, argc, 2);
        }
    }
    if (arg_is(&files, 1, "run")) {
        if (argc >= 3) {
            return command_run(&arena, &files, &out, &err, argc);
        }
    }
    if (arg_is(&files, 1, "debug")) {
        if (argc >= 3) {
            return command_debug(&arena, &files, &out, &err, argc);
        }
    }
    if (arg_is(&files, 1, "lex")) {
        if (argc == 3) {
            return command_lex(&arena, &files, &out, &err);
        }
    }
    return fail_usage();
}
