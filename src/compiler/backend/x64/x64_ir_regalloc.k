void x64_init_ir(struct X64* x, struct Arena* arena, struct Ir* ir, struct Tokens* tokens, struct Out* err, int target) {
    x64_init(x, arena, ir.ast, tokens, ir.files, err, target);
    x.ir = ir;
}

int x_ir_callee_reg(int slot) {
    if (slot == 0) { return 3; }
    if (slot == 1) { return 12; }
    if (slot == 2) { return 13; }
    if (slot == 3) { return 14; }
    return 15;
}

int x_ir_fn_entry_rank(struct X64* x, int f) {
    let ast = x.ast;
    let ff = (int)ast.fn_file[f];
    let fs = (int)ast.fn_start[f];
    let fe = (int)ast.fn_end[f];
    if (span_is_text(x.files, ff, fs, fe, "main")) { return 2; }
    if (span_is_text(x.files, ff, fs, fe, "kmain")) { return 1; }
    return 0;
}

void x_ir_count_uses_one(struct X64* x, int start, int id) {
    let ir = x.ir;
    let op = (int)ir.inst_op[id];
    let ia = (int)ir.inst_a[id];
    let ib = (int)ir.inst_b[id];
    let w = (u64)x.blk_weight[(int)ir.inst_blk[id]];
    if (op == IR_COPY || op == IR_NEG || op == IR_NOT || op == IR_LNOT || op == IR_CAST || op == IR_LOAD_MEM || op == IR_LOAD_VOL || op == IR_RET || op == IR_BR || op == IR_CALL_IND) {
        if (ia >= start) { x.val_use[ia] = (u32)((int)x.val_use[ia] + 1); }
    }
    if (ir_op_is_bin(op) || op == IR_CMP || op == IR_STORE_MEM || op == IR_STORE_VOL) {
        if (ia >= start) { x.val_use[ia] = (u32)((int)x.val_use[ia] + 1); }
        if (ib >= start) { x.val_use[ib] = (u32)((int)x.val_use[ib] + 1); }
    }
    if (op == IR_STORE_LOCAL) {
        x.local_uses[ia] = x.local_uses[ia] + w;
        if (ib >= start) { x.val_use[ib] = (u32)((int)x.val_use[ib] + 1); }
    }
    if ((op == IR_ARG || op == IR_BLK_ARG) && ib >= start) {
        x.val_use[ib] = (u32)((int)x.val_use[ib] + 1);
    }
    if (op == IR_LOAD_LOCAL) { x.local_uses[ia] = x.local_uses[ia] + w; }
    if (op == IR_ADDR_LOCAL) { x.local_addr[ia] = (u8)1; }
    if (op == IR_CALL || op == IR_CALL_IND) {
        let regc = abi_reg_count(x.target);
        let on_st = 0;
        let argc = ib;
        if (op == IR_CALL && ia < 0) { argc = 0; }
        if (argc > regc) { on_st = argc - regc; }
        let ob = align_up(abi_shadow(x.target) + on_st * 8, 16);
        if (ob > x.cur_out_bytes) { x.cur_out_bytes = ob; }
    }
}

void x_ir_reset_vals(struct X64* x, int start, int count) {
    let j = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (j >= count) { return; }
        x.val_use[start + j] = (u32)0;
        x.val_skip[start + j] = (u8)0;
        x.val_slot[start + j] = (u32)0;
        x.val_reg[start + j] = (u8)0;
        j += 1;
    }
    fail_steps("x64 ir reset vals", limit_ir_insts());
}

void x_ir_reset_fn(struct X64* x, int lstart, int nloc, int start, int count) {
    let i = 0;
    let steps = 0;
    while (steps < limit_locals()) {
        steps += 1;
        if (i >= nloc) {
            x_ir_reset_vals(x, start, count);
            return;
        }
        x.local_reg[lstart + i] = (u8)0;
        x.local_slot[lstart + i] = (u64)0;
        x.local_addr[lstart + i] = (u8)0;
        x.local_uses[lstart + i] = (u64)0;
        i += 1;
    }
    fail_steps("x64 ir reset locs", limit_locals());
}

int x_ir_pick_best_local(struct X64* x, int lstart, int nloc) {
    let best = -1;
    let best_u = 1;
    let i = 0;
    let steps = 0;
    while (steps < limit_locals()) {
        steps += 1;
        if (i >= nloc) { return best; }
        let lid = lstart + i;
        let ok = (int)x.local_reg[lid] == 0 && (int)x.local_addr[lid] == 0;
        if (ok && ast_type_size(x.ast, (int)x.ast.local_type[lid]) <= 8) {
            let u = (int)x.local_uses[lid];
            if (u > best_u) { best_u = u; best = lid; }
        }
        i += 1;
    }
    fail_steps("x64 ir pick local", limit_locals());
    return -1;
}

