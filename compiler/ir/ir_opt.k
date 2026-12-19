int ir_chase_copy(struct Ir* ir, int v) {
    let cur = v;
    let steps = 0;
    while (steps < limit_ptr_depth()) {
        steps += 1;
        if (cur < 0 || cur >= ir.inst_len) { return cur; }
        if ((int)ir.inst_op[cur] != IR_COPY) { return cur; }
        cur = (int)ir.inst_a[cur];
    }
    fail_steps("ir chase copy", limit_ptr_depth());
    return cur;
}

void ir_opt_fold_const(struct Ir* ir, int id, int op, int lv, int rv) {
    if (op == IR_ADD) { ir.inst_op[id] = (u64)IR_CONST; ir.inst_a[id] = (u64)(lv + rv); return; }
    if (op == IR_SUB) { ir.inst_op[id] = (u64)IR_CONST; ir.inst_a[id] = (u64)(lv - rv); return; }
    if (op == IR_MUL) { ir.inst_op[id] = (u64)IR_CONST; ir.inst_a[id] = (u64)(lv * rv); return; }
    if (op == IR_AND) { ir.inst_op[id] = (u64)IR_CONST; ir.inst_a[id] = (u64)(lv & rv); return; }
    if (op == IR_OR) { ir.inst_op[id] = (u64)IR_CONST; ir.inst_a[id] = (u64)(lv | rv); return; }
    if (op == IR_XOR) { ir.inst_op[id] = (u64)IR_CONST; ir.inst_a[id] = (u64)(lv ^ rv); return; }
    if (op == IR_SHL && rv >= 0 && rv <= 63) { ir.inst_op[id] = (u64)IR_CONST; ir.inst_a[id] = (u64)(lv << rv); return; }
    if (op == IR_SHR && rv >= 0 && rv <= 63) { ir.inst_op[id] = (u64)IR_CONST; ir.inst_a[id] = (u64)(lv >> rv); }
}

void ir_opt_alg_one(struct Ir* ir, int id) {
    let op = (int)ir.inst_op[id];
    if (ir_op_is_bin(op) == false) { return; }
    let a = ir_chase_copy(ir, (int)ir.inst_a[id]);
    let b = ir_chase_copy(ir, (int)ir.inst_b[id]);
    ir.inst_a[id] = (u64)a;
    ir.inst_b[id] = (u64)b;
    if (a == b && (op == IR_SUB || op == IR_XOR)) {
        ir.inst_op[id] = (u64)IR_CONST;
        ir.inst_a[id] = (u64)0;
        return;
    }
    let a_const = a >= 0 && (int)ir.inst_op[a] == IR_CONST;
    let b_const = b >= 0 && (int)ir.inst_op[b] == IR_CONST;
    if (a_const && b_const) {
        ir_opt_fold_const(ir, id, op, (int)ir.inst_a[a], (int)ir.inst_a[b]);
        return;
    }
    if (b_const) {
        let rv = (int)ir.inst_a[b];
        if (rv == 0 && (op == IR_ADD || op == IR_SUB || op == IR_OR || op == IR_XOR || op == IR_SHL || op == IR_SHR)) {
            ir.inst_op[id] = (u64)IR_COPY;
            ir.inst_a[id] = (u64)a;
            return;
        }
        if (rv == 0 && (op == IR_MUL || op == IR_AND)) {
            ir.inst_op[id] = (u64)IR_CONST;
            ir.inst_a[id] = (u64)0;
            return;
        }
        if (rv == 1 && (op == IR_MUL || op == IR_DIV)) {
            ir.inst_op[id] = (u64)IR_COPY;
            ir.inst_a[id] = (u64)a;
        }
    }
}

void ir_opt_cse_blk(struct Ir* ir, int start, int count, int id) {
    let op = (int)ir.inst_op[id];
    if (ir_op_is_pure(op) == false || op == IR_COPY) { return; }
    let blk = (int)ir.inst_blk[id];
    let a = (int)ir.inst_a[id];
    let b = (int)ir.inst_b[id];
    let c = (int)ir.inst_c[id];
    let j = id - 1;
    let steps = 0;
    while (steps < limit_parse_stack()) {
        steps += 1;
        if (j < start) { return; }
        if ((int)ir.inst_blk[j] != blk) { return; }
        if ((int)ir.inst_op[j] == op && (int)ir.inst_a[j] == a && (int)ir.inst_b[j] == b && (int)ir.inst_c[j] == c) {
            ir.inst_op[id] = (u64)IR_COPY;
            ir.inst_a[id] = (u64)j;
            return;
        }
        j -= 1;
    }
    fail_steps("ir cse", limit_parse_stack());
}

