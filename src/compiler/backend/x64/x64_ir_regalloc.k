void x64_init_ir(struct X64* x, struct Arena* arena, struct Ir* ir, struct Tokens* tokens, struct Out* err, int target) {
    x64_init(x, arena, ir.ast, tokens, ir.files, err, target);
    x.ir = ir;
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

void x_ir_record_local_pos(struct X64* x, int lid, int rel) {
    if ((u32)rel < x.local_first[lid]) { x.local_first[lid] = (u32)rel; }
    if ((u32)rel > x.local_last[lid]) { x.local_last[lid] = (u32)rel; }
}

void x_ir_use_val(struct X64* x, int start, int rel, int v) {
    if (v >= start) {
        x.val_use[v] = (u32)((int)x.val_use[v] + 1);
        if ((int)x.ir.inst_op[v] == IR_LOAD_LOCAL) {
            x_ir_record_local_pos(x, (int)x.ir.inst_a[v], rel);
        }
    }
}

bool x_ir_store_clobbers_local(struct X64* x, int store_lid, int lid) {
    if (store_lid == lid) { return true; }
    let lr = (int)x.local_reg[lid];
    if (lr != 0 && (int)x.local_reg[store_lid] == lr) { return true; }
    let lx = (int)x.local_xmm[lid];
    return lx != 0 && (int)x.local_xmm[store_lid] == lx;
}

void x_ir_count_uses_one(struct X64* x, int start, int id) {
    let ir = x.ir;
    let op = (int)ir.inst_op[id];
    let ia = (int)ir.inst_a[id];
    let ib = (int)ir.inst_b[id];
    let rel = id - start;
    let w = (u64)x.blk_weight[(int)ir.inst_blk[id]];
    if (op == IR_COPY || op == IR_NEG || op == IR_NOT || op == IR_LNOT || op == IR_CAST || op == IR_LOAD_MEM || op == IR_LOAD_VOL || op == IR_RET || op == IR_BR || op == IR_CALL_IND) {
        x_ir_use_val(x, start, rel, ia);
    }
    if (ir_op_is_bin(op) || op == IR_CMP || op == IR_STORE_MEM || op == IR_STORE_VOL) {
        x_ir_use_val(x, start, rel, ia);
        x_ir_use_val(x, start, rel, ib);
    }
    if (op == IR_STORE_LOCAL) {
        x.local_uses[ia] = x.local_uses[ia] + w;
        x_ir_record_local_pos(x, ia, rel);
        x_ir_use_val(x, start, rel, ib);
    }
    if (op == IR_ARG || op == IR_BLK_ARG) { x_ir_use_val(x, start, rel, ib); }
    if (op == IR_LOAD_LOCAL) { x.local_uses[ia] = x.local_uses[ia] + w; x_ir_record_local_pos(x, ia, rel); }
    if (op == IR_ADDR_LOCAL) { x.local_addr[ia] = (u8)1; }
    if (op == IR_INTRINSIC) { x.fn_has_intrin = 1; }
    if (op == IR_CALL || op == IR_CALL_IND) {
        x.fn_has_call = 1;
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
        x.local_xmm[lstart + i] = (u8)0;
        x.local_slot[lstart + i] = (u64)0;
        x.local_addr[lstart + i] = (u8)0;
        x.local_uses[lstart + i] = (u64)0;
        x.local_first[lstart + i] = (u32)count;
        x.local_last[lstart + i] = (u32)0;
        i += 1;
    }
    fail_steps("x64 ir reset locs", limit_locals());
}

void x_ir_expand_loop_span(struct X64* x, int lstart, int nloc, int lo, int hi) {
    let i = 0;
    let steps = 0;
    while (steps < limit_locals()) {
        steps += 1;
        if (i >= nloc) { return; }
        let lid = lstart + i;
        let f = (int)x.local_first[lid];
        let l = (int)x.local_last[lid];
        if (f <= l && l >= lo && f <= hi) {
            if (lo < f) { x.local_first[lid] = (u32)lo; }
            if (hi > l) { x.local_last[lid] = (u32)hi; }
        }
        i += 1;
    }
    fail_steps("x64 ir expand span", limit_locals());
}

void x_ir_expand_loops_pass(struct X64* x, int start, int count, int lstart, int nloc) {
    let ir = x.ir;
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) { return; }
        let id = start + i;
        let op = (int)ir.inst_op[id];
        if (op == IR_JMP) {
            let t0 = (int)x.blk_start[(int)ir.inst_a[id]];
            if (t0 <= i) { x_ir_expand_loop_span(x, lstart, nloc, t0, i); }
        }
        if (op == IR_BR) {
            let bt = (int)x.blk_start[(int)ir.inst_b[id]];
            let bf = (int)x.blk_start[(int)ir.inst_c[id]];
            if (bt <= i) { x_ir_expand_loop_span(x, lstart, nloc, bt, i); }
            if (bf <= i) { x_ir_expand_loop_span(x, lstart, nloc, bf, i); }
        }
        i += 1;
    }
    fail_steps("x64 ir expand loops", limit_ir_insts());
}

