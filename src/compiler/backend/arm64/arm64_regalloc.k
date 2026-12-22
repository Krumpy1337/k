int a64_extern_kind(struct Arm64* a, int callee) {
    if (callee < 0 || (int)a.ast.fn_is_extern[callee] == 0) { return -1; }
    let ff = (int)a.ast.fn_file[callee];
    let fs = (int)a.ast.fn_start[callee];
    let fe = (int)a.ast.fn_end[callee];
    if (span_is_text(a.files, ff, fs, fe, "k_rt_reserve")) { return 0; }
    if (span_is_text(a.files, ff, fs, fe, "k_rt_argc")) { return 1; }
    if (span_is_text(a.files, ff, fs, fe, "k_rt_argv")) { return 2; }
    if (span_is_text(a.files, ff, fs, fe, "k_rt_read_file")) { return 3; }
    if (span_is_text(a.files, ff, fs, fe, "k_rt_write_file")) { return 4; }
    if (span_is_text(a.files, ff, fs, fe, "k_rt_write")) { return 5; }
    if (span_is_text(a.files, ff, fs, fe, "k_rt_exit")) { return 6; }
    if (span_is_text(a.files, ff, fs, fe, "k_rt_panic")) { return 7; }
    if (span_is_text(a.files, ff, fs, fe, "k_rt_dlopen")) { return 8; }
    if (span_is_text(a.files, ff, fs, fe, "k_rt_dlsym")) { return 9; }
    if (span_is_text(a.files, ff, fs, fe, "k_rt_syscall")) { return 10; }
    return -1;
}

void a64_record_local_pos(struct Arm64* a, int lid, int rel) {
    if ((u32)rel < a.local_first[lid]) { a.local_first[lid] = (u32)rel; }
    if ((u32)rel > a.local_last[lid]) { a.local_last[lid] = (u32)rel; }
}

void a64_use_val(struct Arm64* a, int start, int rel, int v) {
    if (v >= start) {
        a.val_use[v] = (u32)((int)a.val_use[v] + 1);
        if ((int)a.ir.inst_op[v] == IR_LOAD_LOCAL) {
            a64_record_local_pos(a, (int)a.ir.inst_a[v], rel);
        }
    }
}

bool a64_store_clobbers_local(struct Arm64* a, int store_lid, int lid) {
    if (store_lid == lid) { return true; }
    let lr = (int)a.local_reg[lid];
    return lr >= 19 && (int)a.local_reg[store_lid] == lr;
}

void a64_count_uses_one(struct Arm64* a, int start, int id) {
    let ir = a.ir;
    let op = (int)ir.inst_op[id];
    let ia = (int)ir.inst_a[id];
    let ib = (int)ir.inst_b[id];
    let rel = id - start;
    let w = (u64)a.blk_weight[(int)ir.inst_blk[id]];
    if (op == IR_COPY || op == IR_NEG || op == IR_NOT || op == IR_LNOT || op == IR_CAST || op == IR_LOAD_MEM || op == IR_LOAD_VOL || op == IR_RET || op == IR_BR || op == IR_CALL_IND) {
        a64_use_val(a, start, rel, ia);
    }
    if (ir_op_is_bin(op) || op == IR_CMP || op == IR_STORE_MEM || op == IR_STORE_VOL) {
        a64_use_val(a, start, rel, ia);
        a64_use_val(a, start, rel, ib);
    }
    if (op == IR_STORE_LOCAL) {
        a.local_uses[ia] = a.local_uses[ia] + w;
        a64_record_local_pos(a, ia, rel);
        a64_use_val(a, start, rel, ib);
    }
    if (op == IR_ARG || op == IR_BLK_ARG) {
        a64_use_val(a, start, rel, ib);
    }
    if (op == IR_LOAD_LOCAL) { a.local_uses[ia] = a.local_uses[ia] + w; a64_record_local_pos(a, ia, rel); }
    if (op == IR_ADDR_LOCAL) { a.local_addr[ia] = (u8)1; }
    if (op == IR_CALL || op == IR_CALL_IND) {
        if (op == IR_CALL && ia == -10) { a.has_print = 1; }
        a.cur_is_leaf = 0;
        let argc = ib;
        if (op == IR_CALL && ia < 0) { argc = 0; }
        if (argc > 8) {
            let ob = align_up((argc - 8) * 8, 16);
            if (ob > a.cur_out_bytes) { a.cur_out_bytes = ob; }
        }
    }
}

