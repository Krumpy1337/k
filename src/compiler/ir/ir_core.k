enum IrOp {
    IR_NOP = 0,
    IR_CONST = 1,
    IR_COPY = 2,
    IR_PARAM = 3,
    IR_ADD = 4,
    IR_SUB = 5,
    IR_MUL = 6,
    IR_DIV = 7,
    IR_MOD = 8,
    IR_AND = 9,
    IR_OR = 10,
    IR_XOR = 11,
    IR_SHL = 12,
    IR_SHR = 13,
    IR_NEG = 14,
    IR_NOT = 15,
    IR_CMP = 16,
    IR_LOAD_LOCAL = 17,
    IR_STORE_LOCAL = 18,
    IR_LOAD_MEM = 19,
    IR_STORE_MEM = 20,
    IR_CALL = 21,
    IR_JMP = 22,
    IR_BR = 23,
    IR_RET = 24,
    IR_ADDR_GLOBAL = 25,
    IR_ADDR_LOCAL = 26,
    IR_ARG = 27,
    IR_STR = 28,
    IR_LNOT = 29,
    IR_CAST = 30,
    IR_ADDR_FN = 31,
    IR_CALL_IND = 32,
    IR_LOAD_VOL = 33,
    IR_STORE_VOL = 34,
    IR_INTRINSIC = 35,
    IR_BLK_ARG = 36,
    IR_BLK_PARAM = 37
}

struct Ir {
    struct Ast* ast;
    struct Files* files;
    int target;
    u8* inst_op;
    u32* inst_ty;
    u64* inst_a;
    u64* inst_b;
    u64* inst_c;
    u32* inst_blk;
    u8* inst_live;
    u32* inst_io;
    u32* inst_mem;
    int inst_len;

    u64* blk_first;
    u64* blk_last;
    u64* blk_succ0;
    u64* blk_succ1;
    int blk_len;

    u64* fn_blk_start;
    u64* fn_blk_len;
    u64* fn_inst_start;
    u64* fn_inst_len;

    u64* expr_val;
    u64* wk_kind;
    u64* wk_id;
    u64* wk_flag;
    int wk_len;
    u64* sk_kind;
    u64* sk_a;
    u64* sk_b;
    int sk_len;
    int cur_blk;
    int cur_io;
    int cur_mem;
    int loop_cont_blk;
    int loop_end_blk;
}

struct IrSelect {
    int kind;
    int local;
    int t_start;
    int t_end;
    int t_store;
    int t_val;
    int f_start;
    int f_end;
    int f_store;
    int f_val;
    int join_blk;
    int end_id;
}

void ir_init(struct Ir* ir, struct Arena* arena, struct Ast* ast, struct Files* files, int target) {
    ir.ast = ast;
    ir.files = files;
    ir.target = target;
    let ic = limit_ir_insts();
    ir.inst_op = arena_bytes(arena, ic);
    ir.inst_ty = arena_u32s(arena, ic);
    ir.inst_a = arena_words(arena, ic);
    ir.inst_b = arena_words(arena, ic);
    ir.inst_c = arena_words(arena, ic);
    ir.inst_blk = arena_u32s(arena, ic);
    ir.inst_live = arena_bytes(arena, ic);
    ir.inst_io = arena_u32s(arena, ic);
    ir.inst_mem = arena_u32s(arena, ic);
    ir.inst_len = 0;

    let bc = limit_ir_blocks();
    ir.blk_first = arena_words(arena, bc);
    ir.blk_last = arena_words(arena, bc);
    ir.blk_succ0 = arena_words(arena, bc);
    ir.blk_succ1 = arena_words(arena, bc);
    ir.blk_len = 0;

    let fc = limit_functions();
    ir.fn_blk_start = arena_words(arena, fc);
    ir.fn_blk_len = arena_words(arena, fc);
    ir.fn_inst_start = arena_words(arena, fc);
    ir.fn_inst_len = arena_words(arena, fc);

    ir.expr_val = arena_words(arena, limit_exprs());
    ir.wk_kind = arena_words(arena, limit_eval_stack());
    ir.wk_id = arena_words(arena, limit_eval_stack());
    ir.wk_flag = arena_words(arena, limit_eval_stack());
    ir.wk_len = 0;
    ir.sk_kind = arena_words(arena, limit_parse_stack());
    ir.sk_a = arena_words(arena, limit_parse_stack());
    ir.sk_b = arena_words(arena, limit_parse_stack());
    ir.sk_len = 0;
    ir.cur_blk = 0;
    ir.cur_io = 0;
    ir.cur_mem = 0;
    ir.loop_cont_blk = -1;
    ir.loop_end_blk = -1;
}

