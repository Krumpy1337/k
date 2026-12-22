struct A64Loop {
    int head_blk;
    int last_blk;
    int body_id;
    int end_id;
    int idx_local;
    int lim_val;
    int mem_id;
    int st1;
    int st2;
}

bool a64_loop_match_header(struct Arm64* a, int start, int count, int id, struct A64Loop* lp) {
    let ir = a.ir;
    let bh = (int)ir.inst_blk[id];
    let h_end = ir_blk_end(ir, start, count, id, bh);
    if (h_end - id < 2 || h_end - id > 8 || h_end >= start + count) { return false; }
    let cmp_id = h_end - 2;
    let br_id = h_end - 1;
    if ((int)ir.inst_op[cmp_id] != IR_CMP || (int)ir.inst_c[cmp_id] != 285) { return false; }
    if ((int)ir.inst_op[br_id] != IR_BR || (int)ir.inst_a[br_id] != cmp_id) { return false; }
    for (k in 0..8) {
        if (id + k >= cmp_id) { break; }
        let op = (int)ir.inst_op[id + k];
        if (op != IR_NOP && op != IR_LOAD_LOCAL && op != IR_CONST) { return false; }
    }
    let ia = (int)ir.inst_a[cmp_id];
    let ib = (int)ir.inst_b[cmp_id];
    if ((int)ir.inst_op[ia] != IR_LOAD_LOCAL || (int)ir.inst_blk[h_end] != (int)ir.inst_b[br_id]) { return false; }
    lp.idx_local = (int)ir.inst_a[ia];
    lp.lim_val = ib;
    if ((int)ir.inst_op[ib] == IR_LOAD_LOCAL) {
        if ((int)ir.inst_a[ib] == lp.idx_local || !a64_local_in_x(a, (int)ir.inst_a[ib])) { return false; }
    } else if ((int)ir.inst_op[ib] != IR_CONST) { return false; }
    let end_id = start + (int)a.blk_start[(int)ir.inst_c[br_id]];
    if (end_id <= h_end + 2 || end_id - id > 48) { return false; }
    if ((int)ir.inst_op[end_id - 1] != IR_JMP || (int)ir.inst_a[end_id - 1] != bh) { return false; }
    lp.head_blk = bh;
    lp.last_blk = (int)ir.inst_blk[end_id - 1];
    lp.body_id = h_end;
    lp.end_id = end_id;
    return a64_local_in_x(a, lp.idx_local);
}

bool a64_local_in_x(struct Arm64* a, int lid) {
    let loc = (int)a.local_reg[lid];
    return loc >= 19 && !a64_loc_is_d(loc);
}

bool a64_loop_targets(struct A64Loop* lp, int blk) {
    return blk >= lp.head_blk && blk <= lp.last_blk;
}

bool a64_loop_inst_isolated(struct Arm64* a, struct A64Loop* lp, int id, int p) {
    let ir = a.ir;
    let op = (int)ir.inst_op[p];
    let t0 = -1;
    let t1 = -1;
    if (op == IR_JMP) { t0 = (int)ir.inst_a[p]; }
    if (op == IR_BR) { t0 = (int)ir.inst_b[p]; t1 = (int)ir.inst_c[p]; }
    if (p < id) {
        if (t0 != lp.head_blk && a64_loop_targets(lp, t0)) { return false; }
        return t1 == lp.head_blk || !a64_loop_targets(lp, t1);
    }
    if (a64_loop_targets(lp, t0) || a64_loop_targets(lp, t1)) { return false; }
    for (k in 0..48) {
        if (id + k >= lp.end_id) { return true; }
        if (a64_inst_uses_val(ir, p, id + k)) { return false; }
    }
    return true;
}

bool a64_loop_isolated(struct Arm64* a, int start, int count, int id, struct A64Loop* lp) {
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) { return true; }
        let p = start + i;
        if ((p < id || p >= lp.end_id) && !a64_loop_inst_isolated(a, lp, id, p)) { return false; }
        i += 1;
    }
    fail_steps("a64 loop isolated", limit_ir_insts());
    return false;
}