void a64_reset_vals(struct Arm64* a, int start, int count) {
    let j = 0;
    let s2 = 0;
    while (s2 < limit_ir_insts()) {
        s2 += 1;
        if (j >= count) { return; }
        a.val_use[start + j] = (u32)0;
        a.val_skip[start + j] = (u8)0;
        a.val_slot[start + j] = (u32)0;
        a.val_reg[start + j] = (u8)0;
        j += 1;
    }
    fail_steps("a64 reset vals", limit_ir_insts());
}

void a64_reset_fn_analysis(struct Arm64* a, int lstart, int nloc, int start, int count) {
    let i = 0;
    let s1 = 0;
    while (s1 < limit_locals()) {
        s1 += 1;
        if (i >= nloc) {
            a64_reset_vals(a, start, count);
            return;
        }
        a.local_reg[lstart + i] = (u8)0;
        a.local_slot[lstart + i] = (u64)0;
        a.local_addr[lstart + i] = (u8)0;
        a.local_uses[lstart + i] = (u64)0;
        a.local_first[lstart + i] = (u32)count;
        a.local_last[lstart + i] = (u32)0;
        i += 1;
    }
    fail_steps("a64 reset locs", limit_locals());
}

void a64_expand_loop_span(struct Arm64* a, int lstart, int nloc, int lo, int hi) {
    let i = 0;
    let steps = 0;
    while (steps < limit_locals()) {
        steps += 1;
        if (i >= nloc) { return; }
        let lid = lstart + i;
        let f = (int)a.local_first[lid];
        let l = (int)a.local_last[lid];
        if (f <= l && l >= lo && f <= hi) {
            if (lo < f) { a.local_first[lid] = (u32)lo; }
            if (hi > l) { a.local_last[lid] = (u32)hi; }
        }
        i += 1;
    }
    fail_steps("a64 expand span", limit_locals());
}

void a64_expand_loops_pass(struct Arm64* a, int start, int count, int lstart, int nloc) {
    let ir = a.ir;
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) { return; }
        let id = start + i;
        let op = (int)ir.inst_op[id];
        if (op == IR_JMP) {
            let t0 = (int)a.blk_start[(int)ir.inst_a[id]];
            if (t0 <= i) { a64_expand_loop_span(a, lstart, nloc, t0, i); }
        }
        if (op == IR_BR) {
            let bt = (int)a.blk_start[(int)ir.inst_b[id]];
            let bf = (int)a.blk_start[(int)ir.inst_c[id]];
            if (bt <= i) { a64_expand_loop_span(a, lstart, nloc, bt, i); }
            if (bf <= i) { a64_expand_loop_span(a, lstart, nloc, bf, i); }
        }
        i += 1;
    }
    fail_steps("a64 expand loops", limit_ir_insts());
}

void a64_expand_loops(struct Arm64* a, int start, int count, int lstart, int nloc) {
    for (_ in 0..4) {
        a64_expand_loops_pass(a, start, count, lstart, nloc);
    }
}

bool a64_reg_free(struct Arm64* a, int lstart, int nloc, int reg, int first, int last) {
    let i = 0;
    let steps = 0;
    while (steps < limit_locals()) {
        steps += 1;
        if (i >= nloc) { return true; }
        let lid = lstart + i;
        if ((int)a.local_reg[lid] == reg) {
            if ((int)a.local_last[lid] >= first && (int)a.local_first[lid] <= last) { return false; }
        }
        i += 1;
    }
    fail_steps("a64 reg free", limit_locals());
    return false;
}