void x_ir_expand_loops(struct X64* x, int start, int count, int lstart, int nloc) {
    for (_ in 0..4) {
        x_ir_expand_loops_pass(x, start, count, lstart, nloc);
    }
}

bool x_ir_reg_free(struct X64* x, int lstart, int nloc, int reg, int first, int last) {
    let i = 0;
    let steps = 0;
    while (steps < limit_locals()) {
        steps += 1;
        if (i >= nloc) { return true; }
        let lid = lstart + i;
        if ((int)x.local_reg[lid] == reg) {
            if ((int)x.local_last[lid] >= first && (int)x.local_first[lid] <= last) { return false; }
        }
        i += 1;
    }
    fail_steps("x64 ir reg free", limit_locals());
    return false;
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
        let ok = (int)x.local_reg[lid] == 0 && (int)x.local_addr[lid] == 0 && !ty_is_float((int)x.ast.local_type[lid]);
        if (ok && ast_type_size(x.ast, (int)x.ast.local_type[lid]) <= 8) {
            let u = (int)x.local_uses[lid];
            if (u > best_u) { best_u = u; best = lid; }
        }
        i += 1;
    }
    fail_steps("x64 ir pick local", limit_locals());
    return -1;
}

void x_ir_clear_skipped_regs(struct X64* x, int lstart, int nloc) {
    let i = 0;
    let steps = 0;
    while (steps < limit_locals()) {
        steps += 1;
        if (i >= nloc) { return; }
        if ((int)x.local_reg[lstart + i] == 255) { x.local_reg[lstart + i] = (u8)0; }
        i += 1;
    }
    fail_steps("x64 ir clear regs", limit_locals());
}

int x_ir_assign_one_reg(struct X64* x, int lstart, int nloc, int max_slots, int best) {
    for (slot in 0..7) {
        if (slot < max_slots) {
            let reg = x_callee_reg_at(slot);
            if (x_ir_reg_free(x, lstart, nloc, reg, (int)x.local_first[best], (int)x.local_last[best])) {
                x.local_reg[best] = (u8)reg;
                x.used_callee_mask = x.used_callee_mask | (1 << slot);
                return 1;
            }
        }
    }
    return 0;
}

void x_ir_assign_regs(struct X64* x, int fid, int lstart, int nloc) {
    x.used_callee_mask = 0;
    if ((int)x.ast.fn_is_interrupt[fid] != 0) { return; }
    let max_slots = 5;
    if ((x.target == 2 || x.target == 3) && x.fn_has_intrin == 0) { max_slots = 7; }
    let i = 0;
    let steps = 0;
    while (steps < limit_locals()) {
        steps += 1;
        if (i >= nloc) { x_ir_clear_skipped_regs(x, lstart, nloc); return; }
        let best = x_ir_pick_best_local(x, lstart, nloc);
        if (best < 0) { x_ir_clear_skipped_regs(x, lstart, nloc); return; }
        if (x_ir_assign_one_reg(x, lstart, nloc, max_slots, best) == 0) {
            x.local_reg[best] = (u8)255;
        }
        i += 1;
    }
    fail_steps("x64 ir assign regs", limit_locals());
}

bool x_ir_xmm_free(struct X64* x, int lstart, int nloc, int xmm, int first, int last) {
    let i = 0;
    let steps = 0;
    while (steps < limit_locals()) {
        steps += 1;
        if (i >= nloc) { return true; }
        let lid = lstart + i;
        if ((int)x.local_xmm[lid] == xmm) {
            if ((int)x.local_last[lid] >= first && (int)x.local_first[lid] <= last) { return false; }
        }
        i += 1;
    }
    fail_steps("x64 ir xmm free", limit_locals());
    return false;
}

int x_ir_pick_best_f64(struct X64* x, int lstart, int nloc) {
    let best = -1;
    let best_u = 1;
    let i = 0;
    let steps = 0;
    while (steps < limit_locals()) {
        steps += 1;
        if (i >= nloc) { return best; }
        let lid = lstart + i;
        let ok = (int)x.local_xmm[lid] == 0 && (int)x.local_addr[lid] == 0 && ty_is_float((int)x.ast.local_type[lid]);
        if (ok) {
            let u = (int)x.local_uses[lid];
            if (u > best_u) { best_u = u; best = lid; }
        }
        i += 1;
    }
    fail_steps("x64 ir pick f64", limit_locals());
    return -1;
}

void x_ir_clear_skipped_xmms(struct X64* x, int lstart, int nloc) {
    let i = 0;
    let steps = 0;
    while (steps < limit_locals()) {
        steps += 1;
        if (i >= nloc) { return; }
        if ((int)x.local_xmm[lstart + i] == 255) { x.local_xmm[lstart + i] = (u8)0; }
        i += 1;
    }
    fail_steps("x64 ir clear xmms", limit_locals());
}