int a64_loop_base(struct Arm64* a, struct A64Loop* lp, int addr) {
    let ir = a.ir;
    if ((int)ir.inst_op[addr] != IR_ADD) { return -1; }
    let l = (int)ir.inst_a[addr];
    let r = (int)ir.inst_b[addr];
    if ((int)ir.inst_op[l] != IR_LOAD_LOCAL || (int)ir.inst_op[r] != IR_LOAD_LOCAL) { return -1; }
    let base = (int)ir.inst_a[l];
    let idx = (int)ir.inst_a[r];
    if (base == lp.idx_local) { base = idx; idx = lp.idx_local; }
    if (idx != lp.idx_local || base == idx || !a64_local_in_x(a, base)) { return -1; }
    return base;
}

bool a64_loop_is_step(struct Ir* ir, struct A64Loop* lp, int st_id) {
    if ((int)ir.inst_a[st_id] != lp.idx_local) { return false; }
    let add_id = (int)ir.inst_b[st_id];
    if (!ir_select_is_const_step(ir, add_id, lp.idx_local)) { return false; }
    return (int)ir.inst_op[add_id] == IR_ADD && (int)ir.inst_a[(int)ir.inst_b[add_id]] == 1;
}

bool a64_loop_filler_ok(struct Ir* ir, struct A64Loop* lp, int p) {
    let op = (int)ir.inst_op[p];
    if (op == IR_JMP) { return p == lp.end_id - 1 || (int)ir.inst_a[p] == (int)ir.inst_blk[p + 1]; }
    return op == IR_NOP || op == IR_CONST || op == IR_LOAD_LOCAL || op == IR_ADD || op == IR_CAST || op == IR_COPY;
}

int a64_loop_widened_byte(struct Ir* ir, int val) {
    let v = val;
    for (_ in 0..4) {
        let op = (int)ir.inst_op[v];
        if (op == IR_LOAD_MEM) { return v; }
        let ty = (int)ir.inst_ty[v];
        if (op != IR_CAST && op != IR_COPY) { return -1; }
        if (ty_is_float(ty) || (ty_base(ty) == ty_bool() && !ty_is_ptr(ty))) { return -1; }
        v = (int)ir.inst_a[v];
    }
    return -1;
}

void a64_patch_cond(struct Arm64* a, int pos, int cond) {
    let rel = (a.code_len - pos) / 4;
    a64_patch_u32(a, pos, (u32)0x54000000 | ((u32)(rel & 524287) << (u32)5) | (u32)cond);
}

void a64_b_cond_back(struct Arm64* a, int dst, int cond) {
    let rel = (dst - a.code_len) / 4;
    a64_u32(a, (u32)0x54000000 | ((u32)(rel & 524287) << (u32)5) | (u32)cond);
}

int a64_emit_loop_entry(struct Arm64* a, struct A64Loop* lp, int base) {
    let i_reg = (int)a.local_reg[lp.idx_local];
    a64_mov_rr(a, 0, a64_loop_limit(a, lp));
    a64_cmp_rr(a, i_reg, 0);
    let b_done = a.code_len;
    a64_u32(a, (u32)0x54000000);
    a64_alu_rr(a, (u32)0x8B000000, 2, (int)a.local_reg[base], i_reg);
    a64_alu_rr(a, (u32)0xCB000000, 1, 0, i_reg);
    return b_done;
}

int a64_loop_limit(struct Arm64* a, struct A64Loop* lp) {
    if ((int)a.ir.inst_op[lp.lim_val] == IR_CONST) {
        a64_mov_imm(a, 0, (int)a.ir.inst_a[lp.lim_val]);
        return 0;
    }
    return (int)a.local_reg[(int)a.ir.inst_a[lp.lim_val]];
}