int a64_pick_best_local(struct Arm64* a, int lstart, int nloc) {
    let best = -1;
    let best_u = 0;
    let i = 0;
    let steps = 0;
    while (steps < limit_locals()) {
        steps += 1;
        if (i >= nloc) { return best; }
        let lid = lstart + i;
        let eligible = (int)a.local_reg[lid] == 0 && (int)a.local_addr[lid] == 0;
        if (eligible && ast_type_size(a.ast, (int)a.ast.local_type[lid]) <= 8) {
            let u = (int)a.local_uses[lid];
            if (u > best_u) { best_u = u; best = lid; }
        }
        i += 1;
    }
    fail_steps("a64 pick local", limit_locals());
    return -1;
}

void a64_clear_skipped_regs(struct Arm64* a, int lstart, int nloc) {
    let i = 0;
    let steps = 0;
    while (steps < limit_locals()) {
        steps += 1;
        if (i >= nloc) { return; }
        if ((int)a.local_reg[lstart + i] == 255) { a.local_reg[lstart + i] = (u8)0; }
        i += 1;
    }
    fail_steps("a64 clear regs", limit_locals());
}

int a64_assign_d_reg(struct Arm64* a, int lstart, int nloc, int best) {
    for (slot in 0..8) {
        let loc = 64 + a.cur_fbase + slot;
        if (a64_reg_free(a, lstart, nloc, loc, (int)a.local_first[best], (int)a.local_last[best])) {
            a.local_reg[best] = (u8)loc;
            if (a.cur_fbase == 8 && slot >= a.cur_fsaved) { a.cur_fsaved = align_up(slot + 1, 2); }
            return 1;
        }
    }
    return 0;
}

int a64_assign_one_reg(struct Arm64* a, int lstart, int nloc, int best, int* max_slot) {
    if (ty_is_float((int)a.ast.local_type[best])) { return a64_assign_d_reg(a, lstart, nloc, best); }
    for (slot in 0..10) {
        if (a64_reg_free(a, lstart, nloc, 19 + slot, (int)a.local_first[best], (int)a.local_last[best])) {
            a.local_reg[best] = (u8)(19 + slot);
            if (slot > *max_slot) { *max_slot = slot; }
            return 1;
        }
    }
    return 0;
}

void a64_assign_regs(struct Arm64* a, int lstart, int nloc) {
    let max_slot = -1;
    let i = 0;
    let steps = 0;
    while (steps < limit_locals()) {
        steps += 1;
        if (i >= nloc) {
            a64_clear_skipped_regs(a, lstart, nloc);
            a.cur_saved = align_up(max_slot + 1, 2);
            return;
        }
        let best = a64_pick_best_local(a, lstart, nloc);
        if (best < 0) {
            a64_clear_skipped_regs(a, lstart, nloc);
            a.cur_saved = align_up(max_slot + 1, 2);
            return;
        }
        if (a64_assign_one_reg(a, lstart, nloc, best, &max_slot) == 0) { a.local_reg[best] = (u8)255; }
        i += 1;
    }
    fail_steps("a64 assign regs", limit_locals());
}

bool a64_inst_uses_val(struct Ir* ir, int id, int target) {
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

bool a64_can_skip_load(struct Arm64* a, int start, int count, int id) {
    let ir = a.ir;
    let lid = (int)ir.inst_a[id];
    if ((int)a.local_reg[lid] < 19) { return false; }
    let need = (int)a.val_use[id];
    if (need == 0) { return true; }
    let blk = (int)ir.inst_blk[id];
    let seen = 0;
    let j = id + 1;
    let end = start + count;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (j >= end) { return seen == need; }
        if ((int)ir.inst_blk[j] != blk) { return seen == need; }
        if (a64_inst_uses_val(ir, j, id)) { seen += 1; }
        if (seen == need) { return true; }
        if ((int)ir.inst_op[j] == IR_STORE_LOCAL && a64_store_clobbers_local(a, (int)ir.inst_a[j], lid)) { return false; }
        j += 1;
    }
    fail_steps("a64 skip load", limit_ir_insts());
    return false;
}