void x_ir_assign_regs(struct X64* x, int fid, int lstart, int nloc) {
    x.used_callee_mask = 0;
    if ((int)x.ast.fn_is_interrupt[fid] != 0) { return; }
    let slot = 0;
    let steps = 0;
    while (steps < limit_ptr_depth()) {
        steps += 1;
        if (slot >= 5) { return; }
        let best = x_ir_pick_best_local(x, lstart, nloc);
        if (best < 0) { return; }
        x.local_reg[best] = (u8)x_ir_callee_reg(slot);
        x.used_callee_mask = x.used_callee_mask | (1 << slot);
        slot += 1;
    }
    fail_steps("x64 ir assign regs", limit_ptr_depth());
}

bool x_ir_inst_uses_val(struct Ir* ir, int id, int target) {
    let op = (int)ir.inst_op[id];
    let ia = (int)ir.inst_a[id];
    let ib = (int)ir.inst_b[id];
    if (op == IR_COPY || op == IR_NEG || op == IR_NOT || op == IR_LNOT || op == IR_CAST || op == IR_LOAD_MEM || op == IR_LOAD_VOL || op == IR_RET || op == IR_BR || op == IR_CALL_IND) {
        return ia == target;
    }
    if (ir_op_is_bin(op) || op == IR_CMP || op == IR_STORE_MEM || op == IR_STORE_VOL) {
        return ia == target || ib == target;
    }
    if (op == IR_STORE_LOCAL || op == IR_ARG || op == IR_BLK_ARG) { return ib == target; }
    return false;
}

bool x_ir_can_skip_load(struct X64* x, int start, int count, int id) {
    let ir = x.ir;
    let lid = (int)ir.inst_a[id];
    if ((int)x.local_reg[lid] == 0) { return false; }
    let need = (int)x.val_use[id];
    if (need == 0) { return true; }
    let blk = (int)ir.inst_blk[id];
    let seen = 0;
    let j = id + 1;
    let end = start + count;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (j >= end || (int)ir.inst_blk[j] != blk) { return seen == need; }
        if (x_ir_inst_uses_val(ir, j, id)) { seen += 1; }
        if (seen == need) { return true; }
        if ((int)ir.inst_op[j] == IR_STORE_LOCAL && (int)ir.inst_a[j] == lid) { return false; }
        j += 1;
    }
    fail_steps("x64 ir skip load", limit_ir_insts());
    return false;
}

bool x_ir_const_user_ok(struct X64* x, int j, int id) {
    let ir = x.ir;
    let op = (int)ir.inst_op[j];
    let ia = (int)ir.inst_a[j];
    let ib = (int)ir.inst_b[j];
    let val = (int)ir.inst_a[id];
    if (op == IR_ADD || op == IR_SUB || op == IR_AND || op == IR_OR || op == IR_XOR || op == IR_MUL) {
        return !ty_is_float((int)ir.inst_ty[j]) && ib == id && ia != id;
    }
    if (op == IR_SHL || op == IR_SHR) {
        return !ty_is_float((int)ir.inst_ty[j]) && ib == id && ia != id && val >= 0 && val <= 63;
    }
    if (op == IR_CMP) {
        return ((int)ir.inst_c[j] & 512) == 0 && ib == id && ia != id;
    }
    if (op == IR_STORE_LOCAL) { return ib == id && (int)x.local_reg[ia] != 0; }
    if (op == IR_ARG || op == IR_RET) { return (op == IR_ARG && ib == id) || (op == IR_RET && ia == id); }
    return false;
}

bool x_ir_can_inline_const(struct X64* x, int start, int count, int id) {
    let ir = x.ir;
    if (x_fits_i32((int)ir.inst_a[id]) == false) { return false; }
    let need = (int)x.val_use[id];
    if (need == 0) { return true; }
    let blk = (int)ir.inst_blk[id];
    let seen = 0;
    let j = id + 1;
    let end = start + count;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (j >= end || (int)ir.inst_blk[j] != blk) { return seen == need; }
        if (x_ir_inst_uses_val(ir, j, id)) {
            if (x_ir_const_user_ok(x, j, id) == false) { return false; }
            seen += 1;
            if (seen == need) { return true; }
        }
        j += 1;
    }
    fail_steps("x64 ir inline const", limit_ir_insts());
    return false;
}

