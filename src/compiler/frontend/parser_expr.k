int binop_prec(int kind) {
    if (kind == 24) { return 70; }
    if (kind == 25) { return 70; }
    if (kind == 50) { return 70; }
    if (kind == 22) { return 60; }
    if (kind == 23) { return 60; }
    if (kind == 37) { return 50; }
    if (kind == 38) { return 50; }
    if (kind == 29) { return 40; }
    if (kind == 30) { return 40; }
    if (kind == 31) { return 40; }
    if (kind == 32) { return 40; }
    if (kind == 27) { return 30; }
    if (kind == 28) { return 30; }
    if (kind == 33) { return 25; }
    if (kind == 35) { return 20; }
    if (kind == 34) { return 15; }
    if (kind == 52) { return 10; }
    if (kind == 53) { return 5; }
    return 0;
}

int prefix_op(int kind) {
    if (kind == 23) { return 1; }
    if (kind == 36) { return 2; }
    if (kind == 33) { return 3; }
    if (kind == 24) { return 4; }
    if (kind == 51) { return 5; }
    return 0;
}

void p_val_push(struct Parser* p, int expr_id) {
    if (p.val_len >= limit_parse_stack()) {
        fail_capacity("expr value stack", limit_parse_stack());
    }
    p.val_stack[p.val_len] = (u64)expr_id;
    p.val_len = p.val_len + 1;
}

int p_val_pop(struct Parser* p) {
    if (p.val_len <= 0) {
        p_error(p, "missing operand in expression");
        return -1;
    }
    p.val_len = p.val_len - 1;
    return (int)p.val_stack[p.val_len];
}

void p_op_push(struct Parser* p, int kind, int a, int b, int c, int d, int tok) {
    if (p.op_len >= limit_parse_stack()) {
        fail_capacity("expr op stack", limit_parse_stack());
    }
    let idx = p.op_len;
    p.op_kind[idx] = (u64)kind;
    p.op_a[idx] = (u64)a;
    p.op_b[idx] = (u64)b;
    p.op_c[idx] = (u64)c;
    p.op_d[idx] = (u64)d;
    p.op_tok[idx] = (u64)tok;
    p.op_len = idx + 1;
}

bool p_reduce_one(struct Parser* p) {
    let idx = p.op_len - 1;
    let ok = (int)p.op_kind[idx];
    let oa = (int)p.op_a[idx];
    let tok = (int)p.op_tok[idx];
    p.op_len = idx;
    if (ok == 2) {
        let rhs = p_val_pop(p);
        p_val_push(p, ast_new_expr(p.ast, 6, oa, rhs, 0, tok));
        return true;
    }
    if (ok == 3) {
        let rhs = p_val_pop(p);
        p_val_push(p, ast_new_expr(p.ast, 7, oa, rhs, 0, tok));
        return true;
    }
    let rhs = p_val_pop(p);
    let lhs = p_val_pop(p);
    p_val_push(p, ast_new_expr(p.ast, 8, oa, lhs, rhs, tok));
    return true;
}

void p_reduce_prec(struct Parser* p, int min_prec) {
    let steps = 0;
    while (steps < limit_parse_stack()) {
        steps = steps + 1;
        if (p.op_len <= 0) {
            return;
        }
        let ok = (int)p.op_kind[p.op_len - 1];
        if (ok >= 4) {
            return;
        }
        let prec = (int)p.op_b[p.op_len - 1];
        if (prec < min_prec) {
            return;
        }
        let reduced = p_reduce_one(p);
        if (reduced == false) {
            return;
        }
    }
    fail_steps("expr reduce", limit_parse_stack());
}

bool p_is_cast_at(struct Parser* p, int at) {
    let k = p_kind_at(p, at);
    if (ty_from_keyword(k) != 0) {
        return true;
    }
    if (k == 13) {
        return true;
    }
    if (k == 0) {
        if (at < p.end) {
            if (p_tok_is(p, at, "void")) { return true; }
            if (p_tok_is(p, at, "f64")) { return true; }
            if (p_tok_is(p, at, "const")) { return true; }
            return p_tok_is(p, at, "volatile");
        }
    }
    return false;
}

void p_call_append_arg(struct Parser* p, int frame_idx, int arg_expr) {
    let node = ast_new_arg(p.ast, arg_expr);
    let last = (int)p.op_c[frame_idx];
    if (last < 0) {
        p.op_b[frame_idx] = (u64)node;
    } else {
        p.ast.arg_next[last] = (u64)node;
    }
    p.op_c[frame_idx] = (u64)node;
    p.op_d[frame_idx] = (u64)((int)p.op_d[frame_idx] + 1);
}

int p_expr_want_val(struct Parser* p) {
    let k = p_kind(p);
    let tok = p.pos;
    if (k == 1) {
        p.pos = p.pos + 1;
        p_val_push(p, ast_new_expr(p.ast, 1, p_parse_int_literal(p, tok), 0, 0, tok));
        return 0;
    }
    if (k == 2) {
        p.pos = p.pos + 1;
        p_val_push(p, ast_new_expr(p.ast, 2, (int)p.tokens.value[tok], 0, 0, tok));
        return 0;
    }
    if (k == 3) {
        p.pos = p.pos + 1;
        p_val_push(p, ast_new_expr(p.ast, 3, 0, 0, 0, tok));
        return 0;
    }
    if (k == 20) {
        p.pos = p.pos + 1;
        p_val_push(p, ast_new_expr(p.ast, 4, 1, 0, 0, tok));
        return 0;
    }
    if (k == 21) {
        p.pos = p.pos + 1;
        p_val_push(p, ast_new_expr(p.ast, 4, 0, 0, 0, tok));
        return 0;
    }
    return p_expr_want_val_more(p, k, tok);
}