int x_ir_assign_one_xmm(struct X64* x, int lstart, int nloc, int min_x, int max_x, int best) {
    for (reg in 2..14) {
        if (reg >= min_x && reg <= max_x && x_ir_xmm_free(x, lstart, nloc, reg, (int)x.local_first[best], (int)x.local_last[best])) {
            x.local_xmm[best] = (u8)reg;
            x.fn_has_xmm_local = 1;
            if (reg >= 6) { x.used_xmm_mask = x.used_xmm_mask | (1 << (reg - 6)); }
            return 1;
        }
    }
    return 0;
}

void x_ir_assign_xmms(struct X64* x, int fid, int lstart, int nloc) {
    x.used_xmm_mask = 0;
    x.fn_has_xmm_local = 0;
    x.xmm_save_off = 0;
    if ((int)x.ast.fn_is_interrupt[fid] != 0 || x.target == 1 || x.target == 3) { return; }
    let min_x = 2;
    let max_x = 5;
    if (x.fn_has_call != 0 || x.fn_has_intrin != 0) {
        if (x.target != 2) { return; }
        min_x = 6;
        max_x = 13;
    } else if (x.target == 2) {
        max_x = 13;
    }
    let i = 0;
    let steps = 0;
    while (steps < limit_locals()) {
        steps += 1;
        if (i >= nloc) { x_ir_clear_skipped_xmms(x, lstart, nloc); return; }
        let best = x_ir_pick_best_f64(x, lstart, nloc);
        if (best < 0) { x_ir_clear_skipped_xmms(x, lstart, nloc); return; }
        if (x_ir_assign_one_xmm(x, lstart, nloc, min_x, max_x, best) == 0) {
            x.local_xmm[best] = (u8)255;
        }
        i += 1;
    }
    fail_steps("x64 ir assign xmms", limit_locals());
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
    if ((int)x.local_reg[lid] == 0 && (int)x.local_xmm[lid] == 0) { return false; }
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
        if ((int)ir.inst_op[j] == IR_STORE_LOCAL && x_ir_store_clobbers_local(x, (int)ir.inst_a[j], lid)) { return false; }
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
    if (ty_is_float((int)ir.inst_ty[id])) {
        if (op == IR_ADD || op == IR_SUB || op == IR_MUL || op == IR_DIV) {
            return ty_is_float((int)ir.inst_ty[j]) && (ib == id || ia == id);
        }
        if (op == IR_CMP) { return ((int)ir.inst_c[j] & 512) != 0 && ib == id && ia != id; }
        if (op == IR_STORE_LOCAL) { return ib == id && (int)x.local_xmm[ia] != 0; }
        return false;
    }
    if (op == IR_ADD || op == IR_SUB || op == IR_AND || op == IR_OR || op == IR_XOR || op == IR_MUL) {
        return !ty_is_float((int)ir.inst_ty[j]) && ib == id && ia != id;
    }
    if (op == IR_SHL || op == IR_SHR) {
        return !ty_is_float((int)ir.inst_ty[j]) && ib == id && ia != id && val >= 0 && val <= 63;
    }
    if (op == IR_CMP) {
        return ((int)ir.inst_c[j] & 512) == 0 && ib == id && ia != id;
    }
    if (op == IR_STORE_MEM) { return ib == id && ia != id; }
    if (op == IR_STORE_LOCAL) { return ib == id && (int)x.local_reg[ia] != 0; }
    if (op == IR_ARG || op == IR_RET) { return (op == IR_ARG && ib == id) || (op == IR_RET && ia == id); }
    return false;
}

bool x_ir_can_inline_const(struct X64* x, int start, int count, int id) {
    let ir = x.ir;
    let is_f = ty_is_float((int)ir.inst_ty[id]);
    if (is_f == false && x_fits_i32((int)ir.inst_a[id]) == false) { return false; }
    if (is_f && (x.target == 1 || x.target == 3)) { return false; }
    let need = (int)x.val_use[id];
    if (need == 0) { return true; }
    let end = start + count;
    let max_j = id + 512;
    if (max_j < end) { end = max_j; }
    let seen = 0;
    let j = id + 1;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (j >= end) { return seen == need; }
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

bool x_ir_fuse_uses_safe(struct X64* x, int start, int count, int id, int lid) {
    let ir = x.ir;
    let need = (int)x.val_use[id];
    if (need == 1) { return true; }
    let blk = (int)ir.inst_blk[id];
    let seen = 1;
    let j = id + 2;
    let end = start + count;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (j >= end || (int)ir.inst_blk[j] != blk) { return false; }
        if (x_ir_eff_uses_val(x, j, id)) {
            seen += 1;
            if (seen == need) { return true; }
        }
        if ((int)ir.inst_op[j] == IR_STORE_LOCAL && x_ir_store_clobbers_local(x, (int)ir.inst_a[j], lid)) { return false; }
        j += 1;
    }
    fail_steps("x64 ir fuse uses", limit_ir_insts());
    return false;
}