void ir_mark_used(struct Ir* ir, int v) {
    if (v >= 0 && v < ir.inst_len) {
        ir.inst_live[v] = (u64)1;
    }
}

void ir_dce_seed(struct Ir* ir, int start, int count) {
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) { return; }
        let id = start + i;
        let op = (int)ir.inst_op[id];
        if (ir_op_is_pure(op) || op == IR_LOAD_LOCAL || op == IR_NOP) {
            ir.inst_live[id] = (u64)0;
        } else {
            ir.inst_live[id] = (u64)1;
        }
        i += 1;
    }
    fail_steps("ir dce seed", limit_ir_insts());
}

void ir_opt_dce_fn(struct Ir* ir, int start, int count) {
    ir_dce_seed(ir, start, count);
    let j = count - 1;
    let bsteps = 0;
    while (bsteps < limit_ir_insts()) {
        bsteps += 1;
        if (j < 0) { return; }
        let id = start + j;
        if ((int)ir.inst_live[id] != 0) {
            let op = (int)ir.inst_op[id];
            if (op == IR_COPY || op == IR_NEG || op == IR_NOT || op == IR_LOAD_MEM || op == IR_RET || op == IR_BR) {
                ir_mark_used(ir, (int)ir.inst_a[id]);
            }
            if (ir_op_is_bin(op) || op == IR_CMP || op == IR_STORE_MEM) {
                ir_mark_used(ir, (int)ir.inst_a[id]);
                ir_mark_used(ir, (int)ir.inst_b[id]);
            }
            if (op == IR_STORE_LOCAL || op == IR_ARG) {
                ir_mark_used(ir, (int)ir.inst_b[id]);
            }
        } else {
            ir.inst_op[id] = (u64)IR_NOP;
        }
        j -= 1;
    }
    fail_steps("ir dce", limit_ir_insts());
}

void ir_opt_fwd_local(struct Ir* ir, int start, int id) {
    if ((int)ir.inst_op[id] != IR_LOAD_LOCAL) { return; }
    let lid = (int)ir.inst_a[id];
    let blk = (int)ir.inst_blk[id];
    let j = id - 1;
    let steps = 0;
    while (steps < limit_parse_stack()) {
        steps += 1;
        if (j < start) { return; }
        if ((int)ir.inst_blk[j] != blk) { return; }
        let op = (int)ir.inst_op[j];
        if (op == IR_STORE_LOCAL && (int)ir.inst_a[j] == lid) {
            let src = ir_chase_copy(ir, (int)ir.inst_b[j]);
            ir.inst_op[id] = (u64)IR_COPY;
            ir.inst_a[id] = (u64)src;
            return;
        }
        if (op == IR_CALL || op == IR_STORE_MEM) { return; }
        j -= 1;
    }
    fail_steps("ir fwd local", limit_parse_stack());
}

void ir_opt_fn(struct Ir* ir, int fid) {
    let start = (int)ir.fn_inst_start[fid];
    let count = (int)ir.fn_inst_len[fid];
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) {
            ir_opt_dce_fn(ir, start, count);
            return;
        }
        let id = start + i;
        ir_opt_fwd_local(ir, start, id);
        ir_opt_alg_one(ir, id);
        ir_opt_cse_blk(ir, start, count, id);
        i += 1;
    }
    fail_steps("ir opt fn", limit_ir_insts());
}

void ir_opt_all(struct Ir* ir) {
    let i = 0;
    let steps = 0;
    while (steps < limit_functions()) {
        steps += 1;
        if (i >= ir.ast.fn_len) { return; }
        if ((int)ir.ast.fn_is_extern[i] == 0) {
            ir_opt_fn(ir, i);
        }
        i += 1;
    }
    fail_steps("ir opt all", limit_functions());
}