int p_parse_sizeof(struct Parser* p, int tok) {
    p.pos = p.pos + 1;
    let sty = p_parse_type(p);
    if (p_expect(p, 42, "expected ')' after sizeof type") == false) {
        return -1;
    }
    p_val_push(p, ast_new_expr(p.ast, 12, sty, 0, 0, tok));
    return 0;
}

int p_expr_want_val_more(struct Parser* p, int k, int tok) {
    if (k == 0) {
        p.pos = p.pos + 1;
        if (p_kind(p) == 41) {
            if (p_tok_is(p, tok, "sizeof")) {
                return p_parse_sizeof(p, tok);
            }
            p.pos = p.pos + 1;
            if (p_kind(p) == 42) {
                p.pos = p.pos + 1;
                p_val_push(p, ast_new_expr(p.ast, 9, -1, 0, -1, tok));
                return 0;
            }
            p_op_push(p, 6, tok, -1, -1, 0, tok);
            return 1;
        }
        p_val_push(p, ast_new_expr(p.ast, 5, -1, 0, 0, tok));
        return 0;
    }
    let up = prefix_op(k);
    if (up != 0) {
        p.pos = p.pos + 1;
        p_op_push(p, 2, up, 100, 0, 0, tok);
        return 1;
    }
    if (k == 41) {
        p.pos = p.pos + 1;
        if (p_is_cast_at(p, p.pos)) {
            let cty = p_parse_type(p);
            let ok = p_expect(p, 42, "expected ')' after cast type");
            if (ok == false) {
                return -1;
            }
            p_op_push(p, 3, cty, 100, 0, 0, tok);
            return 1;
        }
        p_op_push(p, 4, 0, 0, 0, 0, tok);
        return 1;
    }
    p_error(p, "expected expression");
    return -1;
}

int p_expr_close_paren(struct Parser* p) {
    p_reduce_prec(p, 1);
    if (p.op_len <= 0) {
        return 2;
    }
    let top = p.op_len - 1;
    let ok = (int)p.op_kind[top];
    if (ok == 4) {
        p.op_len = top;
        p.pos = p.pos + 1;
        return 0;
    }
    if (ok == 6) {
        let arg_e = p_val_pop(p);
        p_call_append_arg(p, top, arg_e);
        let first = (int)p.op_b[top];
        let count = (int)p.op_d[top];
        let ctok = (int)p.op_tok[top];
        p.op_len = top;
        p.pos = p.pos + 1;
        p_val_push(p, ast_new_expr(p.ast, 9, first, count, -1, ctok));
        return 0;
    }
    return 2;
}

int p_expr_have_val(struct Parser* p) {
    let k = p_kind(p);
    let tok = p.pos;
    if (k == 45) {
        p.pos = p.pos + 1;
        p_op_push(p, 5, 0, 0, 0, 0, tok);
        return 1;
    }
    if (k == 47) {
        p.pos = p.pos + 1;
        if (p_kind(p) != 0) {
            p_error(p, "expected field name after '.'");
            return -1;
        }
        let ftok = p.pos;
        p.pos = p.pos + 1;
        let base = p_val_pop(p);
        p_val_push(p, ast_new_expr(p.ast, 11, base, 0, 0, ftok));
        return 0;
    }
    let prec = binop_prec(k);
    if (prec > 0) {
        p_reduce_prec(p, prec);
        p.pos = p.pos + 1;
        p_op_push(p, 1, k, prec, 0, 0, tok);
        return 1;
    }
    return p_expr_have_val_delim(p, k);
}

int p_expr_have_val_delim(struct Parser* p, int k) {
    if (k == 40) {
        p_reduce_prec(p, 1);
        if (p.op_len <= 0) {
            return 2;
        }
        let top = p.op_len - 1;
        if ((int)p.op_kind[top] != 6) {
            return 2;
        }
        let arg_e = p_val_pop(p);
        p_call_append_arg(p, top, arg_e);
        p.pos = p.pos + 1;
        return 1;
    }
    if (k == 42) {
        return p_expr_close_paren(p);
    }
    if (k == 46) {
        p_reduce_prec(p, 1);
        if (p.op_len <= 0) {
            return 2;
        }
        let top = p.op_len - 1;
        if ((int)p.op_kind[top] != 5) {
            return 2;
        }
        let itok = (int)p.op_tok[top];
        p.op_len = top;
        p.pos = p.pos + 1;
        let idx = p_val_pop(p);
        let base = p_val_pop(p);
        p_val_push(p, ast_new_expr(p.ast, 10, base, idx, 0, itok));
        return 0;
    }
    return 2;
}

int p_parse_expr(struct Parser* p) {
    let saved_op = p.op_len;
    let saved_val = p.val_len;
    let state = 1;
    let steps = 0;
    while (steps < limit_tokens()) {
        steps = steps + 1;
        if (p.had_error != 0) {
            p.op_len = saved_op;
            p.val_len = saved_val;
            return -1;
        }
        if (state == 1) {
            state = p_expr_want_val(p);
        } else {
            state = p_expr_have_val(p);
        }
        if (state == 2) {
            p_reduce_prec(p, 1);
            if (p.op_len != saved_op) {
                p_error(p, "unclosed delimiter in expression");
                return -1;
            }
            return p_val_pop(p);
        }
        if (state < 0) {
            return -1;
        }
    }
    fail_steps("parse expr", limit_tokens());
    return -1;
}