void a64_subs_imm(struct Arm64* a, int rd, int rn, int imm12) {
    a64_u32(a, (u32)0xF1000000 | ((u32)imm12 << (u32)10) | ((u32)rn << (u32)5) | (u32)rd);
}

void a64_adds_imm(struct Arm64* a, int rd, int rn, int imm12) {
    a64_u32(a, (u32)0xB1000000 | ((u32)imm12 << (u32)10) | ((u32)rn << (u32)5) | (u32)rd);
}

void a64_emit_byte_fill(struct Arm64* a, struct A64Loop* lp, int base, int fill) {
    let b_done = a64_emit_loop_entry(a, lp, base);
    a64_u32(a, (u32)0x4F00E400 | ((u32)(fill >> 5) << (u32)16) | ((u32)(fill & 31) << (u32)5));
    a64_subs_imm(a, 1, 1, 32);
    let b_rest = a.code_len;
    a64_u32(a, (u32)0x54000000);
    let l_vec = a.code_len;
    a64_u32(a, (u32)0xAC810040);
    a64_subs_imm(a, 1, 1, 32);
    a64_b_cond_back(a, l_vec, 2);
    a64_patch_cond(a, b_rest, 3);
    a64_adds_imm(a, 1, 1, 32);
    let b_end = a.code_len;
    a64_u32(a, (u32)0x54000000);
    a64_u32(a, (u32)0x36200000 | (u32)((2 << 5) | 1));
    a64_u32(a, (u32)0x3C810440);
    let ok = a64_and_mask_imm(a, (u32)0xF2400000, 1, 1, 15);
    assert(ok);
    let b_end2 = a.code_len;
    a64_u32(a, (u32)0x54000000);
    let l_tail = a.code_len;
    a64_u32(a, (u32)0x3C001440);
    a64_subs_imm(a, 1, 1, 1);
    a64_b_cond_back(a, l_tail, 1);
    a64_patch_cond(a, b_end, 0);
    a64_patch_cond(a, b_end2, 0);
    a64_mov_rr(a, (int)a.local_reg[lp.idx_local], 0);
    a64_patch_cond(a, b_done, 10);
}

void a64_emit_byte_sum(struct Arm64* a, struct A64Loop* lp, int base, int acc_reg) {
    let b_done = a64_emit_loop_entry(a, lp, base);
    a64_subs_imm(a, 1, 1, 16);
    let b_rest = a.code_len;
    a64_u32(a, (u32)0x54000000);
    a64_u32(a, (u32)0x6F00E401);
    let l_vec = a.code_len;
    a64_u32(a, (u32)0x3CC10440);
    a64_u32(a, (u32)0x6E202800);
    a64_u32(a, (u32)0x6E602800);
    a64_u32(a, (u32)0x6EA06801);
    a64_subs_imm(a, 1, 1, 16);
    a64_b_cond_back(a, l_vec, 2);
    a64_u32(a, (u32)0x5EF1B821);
    a64_fmov_xd(a, 3, 1);
    a64_alu_rr(a, (u32)0x8B000000, acc_reg, acc_reg, 3);
    a64_patch_cond(a, b_rest, 3);
    a64_adds_imm(a, 1, 1, 16);
    let b_end = a.code_len;
    a64_u32(a, (u32)0x54000000);
    let l_tail = a.code_len;
    a64_u32(a, (u32)0x38401443);
    a64_alu_rr(a, (u32)0x8B000000, acc_reg, acc_reg, 3);
    a64_subs_imm(a, 1, 1, 1);
    a64_b_cond_back(a, l_tail, 1);
    a64_patch_cond(a, b_end, 0);
    a64_mov_rr(a, (int)a.local_reg[lp.idx_local], 0);
    a64_patch_cond(a, b_done, 10);
}