bool a64_const_user_ok(struct Arm64* a, int j, int id) {
    let ir = a.ir;
    let op = (int)ir.inst_op[j];
    let ia = (int)ir.inst_a[j];
    let ib = (int)ir.inst_b[j];
    if (op == IR_ADD || op == IR_SUB || op == IR_SHL || op == IR_SHR) {
        if (ty_is_float((int)ir.inst_ty[j])) { return false; }
        return ib == id && ia != id;
    }
    if (op == IR_CMP) {
        if (((int)ir.inst_c[j] & 512) != 0) { return false; }
        return ib == id && ia != id;
    }
    if (op == IR_AND) {
        let mv = (int)ir.inst_a[id];
        return ib == id && ia != id && a64_mask_run_bits(mv) >= 0;
    }
    if (op == IR_MUL) {
        let mv = (int)ir.inst_a[id];
        return ib == id && ia != id && (mv == 3 || mv == 5 || mv == 9);
    }
    if (op == IR_STORE_LOCAL) {
        return ib == id && (int)a.local_reg[ia] >= 19;
    }
    if (op == IR_ARG) { return ib == id; }
    if (op == IR_RET) { return ia == id; }
    return false;
}

int a64_const_skip_kind(bool imm12_ok) {
    if (imm12_ok) { return 2; }
    return 3;
}

int a64_can_inline_const(struct Arm64* a, int start, int count, int id) {
    let ir = a.ir;
    let val = (int)ir.inst_a[id];
    let imm12_ok = val >= 0 && val <= 4095;
    let need = (int)a.val_use[id];
    if (need == 0) { return 2; }
    let end = start + count;
    let max_j = id + 512;
    if (max_j < end) { end = max_j; }
    let seen = 0;
    let j = id + 1;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (j >= end) {
            if (seen != need) { return 0; }
            return a64_const_skip_kind(imm12_ok);
        }
        if (a64_inst_uses_val(ir, j, id)) {
            if (a64_const_user_ok(a, j, id) == false) { return 0; }
            seen += 1;
            if (seen == need) { return a64_const_skip_kind(imm12_ok); }
        }
        j += 1;
    }
    fail_steps("a64 inline const", limit_ir_insts());
    return 0;
}

void a64_mark_skips(struct Arm64* a, int start, int count) {
    let ir = a.ir;
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) { return; }
        let id = start + i;
        let op = (int)ir.inst_op[id];
        if (op == IR_LOAD_LOCAL && a64_can_skip_load(a, start, count, id)) {
            a.val_skip[id] = (u8)1;
        }
        if (op == IR_CONST) {
            a.val_skip[id] = (u8)a64_can_inline_const(a, start, count, id);
        }
        i += 1;
    }
    fail_steps("a64 mark skips", limit_ir_insts());
}

int a64_size_shift(int sz) {
    if (sz == 2) { return 1; }
    if (sz == 4) { return 2; }
    if (sz == 8) { return 3; }
    return 0;
}

bool a64_op_safe_delay(struct Arm64* a, int op_id, int from_id, int to_id) {
    let ir = a.ir;
    if ((int)a.val_skip[op_id] != 1) { return true; }
    let lid = (int)ir.inst_a[op_id];
    let j = from_id + 1;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (j >= to_id) { return true; }
        if ((int)ir.inst_op[j] == IR_STORE_LOCAL && a64_store_clobbers_local(a, (int)ir.inst_a[j], lid)) { return false; }
        j += 1;
    }
    fail_steps("a64 op delay", limit_ir_insts());
    return false;
}