void x_ir_mark_fuse_one(struct X64* x, int start, int count, int id) {
    let ir = x.ir;
    let op = (int)ir.inst_op[id];
    if (x_ir_op_produces_rax(op) == false || (int)x.val_use[id] < 1) { return; }
    if ((int)ir.inst_blk[id + 1] != (int)ir.inst_blk[id] || (int)ir.inst_op[id + 1] != IR_STORE_LOCAL) { return; }
    if ((int)ir.inst_b[id + 1] != id) { return; }
    let lid = (int)ir.inst_a[id + 1];
    if (ty_is_float((int)ir.inst_ty[id])) {
        let lx = (int)x.local_xmm[lid];
        if (lx != 0 && x_ir_fuse_uses_safe(x, start, count, id, lid)) { x.val_reg[id] = (u8)(200 + lx); }
        return;
    }
    let lreg = (int)x.local_reg[lid];
    if (lreg != 0 && x_ir_fuse_uses_safe(x, start, count, id, lid)) { x.val_reg[id] = (u8)lreg; }
}

int x_ir_next_emitted(struct X64* x, int start, int count, int i) {
    let ir = x.ir;
    let blk = (int)ir.inst_blk[start + i];
    let j = i + 1;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (j >= count) { return -1; }
        let nid = start + j;
        if ((int)ir.inst_blk[nid] != blk) { return -1; }
        let nop = (int)ir.inst_op[nid];
        if (nop != IR_NOP && (int)x.val_skip[nid] == 0) { return nid; }
        j += 1;
    }
    fail_steps("x64 ir next emit", limit_ir_insts());
    return -1;
}

bool x_ir_op_can_target_reg(int op) {
    return op == IR_ADD || op == IR_SUB || op == IR_MUL || op == IR_AND || op == IR_OR || op == IR_XOR;
}

int x_ir_chain_reg_for(struct X64* x, int id, int nxt) {
    let ir = x.ir;
    let op = (int)ir.inst_op[id];
    let nop = (int)ir.inst_op[nxt];
    let na = (int)ir.inst_a[nxt];
    let nb = (int)ir.inst_b[nxt];
    if (nop == IR_STORE_MEM) {
        let eff_nb = nb;
        if ((int)x.val_skip[nb] == 9) { eff_nb = (int)ir.inst_a[nb]; }
        if (eff_nb == id && (int)x.val_skip[na] >= 4) { return 254; }
        if (na == id && eff_nb != id && (int)x.val_skip[na] == 0) { return 254; }
        return 0;
    }
    if (nop == IR_LOAD_MEM && (int)x.val_skip[na] >= 4) { return 0; }
    let is_f = ty_is_float((int)ir.inst_ty[id]);
    if ((ir_op_is_bin(op) && is_f) || (op == IR_CAST && is_f)) {
        if (nop == IR_STORE_LOCAL && nb == id && (int)x.local_xmm[na] != 0) { return 252; }
        if ((na == id && nb != id) || (nb == id && na != id)) {
            if ((ir_op_is_bin(nop) && ty_is_float((int)ir.inst_ty[nxt])) || (nop == IR_CMP && ((int)ir.inst_c[nxt] & 512) != 0)) {
                return 252;
            }
        }
        return 0;
    }
    if (nop == IR_CMP && (int)x.val_skip[na] == 7) {
        if ((int)ir.inst_a[na] == id && nb != id) { return 254; }
        return 0;
    }
    if ((nop == IR_ADD || nop == IR_SUB) && (int)x.val_skip[na] == 8) {
        if ((int)ir.inst_a[na] == id && nb != id) { return 254; }
        return 0;
    }
    if (nop == IR_NEG || nop == IR_NOT || nop == IR_LNOT || nop == IR_CAST || nop == IR_LOAD_MEM || nop == IR_LOAD_VOL || nop == IR_RET || nop == IR_BR || nop == IR_CALL_IND) {
        if (na == id) { return 254; }
        return 0;
    }
    if (nop == IR_ARG && nb == id && na < abi_reg_count(x.target) && x_ir_op_can_target_reg(op)) { return 230 + x_reg_arg(x.target, na); }
    if (nop == IR_STORE_LOCAL || nop == IR_ARG || nop == IR_BLK_ARG) {
        if (nb == id) { return 254; }
        return 0;
    }
    if (nop == IR_CMP || nop == IR_STORE_VOL) {
        if (na == id && nb != id) { return 254; }
        return 0;
    }
    if (ir_op_is_bin(nop) && !ty_is_float((int)ir.inst_ty[nxt])) {
        if (na == id && nb != id) { return 254; }
        if (ir_is_comm(nop) && nb == id && na != id) { return 254; }
    }
    return 0;
}