bool x_ir_op_produces_rax(int op) {
    if (ir_op_is_bin(op) || op == IR_CMP || op == IR_NEG || op == IR_NOT || op == IR_LNOT || op == IR_CAST) { return true; }
    return op == IR_LOAD_MEM || op == IR_LOAD_VOL || op == IR_CALL || op == IR_CALL_IND;
}

void x_ir_mark_fuse_one(struct X64* x, int id) {
    let ir = x.ir;
    let op = (int)ir.inst_op[id];
    if (x_ir_op_produces_rax(op) == false || (int)x.val_use[id] != 1) { return; }
    if ((int)ir.inst_blk[id + 1] != (int)ir.inst_blk[id] || (int)ir.inst_op[id + 1] != IR_STORE_LOCAL) { return; }
    if ((int)ir.inst_b[id + 1] != id) { return; }
    let lreg = (int)x.local_reg[(int)ir.inst_a[id + 1]];
    if (lreg != 0) { x.val_reg[id] = (u8)lreg; }
}

void x_ir_mark_skips(struct X64* x, int start, int count) {
    let ir = x.ir;
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) { return; }
        let id = start + i;
        let op = (int)ir.inst_op[id];
        if (op == IR_LOAD_LOCAL && x_ir_can_skip_load(x, start, count, id)) { x.val_skip[id] = (u8)1; }
        if (op == IR_CONST && x_ir_can_inline_const(x, start, count, id)) { x.val_skip[id] = (u8)2; }
        if (i + 1 < count) { x_ir_mark_fuse_one(x, id); }
        i += 1;
    }
    fail_steps("x64 ir skips", limit_ir_insts());
}

void x_ir_layout_val_slots(struct X64* x, int start, int count, int cur_init) {
    let cur = cur_init;
    let j = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (j >= count) {
            x.cur_frame = align_up(cur, 16);
            return;
        }
        let id = start + j;
        if ((int)x.val_skip[id] == 0 && (int)x.val_reg[id] == 0 && (int)x.val_use[id] > 0) {
            cur += 8;
            x.val_slot[id] = (u32)cur;
        }
        j += 1;
    }
    fail_steps("x64 ir val slots", limit_ir_insts());
}

void x_ir_layout_blk_slots(struct X64* x, int start, int count, int cur_init) {
    let ir = x.ir;
    let cur = cur_init;
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) {
            x_ir_layout_val_slots(x, start, count, cur);
            return;
        }
        let id = start + i;
        if ((int)ir.inst_op[id] == IR_BLK_PARAM) {
            cur += 8;
            x.blk_slot[(int)ir.inst_a[id]] = (u64)cur;
        }
        i += 1;
    }
    fail_steps("x64 ir blk slots", limit_ir_insts());
}

void x_ir_layout_slots(struct X64* x, int lstart, int nloc, int start, int count) {
    let cur = 0;
    let i = 0;
    let steps = 0;
    while (steps < limit_locals()) {
        steps += 1;
        if (i >= nloc) {
            x_ir_layout_blk_slots(x, start, count, cur);
            return;
        }
        let lid = lstart + i;
        if ((int)x.local_reg[lid] == 0) {
            let sz = align_up(ast_type_size(x.ast, (int)x.ast.local_type[lid]), 8);
            if (sz < 8) { sz = 8; }
            cur += sz;
            x.local_slot[lid] = (u64)cur;
        }
        i += 1;
    }
    fail_steps("x64 ir loc slots", limit_locals());
}

void x_ir_compute_blk_next(struct X64* x, int start, int count) {
    let ir = x.ir;
    let none = (u64)0 - (u64)1;
    let cur_b = -1;
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) {
            if (cur_b >= 0) { x.blk_next[cur_b] = none; }
            return;
        }
        let b = (int)ir.inst_blk[start + i];
        if (b != cur_b) {
            if (cur_b >= 0) { x.blk_next[cur_b] = (u64)b; }
            cur_b = b;
        }
        i += 1;
    }
    fail_steps("x64 ir blk next", limit_ir_insts());
}

void x_ir_init_blk_weights(struct X64* x, int b0, int bn) {
    let k = 0;
    let steps = 0;
    while (steps < limit_ir_blocks()) {
        steps += 1;
        if (k >= bn) { return; }
        x.blk_weight[b0 + k] = (u32)1;
        k += 1;
    }
    fail_steps("x64 ir init blk w", limit_ir_blocks());
}