int ir_new_blk(struct Ir* ir) {
    if (ir.blk_len >= limit_ir_blocks()) {
        fail_capacity("ir blocks", limit_ir_blocks());
    }
    let bid = ir.blk_len;
    let none = (u64)0 - (u64)1;
    ir.blk_first[bid] = none;
    ir.blk_last[bid] = none;
    ir.blk_succ0[bid] = none;
    ir.blk_succ1[bid] = none;
    ir.blk_len = bid + 1;
    return bid;
}

int ir_emit(struct Ir* ir, int op, int ty, int a, int b, int c) {
    if (ir.inst_len >= limit_ir_insts()) {
        fail_capacity("ir insts", limit_ir_insts());
    }
    let id = ir.inst_len;
    ir.inst_op[id] = (u8)op;
    ir.inst_ty[id] = (u32)ty;
    ir.inst_a[id] = (u64)a;
    ir.inst_b[id] = (u64)b;
    ir.inst_c[id] = (u64)c;
    ir.inst_blk[id] = (u32)ir.cur_blk;
    ir.inst_live[id] = (u8)1;
    ir.inst_io[id] = (u32)0;
    ir.inst_mem[id] = (u32)0;
    ir.inst_len = id + 1;
    if ((int)ir.blk_first[ir.cur_blk] < 0) {
        ir.blk_first[ir.cur_blk] = (u64)id;
    }
    ir.blk_last[ir.cur_blk] = (u64)id;
    return id;
}

int ir_emit_io(struct Ir* ir, int op, int ty, int a, int b, int c, bool touches_mem) {
    let id = ir_emit(ir, op, ty, a, b, c);
    ir.cur_io += 1;
    ir.inst_io[id] = (u32)ir.cur_io;
    if (touches_mem) {
        ir.cur_mem += 1;
        ir.inst_mem[id] = (u32)ir.cur_mem;
    }
    return id;
}

char* ir_op_name(int op) {
    if (op == IR_CONST) { return "const"; }
    if (op == IR_COPY) { return "copy"; }
    if (op == IR_PARAM) { return "param"; }
    if (op == IR_ADD) { return "add"; }
    if (op == IR_SUB) { return "sub"; }
    if (op == IR_MUL) { return "mul"; }
    if (op == IR_DIV) { return "div"; }
    if (op == IR_MOD) { return "mod"; }
    if (op == IR_AND) { return "and"; }
    if (op == IR_OR) { return "or"; }
    if (op == IR_XOR) { return "xor"; }
    if (op == IR_SHL) { return "shl"; }
    if (op == IR_SHR) { return "shr"; }
    if (op == IR_NEG) { return "neg"; }
    if (op == IR_NOT) { return "not"; }
    if (op == IR_CMP) { return "cmp"; }
    if (op == IR_LOAD_LOCAL) { return "load.l"; }
    if (op == IR_STORE_LOCAL) { return "store.l"; }
    if (op == IR_LOAD_MEM) { return "load.m"; }
    if (op == IR_STORE_MEM) { return "store.m"; }
    if (op == IR_CALL) { return "call"; }
    if (op == IR_JMP) { return "jmp"; }
    if (op == IR_BR) { return "br"; }
    if (op == IR_RET) { return "ret"; }
    if (op == IR_ADDR_GLOBAL) { return "addr.g"; }
    if (op == IR_ADDR_LOCAL) { return "addr.l"; }
    if (op == IR_ARG) { return "arg"; }
    if (op == IR_STR) { return "str"; }
    if (op == IR_LNOT) { return "lnot"; }
    if (op == IR_CAST) { return "cast"; }
    if (op == IR_ADDR_FN) { return "addr.fn"; }
    if (op == IR_CALL_IND) { return "call.ind"; }
    if (op == IR_LOAD_VOL) { return "load.vol"; }
    if (op == IR_STORE_VOL) { return "store.vol"; }
    if (op == IR_INTRINSIC) { return "intrin"; }
    if (op == IR_BLK_ARG) { return "blk.arg"; }
    if (op == IR_BLK_PARAM) { return "blk.param"; }
    return "nop";
}

