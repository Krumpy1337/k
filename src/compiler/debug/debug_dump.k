void dbg_write_file_line(struct Out* out, struct Files* files, int file, int off) {
    let ps = (int)files.path_start[file];
    let pl = (int)files.path_len[file];
    out_span(out, files.paths, ps, ps + pl, pl + 1);
    out_text(out, ":");
    let line = lint_count_newlines(file_source(files, file), 0, off, off + 1) + 1;
    out_decimal(out, line);
    out_text(out, " ");
}

void dbg_dump_tokens(struct Out* out, struct Tokens* tokens, struct Files* files) {
    out_text(out, "=== K DEBUG LEVEL 1: TOKENS ===\n");
    let id = 0;
    let steps = 0;
    while (steps < limit_tokens()) {
        steps = steps + 1;
        if (id >= tokens.len) {
            return;
        }
        let f = (int)tokens.file[id];
        let s = (int)tokens.start[id];
        dbg_write_file_line(out, files, f, s);
        dump_span(out, tokens, id);
        dump_payload(out, tokens, file_source(files, f), id);
        out_text(out, "\n");
        id = id + 1;
    }
    fail_steps("debug tokens", limit_tokens());
}

void dbg_dump_fields(struct Out* out, struct Ast* ast, struct Files* files, int sid) {
    let fstart = (int)ast.struct_field_start[sid];
    let flen = (int)ast.struct_field_len[sid];
    let i = 0;
    let steps = 0;
    while (steps < limit_fields()) {
        steps = steps + 1;
        if (i >= flen) {
            return;
        }
        let fid = fstart + i;
        let ff = (int)ast.field_file[fid];
        let fs = (int)ast.field_start[fid];
        let fe = (int)ast.field_end[fid];
        let ty = (int)ast.field_type[fid];
        out_text(out, "  +");
        out_decimal(out, (int)ast.field_offset[fid]);
        out_text(out, " ");
        out_span(out, file_source(files, ff), fs, fe, fe - fs + 1);
        out_text(out, " (size=");
        out_decimal(out, ast_type_size(ast, ty));
        out_text(out, ")\n");
        i = i + 1;
    }
    fail_steps("debug fields", limit_fields());
}

void dbg_dump_structs(struct Out* out, struct Ast* ast, struct Files* files) {
    let i = 0;
    let steps = 0;
    while (steps < limit_structs()) {
        steps = steps + 1;
        if (i >= ast.struct_len) {
            return;
        }
        let sf = (int)ast.struct_file[i];
        let ss = (int)ast.struct_start[i];
        let se = (int)ast.struct_end[i];
        out_text(out, "struct ");
        out_span(out, file_source(files, sf), ss, se, se - ss + 1);
        out_text(out, " (size=");
        out_decimal(out, (int)ast.struct_size[i]);
        out_text(out, ", align=");
        out_decimal(out, (int)ast.struct_align[i]);
        out_text(out, ")\n");
        dbg_dump_fields(out, ast, files, i);
        i = i + 1;
    }
    fail_steps("debug structs", limit_structs());
}

void dbg_dump_locals(struct Out* out, struct Ast* ast, struct Files* files, int fid) {
    let lstart = (int)ast.fn_local_start[fid];
    let llen = (int)ast.fn_local_len[fid];
    let i = 0;
    let steps = 0;
    while (steps < limit_locals()) {
        steps = steps + 1;
        if (i >= llen) {
            return;
        }
        let lid = lstart + i;
        let lf = (int)ast.local_file[lid];
        let ls = (int)ast.local_start[lid];
        let le = (int)ast.local_end[lid];
        let ty = (int)ast.local_type[lid];
        out_text(out, "  [rbp-");
        out_decimal(out, (int)ast.local_offset[lid]);
        out_text(out, "] ");
        out_span(out, file_source(files, lf), ls, le, le - ls + 1);
        out_text(out, " (size=");
        out_decimal(out, ast_type_size(ast, ty));
        out_text(out, ")\n");
        i = i + 1;
    }
    fail_steps("debug locals", limit_locals());
}

void dbg_dump_fns(struct Out* out, struct Ast* ast, struct Files* files) {
    let i = 0;
    let steps = 0;
    while (steps < limit_functions()) {
        steps = steps + 1;
        if (i >= ast.fn_len) {
            return;
        }
        let ff = (int)ast.fn_file[i];
        let fs = (int)ast.fn_start[i];
        let fe = (int)ast.fn_end[i];
        if ((int)ast.fn_is_extern[i] != 0) {
            out_text(out, "extern fn ");
            out_span(out, file_source(files, ff), fs, fe, fe - fs + 1);
            out_text(out, "\n");
        } else {
            out_text(out, "fn ");
            out_span(out, file_source(files, ff), fs, fe, fe - fs + 1);
            out_text(out, " (frame=");
            out_decimal(out, (int)ast.fn_frame_size[i]);
            out_text(out, ", params=");
            out_decimal(out, (int)ast.fn_param_len[i]);
            out_text(out, ", locals=");
            out_decimal(out, (int)ast.fn_local_len[i]);
            out_text(out, ")\n");
            dbg_dump_locals(out, ast, files, i);
        }
        i = i + 1;
    }
    fail_steps("debug fns", limit_functions());
}

void dbg_dump_ast(struct Out* out, struct Ast* ast, struct Files* files) {
    out_text(out, "=== K DEBUG LEVEL 2: AST & LAYOUT ===\n");
    dbg_dump_structs(out, ast, files);
    dbg_dump_fns(out, ast, files);
}

void dbg_dump_fn_map(struct Out* out, struct X64* x) {
    let ast = x.ast;
    let i = 0;
    let steps = 0;
    while (steps < limit_functions()) {
        steps = steps + 1;
        if (i >= ast.fn_len) {
            return;
        }
        if ((int)x.fn_emitted[i] != 0) {
            let ff = (int)ast.fn_file[i];
            let fs = (int)ast.fn_start[i];
            let fe = (int)ast.fn_end[i];
            out_text(out, "  +");
            out_decimal(out, (int)x.fn_pos[i]);
            out_text(out, " ");
            out_span(out, file_source(x.files, ff), fs, fe, fe - fs + 1);
            out_text(out, "\n");
        }
        i = i + 1;
    }
    fail_steps("debug fn map", limit_functions());
}

int dbg_dump_asm(struct Out* out, struct Arena* arena, struct Ast* ast, struct Tokens* tokens, struct Files* files, struct Out* err, int target) {
    out_text(out, "=== K DEBUG LEVEL 3: ASSEMBLY & MACHINE CODE MAP ===\n");
    struct Ir ir;
    ir_init(&ir, arena, ast, files, target);
    ir_lower_all(&ir);
    ir_opt_all(&ir);
    struct X64 x;
    x64_init_ir(&x, arena, &ir, tokens, err, target);
    x_ir_emit_all_fns(&x);
    out_text(out, ".text bytes: ");
    out_decimal(out, x.code_len);
    out_text(out, "\n.rodata bytes: ");
    out_decimal(out, x.rodata_len);
    out_text(out, "\nfixups: ");
    out_decimal(out, x.fix_len);
    out_text(out, "\nfunctions:\n");
    dbg_dump_fn_map(out, &x);
    out_text(out, "--- x86-64 assembly ---\n");
    struct Codegen cg;
    cg_init(&cg, arena, ast, tokens, files, out, err, target);
    cg_emit_all(&cg);
    return cg.had_error;
}
