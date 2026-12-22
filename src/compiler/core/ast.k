struct Ast {
    u64* struct_file;
    u64* struct_start;
    u64* struct_end;
    u64* struct_field_start;
    u64* struct_field_len;
    u64* struct_size;
    u64* struct_align; // 0 until sema lays the struct out
    u64* struct_defined;
    u64* struct_packed;
    u64* struct_min_align;
    int struct_len;

    u64* field_file;
    u64* field_start;
    u64* field_end;
    u64* field_type;
    u64* field_offset;
    int field_len;

    u64* fn_file;
    u64* fn_start;
    u64* fn_end;
    u64* fn_ret;
    u64* fn_param_start;
    u64* fn_param_len;
    u64* fn_is_extern;
    u64* fn_is_interrupt;
    u64* fn_is_pure;
    u64* fn_body_first;
    u64* fn_local_start;
    u64* fn_local_len;
    u64* fn_frame_size;
    u64* fn_open_tok;
    u64* fn_close_tok;
    int fn_len;

    u64* param_file;
    u64* param_start;
    u64* param_end;
    u64* param_type;
    u64* param_local;
    int param_len;

    u64* stmt_kind;
    u64* stmt_a;
    u64* stmt_b;
    u64* stmt_c;
    u64* stmt_d;
    u64* stmt_next;
    u64* stmt_tok;
    int stmt_len;

    u64* expr_kind;
    u64* expr_a;
    u64* expr_b;
    u64* expr_c;
    u64* expr_tok;
    u64* expr_type;
    int expr_len;

    u64* arg_expr;
    u64* arg_next;
    int arg_len;

    u64* local_file;
    u64* local_start;
    u64* local_end;
    u64* local_type;
    u64* local_offset;
    u64* local_scope;
    int local_len;

    u64* const_tok;
    u64* const_val;
    u64* const_init;
    int const_len;

    u64* global_file;
    u64* global_start;
    u64* global_end;
    u64* global_type;
    u64* global_count;
    u64* global_align;
    u64* global_offset;
    u64* global_init;
    int global_len;
    int bss_size;
}

void ast_init_decls(struct Ast* ast, struct Arena* arena) {
    let sc = limit_structs();
    ast.struct_file = arena_words(arena, sc);
    ast.struct_start = arena_words(arena, sc);
    ast.struct_end = arena_words(arena, sc);
    ast.struct_field_start = arena_words(arena, sc);
    ast.struct_field_len = arena_words(arena, sc);
    ast.struct_size = arena_words(arena, sc);
    ast.struct_align = arena_words(arena, sc);
    ast.struct_defined = arena_words(arena, sc);
    ast.struct_packed = arena_words(arena, sc);
    ast.struct_min_align = arena_words(arena, sc);
    ast.struct_len = 0;

    let fc = limit_fields();
    ast.field_file = arena_words(arena, fc);
    ast.field_start = arena_words(arena, fc);
    ast.field_end = arena_words(arena, fc);
    ast.field_type = arena_words(arena, fc);
    ast.field_offset = arena_words(arena, fc);
    ast.field_len = 0;
}

void ast_init_fns(struct Ast* ast, struct Arena* arena) {
    let fnc = limit_functions();
    ast.fn_file = arena_words(arena, fnc);
    ast.fn_start = arena_words(arena, fnc);
    ast.fn_end = arena_words(arena, fnc);
    ast.fn_ret = arena_words(arena, fnc);
    ast.fn_param_start = arena_words(arena, fnc);
    ast.fn_param_len = arena_words(arena, fnc);
    ast.fn_is_extern = arena_words(arena, fnc);
    ast.fn_is_interrupt = arena_words(arena, fnc);
    ast.fn_is_pure = arena_words(arena, fnc);
    ast.fn_body_first = arena_words(arena, fnc);
    ast.fn_local_start = arena_words(arena, fnc);
    ast.fn_local_len = arena_words(arena, fnc);
    ast.fn_frame_size = arena_words(arena, fnc);
    ast.fn_open_tok = arena_words(arena, fnc);
    ast.fn_close_tok = arena_words(arena, fnc);
    ast.fn_len = 0;

    let pc = limit_params();
    ast.param_file = arena_words(arena, pc);
    ast.param_start = arena_words(arena, pc);
    ast.param_end = arena_words(arena, pc);
    ast.param_type = arena_words(arena, pc);
    ast.param_local = arena_words(arena, pc);
    ast.param_len = 0;
}