void a64_try_fuse_mem(struct Arm64* a, int start, int id) {
    let ir = a.ir;
    let op = (int)ir.inst_op[id];
    if (op != IR_LOAD_MEM && op != IR_STORE_MEM) { return; }
    let addr = (int)ir.inst_a[id];
    if (addr < start || (int)ir.inst_blk[addr] != (int)ir.inst_blk[id]) { return; }
    if ((int)ir.inst_op[addr] != IR_ADD || (int)a.val_use[addr] != 1) { return; }
    if ((int)a.val_skip[addr] != 0) { return; }
    let base = (int)ir.inst_a[addr];
    let off = (int)ir.inst_b[addr];
    let sz = ast_type_size(a.ast, (int)ir.inst_ty[id]);
    if (sz == 1) {
        if (a64_op_safe_delay(a, base, addr, id) && a64_op_safe_delay(a, off, addr, id)) {
            a.val_skip[addr] = (u8)4;
        }
        return;
    }
    let sh = a64_size_shift(sz);
    if (sh == 0 || off < start || (int)ir.inst_blk[off] != (int)ir.inst_blk[id]) { return; }
    if ((int)ir.inst_op[off] != IR_SHL || (int)a.val_use[off] != 1) { return; }
    let kid = (int)ir.inst_b[off];
    if (kid < start || (int)ir.inst_op[kid] != IR_CONST || (int)ir.inst_a[kid] != sh) { return; }
    let idx = (int)ir.inst_a[off];
    if (a64_op_safe_delay(a, base, addr, id) && a64_op_safe_delay(a, idx, off, id)) {
        a.val_skip[addr] = (u8)5;
        a.val_skip[off] = (u8)6;
    }
}

void a64_mark_fusions(struct Arm64* a, int start, int count) {
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) { return; }
        a64_try_fuse_mem(a, start, start + i);
        a64_try_fuse_tst(a, start, start + i);
        i += 1;
    }
    fail_steps("a64 mem fusion", limit_ir_insts());
}

void a64_try_fuse_tst(struct Arm64* a, int start, int id) {
    let ir = a.ir;
    if ((int)ir.inst_op[id] != IR_CMP || ((int)ir.inst_c[id] & 512) != 0) { return; }
    let cop = (int)ir.inst_c[id] & 255;
    let ia = (int)ir.inst_a[id];
    let ib = (int)ir.inst_b[id];
    if ((cop != 27 && cop != 28) || ia < start || (int)ir.inst_blk[ia] != (int)ir.inst_blk[id]) { return; }
    if ((int)ir.inst_op[ib] != IR_CONST || (int)ir.inst_a[ib] != 0) { return; }
    if ((int)ir.inst_op[ia] != IR_AND || (int)a.val_use[ia] != 1 || (int)a.val_skip[ia] != 0) { return; }
    if (a64_op_safe_delay(a, (int)ir.inst_a[ia], ia, id) && a64_op_safe_delay(a, (int)ir.inst_b[ia], ia, id)) {
        a.val_skip[ia] = (u8)7;
    }
}

bool a64_eff_uses_val(struct Arm64* a, int j, int target) {
    let ir = a.ir;
    let op = (int)ir.inst_op[j];
    let sk = (int)a.val_skip[j];
    if (sk == 4 || sk == 5 || sk == 6 || sk == 7) { return false; }
    if (op == IR_CMP && (int)a.val_skip[(int)ir.inst_a[j]] == 7) {
        let and_id = (int)ir.inst_a[j];
        return (int)ir.inst_a[and_id] == target || (int)ir.inst_b[and_id] == target || (int)ir.inst_b[j] == target;
    }
    if (op == IR_LOAD_MEM || op == IR_STORE_MEM) {
        let addr = (int)ir.inst_a[j];
        let ask = (int)a.val_skip[addr];
        if (ask == 4) {
            if ((int)ir.inst_a[addr] == target || (int)ir.inst_b[addr] == target) { return true; }
            return op == IR_STORE_MEM && (int)ir.inst_b[j] == target;
        }
        if (ask == 5) {
            let off = (int)ir.inst_b[addr];
            if ((int)ir.inst_a[addr] == target || (int)ir.inst_a[off] == target) { return true; }
            return op == IR_STORE_MEM && (int)ir.inst_b[j] == target;
        }
    }
    return a64_inst_uses_val(ir, j, target);
}