void x_ir_set_loop_weight(struct X64* x, int t, int b) {
    for (w in 0..512) {
        if (t + w > b) { return; }
        x.blk_weight[t + w] = (u32)10;
    }
}

void x_ir_mark_loop_weights(struct X64* x, int fid, int start, int count) {
    let ir = x.ir;
    x_ir_init_blk_weights(x, (int)ir.fn_blk_start[fid], (int)ir.fn_blk_len[fid]);
    let i = 0;
    let s1 = 0;
    while (s1 < limit_ir_insts()) {
        s1 += 1;
        if (i >= count) { return; }
        let id = start + i;
        let op = (int)ir.inst_op[id];
        let b = (int)ir.inst_blk[id];
        if (op == IR_JMP && (int)ir.inst_a[id] <= b) { x_ir_set_loop_weight(x, (int)ir.inst_a[id], b); }
        if (op == IR_BR && ((int)ir.inst_b[id] <= b || (int)ir.inst_c[id] <= b)) {
            let t = (int)ir.inst_b[id];
            if ((int)ir.inst_c[id] <= b && ((int)ir.inst_b[id] > b || (int)ir.inst_c[id] < t)) { t = (int)ir.inst_c[id]; }
            x_ir_set_loop_weight(x, t, b);
        }
        i += 1;
    }
    fail_steps("x64 ir loop w", limit_ir_insts());
}

void x_ir_analyze_fn(struct X64* x, int fid) {
    let ir = x.ir;
    let start = (int)ir.fn_inst_start[fid];
    let count = (int)ir.fn_inst_len[fid];
    let lstart = (int)x.ast.fn_local_start[fid];
    let nloc = (int)x.ast.fn_local_len[fid];
    x.cur_frame = 0;
    x.cur_out_bytes = 0;
    x_ir_reset_fn(x, lstart, nloc, start, count);
    x_ir_mark_loop_weights(x, fid, start, count);
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) {
            x_ir_assign_regs(x, fid, lstart, nloc);
            x_ir_mark_skips(x, start, count);
            if (x.trace_enabled != 0 && abi_shadow(x.target) > x.cur_out_bytes) { x.cur_out_bytes = abi_shadow(x.target); }
            x_ir_layout_slots(x, lstart, nloc, start, count);
            x_ir_compute_blk_next(x, start, count);
            return;
        }
        if ((int)ir.inst_op[start + i] != IR_NOP) {
            x_ir_count_uses_one(x, start, start + i);
        }
        i += 1;
    }
    fail_steps("x64 ir analyze fn", limit_ir_insts());
}

int x_ir_relax_calls(struct X64* x, int fid, int qt_init) {
    let qt = qt_init;
    let ir = x.ir;
    let start = (int)ir.fn_inst_start[fid];
    let count = (int)ir.fn_inst_len[fid];
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) { return qt; }
        let id = start + i;
        let op = (int)ir.inst_op[id];
        if (op == IR_CALL || op == IR_ADDR_FN) {
            let c = (int)ir.inst_a[id];
            if (c >= 0 && (int)x.ast.fn_is_extern[c] == 0 && (int)x.fn_reach[c] == 0) {
                x.fn_reach[c] = (u8)1;
                x.opt_work[qt] = (u64)c;
                qt += 1;
            }
        }
        i += 1;
    }
    fail_steps("x64 ir relax calls", limit_ir_insts());
    return qt;
}

int x_ir_seed_reach(struct X64* x) {
    let ast = x.ast;
    let qt = 0;
    let i = 0;
    let s1 = 0;
    while (s1 < limit_functions()) {
        s1 += 1;
        if (i >= ast.fn_len) { return qt; }
        x.fn_reach[i] = (u8)0;
        x.fn_emitted[i] = (u8)0;
        if ((int)ast.fn_is_extern[i] == 0 && ((int)ast.fn_is_interrupt[i] != 0 || x_ir_fn_entry_rank(x, i) > 0)) {
            x.fn_reach[i] = (u8)1;
            x.opt_work[qt] = (u64)i;
            qt += 1;
        }
        i += 1;
    }
    fail_steps("x64 ir seed reach", limit_functions());
    return qt;
}

void x_ir_mark_reachable(struct X64* x) {
    let qt = x_ir_seed_reach(x);
    let qh = 0;
    let s2 = 0;
    while (s2 < limit_functions()) {
        s2 += 1;
        if (qh >= qt) { return; }
        let fid = (int)x.opt_work[qh];
        qh += 1;
        qt = x_ir_relax_calls(x, fid, qt);
    }
    fail_steps("x64 ir reach", limit_functions());
}