bool x_ir_eff_uses_val(struct X64* x, int j, int target) {
    let ir = x.ir;
    let op = (int)ir.inst_op[j];
    let sk = (int)x.val_skip[j];
    if (sk >= 4 && sk <= 11) { return false; }
    if (op == IR_CMP && (int)x.val_skip[(int)ir.inst_a[j]] == 7) {
        return (int)ir.inst_a[(int)ir.inst_a[j]] == target || (int)ir.inst_b[j] == target;
    }
    if ((op == IR_ADD || op == IR_SUB) && (int)x.val_skip[(int)ir.inst_a[j]] == 8) {
        return (int)ir.inst_a[(int)ir.inst_a[j]] == target || (int)ir.inst_b[j] == target;
    }
    if (op == IR_LOAD_VOL || op == IR_STORE_VOL) {
        let va = (int)ir.inst_a[j];
        if ((int)x.val_skip[va] == 10 && (int)ir.inst_a[va] == target) { return true; }
    }
    if (op == IR_LOAD_MEM || op == IR_STORE_MEM) {
        let addr = (int)ir.inst_a[j];
        let ask = (int)x.val_skip[addr];
        let vb = (int)ir.inst_b[j];
        if (op == IR_STORE_MEM && (int)x.val_skip[vb] == 9) { vb = (int)ir.inst_a[vb]; }
        if (ask == 4) {
            if ((int)ir.inst_a[addr] == target || (int)ir.inst_b[addr] == target) { return true; }
            return op == IR_STORE_MEM && vb == target;
        }
        if (ask == 5) {
            let off = (int)ir.inst_b[addr];
            if ((int)ir.inst_a[addr] == target || (int)ir.inst_a[off] == target) { return true; }
            return op == IR_STORE_MEM && vb == target;
        }
        if (ask == 10 && (int)ir.inst_a[addr] == target) { return true; }
        if (op == IR_STORE_MEM) { return addr == target || vb == target; }
    }
    return x_ir_inst_uses_val(ir, j, target);
}

int x_ir_find_r11_user(struct X64* x, int start, int count, int id, int i) {
    let ir = x.ir;
    let blk = (int)ir.inst_blk[id];
    let j = i + 1;
    let steps = 0;
    while (steps < limit_parse_stack()) {
        steps += 1;
        if (j >= count) { return -1; }
        let uid = start + j;
        if ((int)ir.inst_blk[uid] != blk) { return -1; }
        let uop = (int)ir.inst_op[uid];
        if (uop == IR_CALL || uop == IR_CALL_IND || uop == IR_INTRINSIC) { return -1; }
        if (x_ir_eff_uses_val(x, uid, id)) { return j; }
        j += 1;
    }
    fail_steps("x64 ir r11 user", limit_parse_stack());
    return -1;
}

int x_ir_mark_temp_reg(struct X64* x, int start, int count, int id, int i, int r11_until) {
    let ir = x.ir;
    let op = (int)ir.inst_op[id];
    if ((int)x.val_skip[id] != 0 || (int)x.val_reg[id] != 0 || x_ir_op_produces_rax(op) == false || (int)x.val_use[id] != 1) {
        return r11_until;
    }
    let nxt = x_ir_next_emitted(x, start, count, i);
    if (nxt >= 0) { x.val_reg[id] = (u8)x_ir_chain_reg_for(x, id, nxt); }
    if ((int)x.val_reg[id] != 0 || i <= r11_until) { return r11_until; }
    if (ir_op_is_bin(op) && ty_is_float((int)ir.inst_ty[id])) { return r11_until; }
    let u_rel = x_ir_find_r11_user(x, start, count, id, i);
    if (u_rel < 0) { return r11_until; }
    x.val_reg[id] = (u8)253;
    return u_rel;
}

int x_ir_size_shift(int sz) {
    if (sz == 2) { return 1; }
    if (sz == 4) { return 2; }
    if (sz == 8) { return 3; }
    return 0;
}

bool x_ir_op_safe_delay(struct X64* x, int op_id, int from_id, int to_id) {
    let ir = x.ir;
    if ((int)x.val_skip[op_id] != 1) { return true; }
    let lid = (int)ir.inst_a[op_id];
    let j = from_id + 1;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (j >= to_id) { return true; }
        if ((int)ir.inst_op[j] == IR_STORE_LOCAL && x_ir_store_clobbers_local(x, (int)ir.inst_a[j], lid)) { return false; }
        j += 1;
    }
    fail_steps("x64 ir op delay", limit_ir_insts());
    return false;
}