bool ir_op_is_pure(int op) {
    if (op >= IR_CONST && op <= IR_CMP) { return true; }
    if (op == IR_ADDR_GLOBAL || op == IR_ADDR_LOCAL || op == IR_STR) { return true; }
    return op == IR_LNOT || op == IR_CAST || op == IR_ADDR_FN;
}

bool ir_op_is_bin(int op) {
    return op >= IR_ADD && op <= IR_SHR;
}

void ir_dump_inst(struct Out* out, struct Ir* ir, int id) {
    let op = (int)ir.inst_op[id];
    if (op == IR_NOP) { return; }
    out_text(out, "    v");
    out_decimal(out, id);
    out_text(out, " = ");
    out_text(out, ir_op_name(op));
    out_text(out, " ");
    out_decimal(out, (int)ir.inst_a[id]);
    let two_ops = ir_op_is_bin(op) || op == IR_CMP || op == IR_STORE_LOCAL || op == IR_STORE_MEM || op == IR_BR;
    if (two_ops || op == IR_CAST || op == IR_CALL_IND || op == IR_STORE_VOL || op == IR_INTRINSIC || op == IR_BLK_ARG || op == IR_ARG) {
        out_text(out, ", ");
        out_decimal(out, (int)ir.inst_b[id]);
    }
    if (op == IR_CMP || op == IR_BR) {
        out_text(out, ", ");
        out_decimal(out, (int)ir.inst_c[id]);
    }
    if ((int)ir.inst_io[id] > 0) {
        out_text(out, " [io#");
        out_decimal(out, (int)ir.inst_io[id]);
        out_text(out, "]");
    }
    if ((int)ir.inst_mem[id] > 0) {
        out_text(out, " [mem#");
        out_decimal(out, (int)ir.inst_mem[id]);
        out_text(out, "]");
    }
    out_text(out, "\n");
}

void ir_dump_fn(struct Out* out, struct Ir* ir, int fid) {
    let ast = ir.ast;
    if ((int)ast.fn_is_pure[fid] != 0) { out_text(out, "pure "); }
    out_text(out, "fn ");
    let ff = (int)ast.fn_file[fid];
    let fs = (int)ast.fn_start[fid];
    let fe = (int)ast.fn_end[fid];
    out_span(out, file_source(ir.files, ff), fs, fe, fe - fs + 1);
    out_text(out, ":\n");
    let start = (int)ir.fn_inst_start[fid];
    let count = (int)ir.fn_inst_len[fid];
    let cur_b = -1;
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) { return; }
        let id = start + i;
        let b = (int)ir.inst_blk[id];
        if (b != cur_b && (int)ir.inst_op[id] != IR_NOP) {
            cur_b = b;
            out_text(out, "  bb");
            out_decimal(out, b);
            out_text(out, ":\n");
        }
        ir_dump_inst(out, ir, id);
        i += 1;
    }
    fail_steps("ir dump fn", limit_ir_insts());
}

void ir_dump_all(struct Out* out, struct Ir* ir) {
    let i = 0;
    let steps = 0;
    while (steps < limit_functions()) {
        steps += 1;
        if (i >= ir.ast.fn_len) { return; }
        if ((int)ir.ast.fn_is_extern[i] == 0) {
            ir_dump_fn(out, ir, i);
        }
        i += 1;
    }
    fail_steps("ir dump all", limit_functions());
}

int ir_storage_ty(int ty) {
    if (!ty_is_ptr(ty) && ty_base(ty) == 9) { return ty_u8(); }
    return ty;
}

bool ir_blk_only_pred(struct Ir* ir, int start, int count, int br_id, int target_blk) {
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) { return true; }
        let id = start + i;
        let op = (int)ir.inst_op[id];
        if (id != br_id) {
            if (op == IR_JMP && (int)ir.inst_a[id] == target_blk) { return false; }
            if (op == IR_BR && ((int)ir.inst_b[id] == target_blk || (int)ir.inst_c[id] == target_blk)) { return false; }
        }
        i += 1;
    }
    fail_steps("ir only pred", limit_ir_insts());
    return false;
}

int ir_blk_end(struct Ir* ir, int start, int count, int from_i, int blk) {
    let j = from_i;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (j >= start + count || (int)ir.inst_blk[j] != blk) { return j; }
        j += 1;
    }
    fail_steps("ir blk end", limit_ir_insts());
    return from_i;
}