int a64_find_last_use(struct Arm64* a, int start, int count, int id) {
    let ir = a.ir;
    let need = (int)a.val_use[id];
    if (need <= 0) { return -1; }
    let blk = (int)ir.inst_blk[id];
    let end = start + count;
    let seen = 0;
    let last = -1;
    let j = id + 1;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (j >= end || (int)ir.inst_blk[j] != blk) { return -1; }
        if (a64_eff_uses_val(a, j, id)) {
            seen += 1;
            last = j;
            if (seen == need) { return last; }
        }
        if ((int)ir.inst_op[j] == IR_CALL || (int)ir.inst_op[j] == IR_CALL_IND) { return -1; }
        j += 1;
    }
    fail_steps("a64 last use", limit_ir_insts());
    return -1;
}

bool a64_is_temp_candidate(struct Arm64* a, int start, int count, int id) {
    let ir = a.ir;
    let op = (int)ir.inst_op[id];
    if (op == IR_NOP || op == IR_JMP || op == IR_BR || op == IR_RET) { return false; }
    if (op == IR_ARG || op == IR_STORE_LOCAL || op == IR_STORE_MEM || op == IR_STORE_VOL || op == IR_BLK_ARG) { return false; }
    if (op == IR_INTRINSIC && ty_base((int)ir.inst_ty[id]) == 10) { return false; }
    if ((int)a.val_skip[id] != 0 || (int)a.val_use[id] <= 0) { return false; }
    if (id + 1 < start + count && (int)a.val_use[id] == 1 && (int)ir.inst_blk[id + 1] == (int)ir.inst_blk[id]) {
        let nop = (int)ir.inst_op[id + 1];
        if (nop == IR_STORE_LOCAL && (int)ir.inst_b[id + 1] == id && (int)a.local_reg[(int)ir.inst_a[id + 1]] >= 19) {
            a.val_reg[id] = (u8)1;
            return false;
        }
        if (op == IR_CMP && nop == IR_BR && (int)ir.inst_a[id + 1] == id) {
            a.val_reg[id] = (u8)1;
            return false;
        }
    }
    return true;
}

void a64_pick_temp_reg(struct Arm64* a, int id, int last) {
    let lo = 0;
    let n = 7;
    let loc0 = 9;
    if (ty_is_float((int)a.ir.inst_ty[id])) { lo = 7; n = 6; loc0 = 66; }
    for (k in 0..7) {
        if (k < n && (int)a.reg_end[lo + k] <= id) {
            a.val_reg[id] = (u8)(loc0 + k);
            a.reg_end[lo + k] = (u64)last;
            return;
        }
    }
}

void a64_reset_temp_regs(struct Arm64* a) {
    let neg = (u64)0 - (u64)1;
    for (k in 0..13) { a.reg_end[k] = neg; }
}

void a64_alloc_temps(struct Arm64* a, int start, int count) {
    let ir = a.ir;
    let cur_b = -1;
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) { return; }
        let id = start + i;
        let b = (int)ir.inst_blk[id];
        if (b != cur_b) { cur_b = b; a64_reset_temp_regs(a); }
        if (a64_is_temp_candidate(a, start, count, id)) {
            let last = a64_find_last_use(a, start, count, id);
            if (last > id) { a64_pick_temp_reg(a, id, last); }
        }
        i += 1;
    }
    fail_steps("a64 alloc temps", limit_ir_insts());
}