void x_ir_try_fuse_mem(struct X64* x, int start, int id) {
    let ir = x.ir;
    let op = (int)ir.inst_op[id];
    if (op != IR_LOAD_MEM && op != IR_STORE_MEM) { return; }
    let addr = (int)ir.inst_a[id];
    if (addr < start || (int)ir.inst_blk[addr] != (int)ir.inst_blk[id]) { return; }
    if ((int)ir.inst_op[addr] != IR_ADD || (int)x.val_use[addr] != 1 || (int)x.val_skip[addr] != 0) { return; }
    let base = (int)ir.inst_a[addr];
    let off = (int)ir.inst_b[addr];
    let sz = ast_type_size(x.ast, (int)ir.inst_ty[id]);
    if (sz == 1) {
        if (x_ir_op_safe_delay(x, base, addr, id) && x_ir_op_safe_delay(x, off, addr, id)) { x.val_skip[addr] = (u8)4; }
        return;
    }
    let sh = x_ir_size_shift(sz);
    if (sh == 0 || off < start || (int)ir.inst_blk[off] != (int)ir.inst_blk[id]) { return; }
    if ((int)ir.inst_op[off] != IR_SHL || (int)x.val_use[off] != 1) { return; }
    let kid = (int)ir.inst_b[off];
    if (kid < start || (int)ir.inst_op[kid] != IR_CONST || (int)ir.inst_a[kid] != sh) { return; }
    let idx = (int)ir.inst_a[off];
    if (x_ir_op_safe_delay(x, base, addr, id) && x_ir_op_safe_delay(x, idx, off, id)) {
        x.val_skip[addr] = (u8)5;
        x.val_skip[off] = (u8)6;
        if ((int)x.val_use[kid] == 1) { x.val_skip[kid] = (u8)2; }
    }
}

void x_ir_try_fuse_test(struct X64* x, int start, int id) {
    let ir = x.ir;
    if ((int)ir.inst_op[id] != IR_CMP) { return; }
    let flags = (int)ir.inst_c[id];
    let cmp_op = flags & 255;
    if ((flags & 512) != 0 || (cmp_op != 27 && cmp_op != 28)) { return; }
    let ib = (int)ir.inst_b[id];
    if ((int)ir.inst_op[ib] != IR_CONST || (int)x.val_skip[ib] != 2 || (int)ir.inst_a[ib] != 0) { return; }
    let ia = (int)ir.inst_a[id];
    if (ia < start || (int)ir.inst_blk[ia] != (int)ir.inst_blk[id]) { return; }
    if ((int)ir.inst_op[ia] != IR_AND || (int)x.val_use[ia] != 1 || (int)x.val_skip[ia] != 0) { return; }
    let kb = (int)ir.inst_b[ia];
    if ((int)ir.inst_op[kb] != IR_CONST || (int)x.val_skip[kb] != 2) { return; }
    let mask = (int)ir.inst_a[kb];
    if (mask < 0 || mask > 2147483647) { return; }
    if (x_ir_op_safe_delay(x, (int)ir.inst_a[ia], ia, id)) { x.val_skip[ia] = (u8)7; }
}

void x_ir_try_fuse_lea(struct X64* x, int start, int id) {
    let ir = x.ir;
    let op = (int)ir.inst_op[id];
    if ((op != IR_ADD && op != IR_SUB) || ty_is_float((int)ir.inst_ty[id])) { return; }
    let ib = (int)ir.inst_b[id];
    if ((int)ir.inst_op[ib] != IR_CONST || (int)x.val_skip[ib] != 2) { return; }
    if (op == IR_SUB && (int)ir.inst_a[ib] == -2147483648) { return; }
    let ia = (int)ir.inst_a[id];
    if (ia < start || (int)ir.inst_blk[ia] != (int)ir.inst_blk[id]) { return; }
    if ((int)x.val_use[ia] != 1 || (int)x.val_skip[ia] != 0 || ty_is_float((int)ir.inst_ty[ia])) { return; }
    let aop = (int)ir.inst_op[ia];
    let kb = (int)ir.inst_b[ia];
    if ((int)ir.inst_op[kb] != IR_CONST || (int)x.val_skip[kb] != 2) { return; }
    let kv = (int)ir.inst_a[kb];
    let ok = (aop == IR_MUL && (kv == 3 || kv == 5 || kv == 9)) || (aop == IR_SHL && kv == 1);
    if (ok && x_ir_op_safe_delay(x, (int)ir.inst_a[ia], ia, id)) { x.val_skip[ia] = (u8)8; }
}