bool ir_select_op_ok(struct Ir* ir, int id) {
    let op = (int)ir.inst_op[id];
    if (op == IR_NOP || op == IR_CONST || op == IR_LOAD_LOCAL) { return true; }
    if (ty_is_float((int)ir.inst_ty[id])) { return false; }
    if (op == IR_ADD || op == IR_SUB || op == IR_MUL || op == IR_AND || op == IR_OR || op == IR_XOR) { return true; }
    return (op == IR_SHL || op == IR_SHR) && (int)ir.inst_op[(int)ir.inst_b[id]] == IR_CONST;
}

int ir_select_arm_store(struct Ir* ir, int from_i, int end_i, int join_blk) {
    let last = end_i - 1;
    if (last < from_i || (int)ir.inst_op[last] != IR_JMP || (int)ir.inst_a[last] != join_blk) { return -1; }
    let st = -1;
    for (k in 0..12) {
        let pos = from_i + k;
        if (pos == last) { return st; }
        let op = (int)ir.inst_op[pos];
        if (st >= 0 && op != IR_NOP) { return -1; }
        if (op == IR_STORE_LOCAL) { st = pos; }
        else if (!ir_select_op_ok(ir, pos)) { return -1; }
    }
    return -1;
}

bool ir_select_is_const_step(struct Ir* ir, int val_id, int lid) {
    let op = (int)ir.inst_op[val_id];
    if (op != IR_ADD && op != IR_SUB) { return false; }
    let ia = (int)ir.inst_a[val_id];
    let ib = (int)ir.inst_b[val_id];
    return (int)ir.inst_op[ia] == IR_LOAD_LOCAL && (int)ir.inst_a[ia] == lid && (int)ir.inst_op[ib] == IR_CONST;
}

bool ir_select_match_else(struct Ir* ir, int start, int count, int br_id, struct IrSelect* out) {
    let bf = (int)ir.inst_c[br_id];
    if (!ir_blk_only_pred(ir, start, count, br_id, bf)) { return false; }
    out.f_start = out.t_end;
    out.f_end = ir_blk_end(ir, start, count, out.f_start, bf);
    if (out.f_end >= start + count) { return false; }
    out.join_blk = (int)ir.inst_blk[out.f_end];
    out.t_store = ir_select_arm_store(ir, out.t_start, out.t_end, out.join_blk);
    out.f_store = ir_select_arm_store(ir, out.f_start, out.f_end, out.join_blk);
    if (out.t_store < 0 || out.f_store < 0) { return false; }
    out.local = (int)ir.inst_a[out.t_store];
    if ((int)ir.inst_a[out.f_store] != out.local || ty_is_float((int)ir.ast.local_type[out.local])) { return false; }
    out.t_val = (int)ir.inst_b[out.t_store];
    out.f_val = (int)ir.inst_b[out.f_store];
    out.end_id = out.f_end;
    out.kind = 2;
    return true;
}

bool ir_match_select(struct Ir* ir, int start, int count, int cmp_id, struct IrSelect* out) {
    out.kind = 0;
    let br_id = cmp_id + 1;
    let blk = (int)ir.inst_blk[cmp_id];
    if (br_id + 1 >= start + count || (int)ir.inst_op[cmp_id] != IR_CMP) { return false; }
    if ((int)ir.inst_op[br_id] != IR_BR || (int)ir.inst_a[br_id] != cmp_id || (int)ir.inst_blk[br_id] != blk) { return false; }
    let bt = (int)ir.inst_b[br_id];
    let bf = (int)ir.inst_c[br_id];
    out.t_start = br_id + 1;
    if (bt == blk || (int)ir.inst_blk[out.t_start] != bt || !ir_blk_only_pred(ir, start, count, br_id, bt)) { return false; }
    out.t_end = ir_blk_end(ir, start, count, out.t_start, bt);
    if (out.t_end >= start + count || (int)ir.inst_blk[out.t_end] != bf) { return false; }
    out.t_store = ir_select_arm_store(ir, out.t_start, out.t_end, bf);
    if (out.t_store < 0) { return ir_select_match_else(ir, start, count, br_id, out); }
    out.local = (int)ir.inst_a[out.t_store];
    out.t_val = (int)ir.inst_b[out.t_store];
    if (!ir_select_is_const_step(ir, out.t_val, out.local)) { return false; }
    out.f_start = -1;
    out.f_end = -1;
    out.f_store = -1;
    out.f_val = -1;
    out.join_blk = bf;
    out.end_id = out.t_end;
    out.kind = 1;
    return true;
}