void a64_layout_val_slots(struct Arm64* a, int start, int count, int cur_init) {
    let cur = cur_init;
    let j = 0;
    let s2 = 0;
    while (s2 < limit_ir_insts()) {
        s2 += 1;
        if (j >= count) {
            a.cur_frame = align_up(cur, 16);
            return;
        }
        let id = start + j;
        if ((int)a.val_skip[id] == 0 && (int)a.val_use[id] > 0 && (int)a.val_reg[id] == 0) {
            a.val_slot[id] = (u32)cur;
            cur += 8;
        }
        j += 1;
    }
    fail_steps("a64 val slots", limit_ir_insts());
}

void a64_layout_blk_slots(struct Arm64* a, int start, int count, int cur_init) {
    let ir = a.ir;
    let cur = cur_init;
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) {
            a64_layout_val_slots(a, start, count, cur);
            return;
        }
        let id = start + i;
        if ((int)ir.inst_op[id] == IR_BLK_PARAM) {
            a.blk_slot[(int)ir.inst_a[id]] = (u64)cur;
            cur += 8;
        }
        i += 1;
    }
    fail_steps("a64 blk slots", limit_ir_insts());
}

void a64_layout_slots(struct Arm64* a, int lstart, int nloc, int start, int count) {
    let cur = a.cur_out_bytes + (a.cur_saved + a.cur_fsaved) * 8;
    let i = 0;
    let s1 = 0;
    while (s1 < limit_locals()) {
        s1 += 1;
        if (i >= nloc) {
            a.cur_spill_base = cur;
            a64_layout_blk_slots(a, start, count, cur);
            return;
        }
        let lid = lstart + i;
        if ((int)a.local_reg[lid] < 19) {
            let sz = align_up(ast_type_size(a.ast, (int)a.ast.local_type[lid]), 8);
            if (sz < 8) { sz = 8; }
            a.local_slot[lid] = (u64)cur;
            cur += sz;
        }
        i += 1;
    }
    fail_steps("a64 loc slots", limit_locals());
}

void a64_compute_blk_next(struct Arm64* a, int start, int count) {
    let ir = a.ir;
    let none = (u64)0 - (u64)1;
    let cur_b = -1;
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) {
            if (cur_b >= 0) { a.blk_next[cur_b] = none; }
            return;
        }
        let b = (int)ir.inst_blk[start + i];
        if (b != cur_b) {
            if (cur_b >= 0) { a.blk_next[cur_b] = (u64)b; }
            cur_b = b;
        }
        i += 1;
    }
    fail_steps("a64 blk next", limit_ir_insts());
}

void a64_init_blk_weights(struct Arm64* a, int b0, int bn) {
    let k = 0;
    let steps = 0;
    while (steps < limit_ir_blocks()) {
        steps += 1;
        if (k >= bn) { return; }
        a.blk_weight[b0 + k] = (u32)1;
        a.blk_start[b0 + k] = (u32)0;
        k += 1;
    }
    fail_steps("a64 init blk w", limit_ir_blocks());
}

void a64_fill_blk_starts(struct Arm64* a, int start, int count) {
    let ir = a.ir;
    let cur_b = -1;
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) { return; }
        let b = (int)ir.inst_blk[start + i];
        if (b != cur_b) { cur_b = b; a.blk_start[b] = (u32)i; }
        i += 1;
    }
    fail_steps("a64 blk starts", limit_ir_insts());
}

void a64_set_loop_weight(struct Arm64* a, int start, int lo, int hi) {
    let ir = a.ir;
    let k = lo;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (k > hi) { return; }
        a.blk_weight[(int)ir.inst_blk[start + k]] = (u32)10;
        k += 1;
    }
    fail_steps("a64 set loop w", limit_ir_insts());
}