void x_ir_try_fuse_narrow_store(struct X64* x, int start, int id) {
    let ir = x.ir;
    if ((int)ir.inst_op[id] != IR_STORE_MEM || ty_is_float((int)ir.inst_ty[id])) { return; }
    let sz = ast_type_size(x.ast, (int)ir.inst_ty[id]);
    if (sz != 1 && sz != 2 && sz != 4) { return; }
    let vb = (int)ir.inst_b[id];
    if (vb < start || (int)ir.inst_blk[vb] != (int)ir.inst_blk[id] || (int)x.val_use[vb] != 1 || (int)x.val_skip[vb] != 0) { return; }
    let vop = (int)ir.inst_op[vb];
    let ok = false;
    if (vop == IR_CAST && !ty_is_float((int)ir.inst_b[vb]) && !ty_is_float((int)ir.inst_ty[vb])) {
        ok = ty_base((int)ir.inst_ty[vb]) != 9 && ast_type_size(x.ast, (int)ir.inst_ty[vb]) >= sz;
    } else if ((sz == 1 || sz == 2) && vop == IR_AND) {
        let kb = (int)ir.inst_b[vb];
        let full = 255;
        if (sz == 2) { full = 65535; }
        ok = (int)ir.inst_op[kb] == IR_CONST && (int)x.val_skip[kb] == 2 && ((int)ir.inst_a[kb] & full) == full;
    }
    if (ok && x_ir_op_safe_delay(x, (int)ir.inst_a[vb], vb, id)) { x.val_skip[vb] = (u8)9; }
}

bool x_ir_is_addr_use(struct X64* x, int j, int id) {
    let ir = x.ir;
    let op = (int)ir.inst_op[j];
    if (op == IR_LOAD_MEM || op == IR_LOAD_VOL) { return true; }
    if (op == IR_STORE_MEM || op == IR_STORE_VOL) { return (int)ir.inst_b[j] != id; }
    return (int)ir.inst_op[id] == IR_ADDR_LOCAL && (int)x.val_skip[j] == 10;
}

bool x_ir_all_uses_addr(struct X64* x, int start, int count, int id) {
    let ir = x.ir;
    let need = (int)x.val_use[id];
    let is_add = (int)ir.inst_op[id] == IR_ADD;
    let seen = 0;
    let j = id + 1;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (j >= start + count || (is_add && (int)ir.inst_blk[j] != (int)ir.inst_blk[id])) { return false; }
        if (x_ir_inst_uses_val(ir, j, id)) {
            if (!x_ir_is_addr_use(x, j, id)) { return false; }
            if (is_add && !x_ir_op_safe_delay(x, (int)ir.inst_a[id], id, j)) { return false; }
            seen += 1;
            if (seen == need) { return true; }
        }
        j += 1;
    }
    fail_steps("x64 ir addr uses", limit_ir_insts());
    return false;
}

void x_ir_try_fold_addr(struct X64* x, int start, int count, int id) {
    let ir = x.ir;
    let op = (int)ir.inst_op[id];
    if ((op != IR_ADD && op != IR_ADDR_LOCAL && op != IR_ADDR_GLOBAL) || (int)x.val_use[id] < 1 || (int)x.val_skip[id] != 0) { return; }
    if (op == IR_ADD) {
        let base = (int)ir.inst_a[id];
        let off = (int)ir.inst_b[id];
        if (ty_is_float((int)ir.inst_ty[id]) || (int)ir.inst_op[off] != IR_CONST || (int)x.val_skip[off] != 2) { return; }
        let stable = (int)x.val_skip[base] == 1 || (int)ir.inst_op[base] == IR_ADDR_LOCAL;
        if ((int)x.val_use[id] != 1 && !stable) { return; }
    }
    if (!x_ir_all_uses_addr(x, start, count, id)) { return; }
    if (op == IR_ADD) { x.val_skip[id] = (u8)10; } else { x.val_skip[id] = (u8)11; }
}

void x_ir_mark_addr_folds(struct X64* x, int start, int count) {
    let i = count - 1;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i < 0) { return; }
        x_ir_try_fold_addr(x, start, count, start + i);
        i -= 1;
    }
    fail_steps("x64 ir addr folds", limit_ir_insts());
}

void x_ir_mark_mem_fusion(struct X64* x, int start, int count) {
    x_ir_mark_addr_folds(x, start, count);
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) { return; }
        let id = start + i;
        x_ir_try_fuse_mem(x, start, id);
        x_ir_try_fuse_test(x, start, id);
        x_ir_try_fuse_lea(x, start, id);
        x_ir_try_fuse_narrow_store(x, start, id);
        i += 1;
    }
    fail_steps("x64 ir mem fusion", limit_ir_insts());
}

void x_ir_mark_chains(struct X64* x, int start, int count) {
    let r11_until = -1;
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) { return; }
        let id = start + i;
        if (i + 1 < count) { x_ir_mark_fuse_one(x, start, count, id); }
        r11_until = x_ir_mark_temp_reg(x, start, count, id, i, r11_until);
        i += 1;
    }
    fail_steps("x64 ir chains", limit_ir_insts());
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
        i += 1;
    }
    fail_steps("x64 ir skips", limit_ir_insts());
}