bool a64_loop_try_fill(struct Arm64* a, struct A64Loop* lp, int st_mem, int st_idx) {
    let ir = a.ir;
    if (st_idx < st_mem || ast_type_size(a.ast, (int)ir.inst_ty[st_mem]) != 1) { return false; }
    let val = (int)ir.inst_b[st_mem];
    let base = a64_loop_base(a, lp, (int)ir.inst_a[st_mem]);
    if (base < 0 || (int)ir.inst_op[val] != IR_CONST || !a64_loop_is_step(ir, lp, st_idx)) { return false; }
    a64_emit_byte_fill(a, lp, base, (int)ir.inst_a[val] & 255);
    return true;
}

bool a64_loop_try_sum(struct Arm64* a, struct A64Loop* lp, int ld, int st_acc, int st_idx) {
    let ir = a.ir;
    let acc = (int)ir.inst_a[st_acc];
    let add_id = (int)ir.inst_b[st_acc];
    let ld_ty = (int)ir.inst_ty[ld];
    if (st_acc < ld || ty_is_ptr(ld_ty) || ast_type_size(a.ast, ld_ty) != 1 || !a64_loop_is_step(ir, lp, st_idx)) { return false; }
    let base = a64_loop_base(a, lp, (int)ir.inst_a[ld]);
    if (base < 0 || acc == base || acc == lp.idx_local || !a64_local_in_x(a, acc)) { return false; }
    if ((int)ir.inst_op[lp.lim_val] == IR_LOAD_LOCAL && (int)ir.inst_a[lp.lim_val] == acc) { return false; }
    if ((int)ir.inst_op[add_id] != IR_ADD || ty_is_float((int)ir.inst_ty[add_id])) { return false; }
    let prev = (int)ir.inst_a[add_id];
    let term = (int)ir.inst_b[add_id];
    if ((int)ir.inst_op[prev] != IR_LOAD_LOCAL) { prev = term; term = (int)ir.inst_a[add_id]; }
    if ((int)ir.inst_op[prev] != IR_LOAD_LOCAL || (int)ir.inst_a[prev] != acc) { return false; }
    if (a64_loop_widened_byte(ir, term) != ld) { return false; }
    a64_emit_byte_sum(a, lp, base, (int)a.local_reg[acc]);
    return true;
}

bool a64_loop_note_inst(struct Ir* ir, struct A64Loop* lp, int p) {
    let op = (int)ir.inst_op[p];
    if (op == IR_STORE_MEM || op == IR_LOAD_MEM) {
        if (lp.mem_id >= 0) { return false; }
        lp.mem_id = p;
        return true;
    }
    if (op == IR_STORE_LOCAL) {
        if (lp.st2 >= 0) { return false; }
        if (lp.st1 < 0) { lp.st1 = p; } else { lp.st2 = p; }
        return true;
    }
    return a64_loop_filler_ok(ir, lp, p);
}

int a64_try_emit_loop(struct Arm64* a, int start, int count, int id) {
    if (a.target == 6 || a.target == 7) { return 0; }
    
    struct A64Loop lp;
    if (!a64_loop_match_header(a, start, count, id, &lp)) { return 0; }
    lp.mem_id = -1;
    lp.st1 = -1;
    lp.st2 = -1;
    for (k in 0..48) {
        if (lp.body_id + k >= lp.end_id) { break; }
        if (!a64_loop_note_inst(a.ir, &lp, lp.body_id + k)) { return 0; }
    }
    if (lp.mem_id < 0 || lp.st1 < 0 || !a64_loop_isolated(a, start, count, id, &lp)) { return 0; }
    let done = false;
    if ((int)a.ir.inst_op[lp.mem_id] == IR_STORE_MEM) {
        done = lp.st2 < 0 && a64_loop_try_fill(a, &lp, lp.mem_id, lp.st1);
    } else if (lp.st2 >= 0) {
        done = a64_loop_try_sum(a, &lp, lp.mem_id, lp.st1, lp.st2);
    }
    if (done) { return lp.end_id - id; }
    return 0;
}