void a64_mark_loop_weights(struct Arm64* a, int fid, int start, int count) {
    let ir = a.ir;
    a64_init_blk_weights(a, (int)ir.fn_blk_start[fid], (int)ir.fn_blk_len[fid]);
    a64_fill_blk_starts(a, start, count);
    let i = 0;
    let s1 = 0;
    while (s1 < limit_ir_insts()) {
        s1 += 1;
        if (i >= count) { return; }
        let id = start + i;
        let op = (int)ir.inst_op[id];
        if (op == IR_JMP) {
            let t0 = (int)a.blk_start[(int)ir.inst_a[id]];
            if (t0 <= i) { a64_set_loop_weight(a, start, t0, i); }
        }
        if (op == IR_BR) {
            let bt = (int)a.blk_start[(int)ir.inst_b[id]];
            let bf = (int)a.blk_start[(int)ir.inst_c[id]];
            if (bt <= i) { a64_set_loop_weight(a, start, bt, i); }
            if (bf <= i) { a64_set_loop_weight(a, start, bf, i); }
        }
        i += 1;
    }
    fail_steps("a64 loop w", limit_ir_insts());
}

void a64_analyze_fn(struct Arm64* a, int fid) {
    let ir = a.ir;
    let start = (int)ir.fn_inst_start[fid];
    let count = (int)ir.fn_inst_len[fid];
    let lstart = (int)a.ast.fn_local_start[fid];
    let nloc = (int)a.ast.fn_local_len[fid];
    let plen = (int)a.ast.fn_param_len[fid];
    a.cur_is_leaf = 1;
    a.cur_saved = 0;
    a.cur_fsaved = 0;
    a.cur_fbase = 8;
    a.cur_frame = 0;
    a.cur_out_bytes = 0;
    a64_reset_fn_analysis(a, lstart, nloc, start, count);
    for (pi in 0..16) {
        if (pi < plen) { a.local_first[lstart + pi] = (u32)0; }
    }
    a64_mark_loop_weights(a, fid, start, count);
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) {
            a64_expand_loops(a, start, count, lstart, nloc);
            if (a.cur_is_leaf != 0 && plen <= 8) { a.cur_fbase = 16; }
            a64_assign_regs(a, lstart, nloc);
            a64_mark_skips(a, start, count);
            a64_mark_fusions(a, start, count);
            a64_alloc_temps(a, start, count);
            a64_layout_slots(a, lstart, nloc, start, count);
            a64_compute_blk_next(a, start, count);
            return;
        }
        if ((int)ir.inst_op[start + i] != IR_NOP) {
            a64_count_uses_one(a, start, start + i);
        }
        i += 1;
    }
    fail_steps("a64 analyze fn", limit_ir_insts());
}

void a64_clear_reach(struct Arm64* a) {
    let i = 0;
    let steps = 0;
    while (steps < limit_functions()) {
        steps += 1;
        if (i >= a.ast.fn_len) { return; }
        a.fn_reach[i] = (u8)0;
        i += 1;
    }
    fail_steps("a64 clear reach", limit_functions());
}

int a64_relax_fn_calls(struct Arm64* a, int fid, int qtail_init) {
    let qt = qtail_init;
    let ir = a.ir;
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
            if (c >= 0 && (int)a.ast.fn_is_extern[c] == 0 && (int)a.fn_reach[c] == 0) {
                a.fn_reach[c] = (u8)1;
                a.fn_q[qt] = (u64)c;
                qt += 1;
            }
        }
        i += 1;
    }
    fail_steps("a64 relax calls", limit_ir_insts());
    return qt;
}

void a64_mark_reachable(struct Arm64* a) {
    a64_clear_reach(a);
    if (a.main_fn < 0) { return; }
    a.fn_reach[a.main_fn] = (u8)1;
    a.fn_q[0] = (u64)a.main_fn;
    let qh = 0;
    let qt = 1;
    let steps = 0;
    while (steps < limit_functions()) {
        steps += 1;
        if (qh >= qt) { return; }
        let fid = (int)a.fn_q[qh];
        qh += 1;
        qt = a64_relax_fn_calls(a, fid, qt);
    }
    fail_steps("a64 reach bfs", limit_functions());
}