int x_ir_reserve_xmm_save(struct X64* x, int cur_init) {
    let cur = align_up(cur_init, 16);
    if (x.used_xmm_mask == 0) { return cur; }
    x.xmm_save_off = cur;
    for (slot in 0..8) {
        if ((x.used_xmm_mask & (1 << slot)) != 0) { cur += 16; }
    }
    return align_up(cur, 16);
}

void x_ir_layout_val_slots(struct X64* x, int start, int count, int cur_init) {
    let cur = cur_init;
    let j = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (j >= count) {
            x.cur_frame = x_ir_reserve_xmm_save(x, cur);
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

bool x_ir_local_has_slot(struct X64* x, int lid) {
    return x.trace_enabled != 0 || !x_ir_local_is_dead(x, lid);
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
        if ((int)x.local_reg[lid] == 0 && (int)x.local_xmm[lid] == 0 && x_ir_local_has_slot(x, lid)) {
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
        x.blk_start[b0 + k] = (u32)0;
        k += 1;
    }
    fail_steps("x64 ir init blk w", limit_ir_blocks());
}

void x_ir_fill_blk_starts(struct X64* x, int start, int count) {
    let ir = x.ir;
    let cur_b = -1;
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) { return; }
        let b = (int)ir.inst_blk[start + i];
        if (b != cur_b) { cur_b = b; x.blk_start[b] = (u32)i; }
        i += 1;
    }
    fail_steps("x64 ir blk starts", limit_ir_insts());
}

void x_ir_set_loop_weight(struct X64* x, int start, int lo, int hi) {
    let ir = x.ir;
    let k = lo;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (k > hi) { return; }
        x.blk_weight[(int)ir.inst_blk[start + k]] = (u32)10;
        k += 1;
    }
    fail_steps("x64 ir set loop w", limit_ir_insts());
}

void x_ir_mark_loop_weights(struct X64* x, int fid, int start, int count) {
    let ir = x.ir;
    x_ir_init_blk_weights(x, (int)ir.fn_blk_start[fid], (int)ir.fn_blk_len[fid]);
    x_ir_fill_blk_starts(x, start, count);
    let i = 0;
    let s1 = 0;
    while (s1 < limit_ir_insts()) {
        s1 += 1;
        if (i >= count) { return; }
        let id = start + i;
        let op = (int)ir.inst_op[id];
        if (op == IR_JMP) {
            let t0 = (int)x.blk_start[(int)ir.inst_a[id]];
            if (t0 <= i) { x_ir_set_loop_weight(x, start, t0, i); }
        }
        if (op == IR_BR) {
            let bt = (int)x.blk_start[(int)ir.inst_b[id]];
            let bf = (int)x.blk_start[(int)ir.inst_c[id]];
            if (bt <= i) { x_ir_set_loop_weight(x, start, bt, i); }
            if (bf <= i) { x_ir_set_loop_weight(x, start, bf, i); }
        }
        i += 1;
    }
    fail_steps("x64 ir loop w", limit_ir_insts());
}

bool x_ir_local_is_dead(struct X64* x, int lid) {
    return (int)x.local_uses[lid] == 0 && (int)x.local_addr[lid] == 0;
}

void x_ir_weigh_params(struct X64* x, int fid, int plen) {
    let pstart = (int)x.ast.fn_param_start[fid];
    for (pi in 0..plen) {
        let lid = (int)x.ast.param_local[pstart + pi];
        if (!x_ir_local_is_dead(x, lid)) { x.local_uses[lid] = x.local_uses[lid] + (u64)1; }
    }
}

void x_ir_analyze_fn(struct X64* x, int fid) {
    let ir = x.ir;
    let start = (int)ir.fn_inst_start[fid];
    let count = (int)ir.fn_inst_len[fid];
    let lstart = (int)x.ast.fn_local_start[fid];
    let nloc = (int)x.ast.fn_local_len[fid];
    let plen = (int)x.ast.fn_param_len[fid];
    x.cur_frame = 0;
    x.cur_out_bytes = 0;
    x.fn_has_intrin = 0;
    x.fn_has_call = 0;
    x_ir_reset_fn(x, lstart, nloc, start, count);
    for (pi in 0..16) {
        if (pi < plen) { x.local_first[(int)x.ast.param_local[(int)x.ast.fn_param_start[fid] + pi]] = (u32)0; }
    }
    x_ir_mark_loop_weights(x, fid, start, count);
    let i = 0;
    let steps = 0;
    while (steps < limit_ir_insts()) {
        steps += 1;
        if (i >= count) {
            x_ir_weigh_params(x, fid, plen);
            x_ir_expand_loops(x, start, count, lstart, nloc);
            x_ir_assign_regs(x, fid, lstart, nloc);
            x_ir_assign_xmms(x, fid, lstart, nloc);
            x_ir_mark_skips(x, start, count);
            x_ir_mark_mem_fusion(x, start, count);
            x_ir_mark_chains(x, start, count);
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