void ast_init_bodies(struct Ast* ast, struct Arena* arena) {
    let stc = limit_stmts();
    ast.stmt_kind = arena_words(arena, stc);
    ast.stmt_a = arena_words(arena, stc);
    ast.stmt_b = arena_words(arena, stc);
    ast.stmt_c = arena_words(arena, stc);
    ast.stmt_d = arena_words(arena, stc);
    ast.stmt_next = arena_words(arena, stc);
    ast.stmt_tok = arena_words(arena, stc);
    ast.stmt_len = 0;

    let ec = limit_exprs();
    ast.expr_kind = arena_words(arena, ec);
    ast.expr_a = arena_words(arena, ec);
    ast.expr_b = arena_words(arena, ec);
    ast.expr_c = arena_words(arena, ec);
    ast.expr_tok = arena_words(arena, ec);
    ast.expr_type = arena_words(arena, ec);
    ast.expr_len = 0;
}

void ast_init_static(struct Ast* ast, struct Arena* arena) {
    let cc = limit_consts();
    ast.const_tok = arena_words(arena, cc);
    ast.const_val = arena_words(arena, cc);
    ast.const_init = arena_words(arena, cc);
    ast.const_len = 0;

    let gc = limit_globals();
    ast.global_file = arena_words(arena, gc);
    ast.global_start = arena_words(arena, gc);
    ast.global_end = arena_words(arena, gc);
    ast.global_type = arena_words(arena, gc);
    ast.global_count = arena_words(arena, gc);
    ast.global_align = arena_words(arena, gc);
    ast.global_offset = arena_words(arena, gc);
    ast.global_init = arena_words(arena, gc);
    ast.global_len = 0;
    ast.bss_size = 0;
}

void ast_init(struct Ast* ast, struct Arena* arena) {
    ast_init_decls(ast, arena);
    ast_init_fns(ast, arena);
    ast_init_bodies(ast, arena);
    ast_init_static(ast, arena);

    let ac = limit_args();
    ast.arg_expr = arena_words(arena, ac);
    ast.arg_next = arena_words(arena, ac);
    ast.arg_len = 0;

    let lc = limit_locals();
    ast.local_file = arena_words(arena, lc);
    ast.local_start = arena_words(arena, lc);
    ast.local_end = arena_words(arena, lc);
    ast.local_type = arena_words(arena, lc);
    ast.local_offset = arena_words(arena, lc);
    ast.local_scope = arena_words(arena, lc);
    ast.local_len = 0;
}

int ast_new_expr(struct Ast* ast, int kind, int a, int b, int c, int tok) {
    if (ast.expr_len >= limit_exprs()) {
        fail_capacity("exprs", limit_exprs());
    }
    let id = ast.expr_len;
    ast.expr_kind[id] = (u64)kind;
    ast.expr_a[id] = (u64)a;
    ast.expr_b[id] = (u64)b;
    ast.expr_c[id] = (u64)c;
    ast.expr_tok[id] = (u64)tok;
    ast.expr_type[id] = (u64)0;
    ast.expr_len = id + 1;
    return id;
}

int ast_new_stmt(struct Ast* ast, int kind, int a, int b, int c, int d, int tok) {
    if (ast.stmt_len >= limit_stmts()) {
        fail_capacity("stmts", limit_stmts());
    }
    let id = ast.stmt_len;
    ast.stmt_kind[id] = (u64)kind;
    ast.stmt_a[id] = (u64)a;
    ast.stmt_b[id] = (u64)b;
    ast.stmt_c[id] = (u64)c;
    ast.stmt_d[id] = (u64)d;
    ast.stmt_next[id] = (u64)0 - (u64)1;
    ast.stmt_tok[id] = (u64)tok;
    ast.stmt_len = id + 1;
    return id;
}

int ast_new_arg(struct Ast* ast, int expr_id) {
    if (ast.arg_len >= limit_args()) {
        fail_capacity("args", limit_args());
    }
    let id = ast.arg_len;
    ast.arg_expr[id] = (u64)expr_id;
    ast.arg_next[id] = (u64)0 - (u64)1;
    ast.arg_len = id + 1;
    return id;
}

int ast_type_size(struct Ast* ast, int ty) {
    if (ty_is_ptr(ty)) {
        return 8;
    }
    if (ty_is_struct_base(ty)) {
        return (int)ast.struct_size[ty_struct_id(ty)];
    }
    return ty_prim_size(ty_base(ty));
}

int ast_type_align(struct Ast* ast, int ty) {
    if (ty_is_ptr(ty)) {
        return 8;
    }
    if (ty_is_struct_base(ty)) {
        return (int)ast.struct_align[ty_struct_id(ty)];
    }
    let sz = ty_prim_size(ty_base(ty));
    if (sz < 1) {
        return 1;
    }
    return sz;
}
