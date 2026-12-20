void p_blk_push(struct Parser* p, int kind, int owner) {
    if (p.blk_len >= limit_parse_stack()) {
        fail_capacity("block stack", limit_parse_stack());
    }
    let idx = p.blk_len;
    p.blk_kind[idx] = (u64)kind;
    p.blk_owner[idx] = (u64)owner;
    p.blk_first[idx] = (u64)0 - (u64)1;
    p.blk_last[idx] = (u64)0 - (u64)1;
    p.blk_len = idx + 1;
}

void p_blk_append(struct Parser* p, int stmt_id) {
    let top = p.blk_len - 1;
    let last = (int)p.blk_last[top];
    if (last < 0) {
        p.blk_first[top] = (u64)stmt_id;
    } else {
        p.ast.stmt_next[last] = (u64)stmt_id;
    }
    p.blk_last[top] = (u64)stmt_id;
}

void p_blk_attach(struct Parser* p, int kind, int owner, int first) {
    if (kind == 1) {
        p.ast.fn_body_first[owner] = (u64)first;
        return;
    }
    if (kind == 2) {
        p.ast.stmt_b[owner] = (u64)first;
        return;
    }
    if (kind == 3) {
        p.ast.stmt_c[owner] = (u64)first;
        return;
    }
    if (kind == 4) {
        p.ast.stmt_b[owner] = (u64)first;
        return;
    }
    if (kind == 6) {
        p.ast.stmt_d[owner] = (u64)first;
        return;
    }
    if (kind == 7) {
        p.ast.stmt_b[owner] = (u64)first;
        return;
    }
    if (kind == 8) {
        p.ast.stmt_b[owner] = (u64)first;
        return;
    }
    if (kind == 9) {
        p.ast.stmt_c[owner] = (u64)first;
        return;
    }
    p.ast.stmt_a[owner] = (u64)first;
}

void p_parse_if_head(struct Parser* p, int outer_if) {
    let tok = p.pos;
    p.pos = p.pos + 1;
    if (p_expect(p, 41, "expected '(' after 'if'") == false) {
        return;
    }
    let cond = p_parse_expr(p);
    if (p.had_error != 0) {
        return;
    }
    if (p_expect(p, 42, "expected ')' after if condition") == false) {
        return;
    }
    if (p_expect(p, 43, "expected '{' after if condition") == false) {
        return;
    }
    let sid = ast_new_stmt(p.ast, 4, cond, -1, -1, 0, tok);
    if (outer_if >= 0) {
        p.ast.stmt_c[outer_if] = (u64)sid;
    } else {
        p_blk_append(p, sid);
    }
    p_blk_push(p, 2, sid);
}

void p_close_block(struct Parser* p) {
    let close_tok = p.pos;
    p.pos = p.pos + 1;
    p.blk_len = p.blk_len - 1;
    let kind = (int)p.blk_kind[p.blk_len];
    let owner = (int)p.blk_owner[p.blk_len];
    let first = (int)p.blk_first[p.blk_len];
    if (kind == 1) {
        p.ast.fn_close_tok[owner] = (u64)close_tok;
    }
    p_blk_attach(p, kind, owner, first);
    if (kind == 8 && p_kind(p) == 16) {
        p.pos = p.pos + 1;
        if (p_expect(p, 43, "expected '{' after 'else'") == false) { return; }
        p_blk_push(p, 9, owner);
        return;
    }
    if (kind != 2) {
        return;
    }
    if (p_kind(p) != 16) {
        return;
    }
    p.pos = p.pos + 1;
    if (p_kind(p) == 15) {
        p_parse_if_head(p, owner);
        return;
    }
    if (p_expect(p, 43, "expected '{' or 'if' after 'else'") == false) {
        return;
    }
    p_blk_push(p, 3, owner);
}

void p_parse_let(struct Parser* p) {
    p.pos = p.pos + 1;
    if (p_kind(p) != 0) {
        p_error(p, "expected variable name after 'let'");
        return;
    }
    let ntok = p.pos;
    p.pos = p.pos + 1;
    if (p_expect(p, 26, "expected '=' in let declaration") == false) {
        return;
    }
    let init = p_parse_expr(p);
    if (p.had_error != 0) {
        return;
    }
    if (p_expect(p, 39, "expected ';' after let declaration") == false) {
        return;
    }
    p_blk_append(p, ast_new_stmt(p.ast, 1, init, -1, 0, 0, ntok));
}

void p_parse_local_struct(struct Parser* p) {
    let ty = p_parse_type(p);
    if (p.had_error != 0) {
        return;
    }
    if (p_kind(p) != 0) {
        p_error(p, "expected variable name after struct type");
        return;
    }
    let ntok = p.pos;
    p.pos = p.pos + 1;
    if (p_expect(p, 39, "expected ';' after struct declaration") == false) {
        return;
    }
    p_blk_append(p, ast_new_stmt(p.ast, 2, ty, -1, 0, 0, ntok));
}

void p_parse_while_head(struct Parser* p) {
    let tok = p.pos;
    p.pos = p.pos + 1;
    if (p_expect(p, 41, "expected '(' after 'while'") == false) {
        return;
    }
    let cond = p_parse_expr(p);
    if (p.had_error != 0) {
        return;
    }
    if (p_expect(p, 42, "expected ')' after while condition") == false) {
        return;
    }
    if (p_expect(p, 43, "expected '{' after while condition") == false) {
        return;
    }
    let sid = ast_new_stmt(p.ast, 5, cond, -1, 0, 0, tok);
    p_blk_append(p, sid);
    p_blk_push(p, 4, sid);
}

void p_parse_return(struct Parser* p) {
    let tok = p.pos;
    p.pos = p.pos + 1;
    if (p_kind(p) == 39) {
        p.pos = p.pos + 1;
        p_blk_append(p, ast_new_stmt(p.ast, 6, -1, 0, 0, 0, tok));
        return;
    }
    let expr = p_parse_expr(p);
    if (p.had_error != 0) {
        return;
    }
    if (p_expect(p, 39, "expected ';' after return value") == false) {
        return;
    }
    p_blk_append(p, ast_new_stmt(p.ast, 6, expr, 0, 0, 0, tok));
}

int p_compound_op(int k) {
    if (k == 54) { return 22; }
    if (k == 55) { return 23; }
    if (k == 56) { return 24; }
    if (k == 57) { return 25; }
    if (k == 59) { return 50; }
    if (k == 60) { return 33; }
    if (k == 61) { return 34; }
    if (k == 62) { return 35; }
    if (k == 63) { return 37; }
    if (k == 64) { return 38; }
    return 0;
}

void p_parse_expr_or_assign(struct Parser* p) {
    let tok = p.pos;
    let lhs = p_parse_expr(p);
    if (p.had_error != 0) {
        return;
    }
    let cop = p_compound_op(p_kind(p));
    if (cop != 0) {
        let otok = p.pos;
        p.pos = p.pos + 1;
        let rhs = p_parse_expr(p);
        if (p.had_error != 0) { return; }
        if (p_expect(p, 39, "expected ';' after compound assignment") == false) { return; }
        let combined = ast_new_expr(p.ast, 8, cop, lhs, rhs, otok);
        p_blk_append(p, ast_new_stmt(p.ast, 3, lhs, combined, 0, 0, tok));
        return;
    }
    if (p_kind(p) == 26) {
        p.pos = p.pos + 1;
        let rhs = p_parse_expr(p);
        if (p.had_error != 0) {
            return;
        }
        if (p_expect(p, 39, "expected ';' after assignment") == false) {
            return;
        }
        p_blk_append(p, ast_new_stmt(p.ast, 3, lhs, rhs, 0, 0, tok));
        return;
    }
    if (p_expect(p, 39, "expected ';' after expression") == false) {
        return;
    }
    p_blk_append(p, ast_new_stmt(p.ast, 7, lhs, 0, 0, 0, tok));
}

int p_parse_for_clause(struct Parser* p, int end_tok) {
    if (p_kind(p) == end_tok) {
        p.pos = p.pos + 1;
        return -1;
    }
    if (p_kind(p) == 19) {
        p.pos = p.pos + 1;
        let ntok = p.pos;
        p.pos = p.pos + 1;
        if (p_expect(p, 26, "expected '=' in for init") == false) { return -1; }
        let init = p_parse_expr(p);
        if (p.had_error != 0) { return -1; }
        if (p_expect(p, end_tok, "expected ';' after for init") == false) { return -1; }
        return ast_new_stmt(p.ast, 1, init, -1, 0, 0, ntok);
    }
    let tok = p.pos;
    let lhs = p_parse_expr(p);
    if (p.had_error != 0) { return -1; }
    let cop = p_compound_op(p_kind(p));
    if (cop != 0) {
        let otok = p.pos;
        p.pos = p.pos + 1;
        let rhs = p_parse_expr(p);
        if (p.had_error != 0) { return -1; }
        if (p_expect(p, end_tok, "expected separator in for") == false) { return -1; }
        let comb = ast_new_expr(p.ast, 8, cop, lhs, rhs, otok);
        return ast_new_stmt(p.ast, 3, lhs, comb, 0, 0, tok);
    }
    if (p_kind(p) == 26) {
        p.pos = p.pos + 1;
        let rhs = p_parse_expr(p);
        if (p.had_error != 0) { return -1; }
        if (p_expect(p, end_tok, "expected separator in for") == false) { return -1; }
        return ast_new_stmt(p.ast, 3, lhs, rhs, 0, 0, tok);
    }
    if (p_expect(p, end_tok, "expected separator in for") == false) { return -1; }
    return ast_new_stmt(p.ast, 7, lhs, 0, 0, 0, tok);
}

void p_parse_for_range(struct Parser* p, int tok, int has_paren) {
    if (p_kind(p) == 19) { p.pos += 1; }
    let vtok = p.pos;
    p.pos += 2;
    let start_e = p_parse_expr(p);
    if (p.had_error != 0) { return; }
    if (p_expect(p, 65, "expected '..' in range for") == false) { return; }
    let bound_e = p_parse_expr(p);
    if (p.had_error != 0) { return; }
    if (has_paren != 0 && p_expect(p, 42, "expected ')' after for range") == false) { return; }
    if (p_expect(p, 43, "expected '{' after for range") == false) { return; }
    let re = ast_new_expr(p.ast, 15, start_e, bound_e, 0, vtok);
    let sid = ast_new_stmt(p.ast, 14, re, -1, -1, 0, tok);
    p_blk_append(p, sid);
    p_blk_push(p, 8, sid);
}

void p_parse_for_head(struct Parser* p) {
    let tok = p.pos;
    p.pos = p.pos + 1;
    let has_paren = 0;
    if (p_kind(p) == 41) { has_paren = 1; p.pos += 1; }
    let v_at = p.pos;
    if (p_kind(p) == 19) { v_at += 1; }
    if (p_kind_at(p, v_at) == 0 && p_kind_at(p, v_at + 1) == 0 && p_tok_is(p, v_at + 1, "in")) {
        p_parse_for_range(p, tok, has_paren);
        return;
    }
    if (has_paren == 0) { p_error(p, "expected '(' after 'for'"); return; }
    let init_s = p_parse_for_clause(p, 39);
    if (p.had_error != 0) { return; }
    let cond_e = -1;
    if (p_kind(p) != 39) {
        cond_e = p_parse_expr(p);
        if (p.had_error != 0) { return; }
    }
    if (p_expect(p, 39, "expected ';' after for condition") == false) { return; }
    let step_s = p_parse_for_clause(p, 42);
    if (p.had_error != 0) { return; }
    if (p_expect(p, 43, "expected '{' after for header") == false) { return; }
    let sid = ast_new_stmt(p.ast, 11, init_s, cond_e, step_s, -1, tok);
    p_blk_append(p, sid);
    p_blk_push(p, 6, sid);
}

void p_parse_switch_head(struct Parser* p) {
    let tok = p.pos;
    p.pos = p.pos + 1;
    if (p_expect(p, 41, "expected '(' after 'switch'") == false) { return; }
    let expr = p_parse_expr(p);
    if (p.had_error != 0) { return; }
    if (p_expect(p, 42, "expected ')' after switch expr") == false) { return; }
    if (p_expect(p, 43, "expected '{' after switch expr") == false) { return; }
    let sid = ast_new_stmt(p.ast, 12, expr, -1, -1, 0, tok);
    p_blk_append(p, sid);
    p_blk_push(p, 7, sid);
}

bool p_try_kw_stmt(struct Parser* p) {
    if (p_tok_is(p, p.pos, "break")) {
        let btok = p.pos;
        p.pos = p.pos + 1;
        if (p_expect(p, 39, "expected ';' after break")) {
            p_blk_append(p, ast_new_stmt(p.ast, 9, 0, 0, 0, 0, btok));
        }
        return true;
    }
    if (p_tok_is(p, p.pos, "continue")) {
        let ctok = p.pos;
        p.pos = p.pos + 1;
        if (p_expect(p, 39, "expected ';' after continue")) {
            p_blk_append(p, ast_new_stmt(p.ast, 10, 0, 0, 0, 0, ctok));
        }
        return true;
    }
    if (p_tok_is(p, p.pos, "for")) {
        p_parse_for_head(p);
        return true;
    }
    if (p_tok_is(p, p.pos, "switch") || p_tok_is(p, p.pos, "match")) {
        p_parse_switch_head(p);
        return true;
    }
    if (p_tok_is(p, p.pos, "case")) {
        let ctok = p.pos;
        p.pos = p.pos + 1;
        let val = p_parse_expr(p);
        if (p.had_error != 0) { return true; }
        if (p_expect(p, 58, "expected ':' after case value")) {
            p_blk_append(p, ast_new_stmt(p.ast, 13, val, 0, -1, 0, ctok));
        }
        return true;
    }
    if (p_tok_is(p, p.pos, "default") || p_tok_is(p, p.pos, "_")) {
        let dtok = p.pos;
        p.pos = p.pos + 1;
        if (p_expect(p, 58, "expected ':' after default")) {
            p_blk_append(p, ast_new_stmt(p.ast, 13, -1, 1, -1, 0, dtok));
        }
        return true;
    }
    return false;
}

void p_parse_one_stmt(struct Parser* p) {
    let k = p_kind(p);
    if (k == 44) {
        p_close_block(p);
        return;
    }
    if (k == 19) {
        p_parse_let(p);
        return;
    }
    if (k == 13) {
        p_parse_local_struct(p);
        return;
    }
    if (k == 15) {
        p_parse_if_head(p, -1);
        return;
    }
    if (k == 17) {
        p_parse_while_head(p);
        return;
    }
    if (k == 18) {
        p_parse_return(p);
        return;
    }
    if (k == 0) {
        if (p_try_kw_stmt(p)) {
            return;
        }
    }
    if (k == 43) {
        let tok = p.pos;
        p.pos = p.pos + 1;
        let sid = ast_new_stmt(p.ast, 8, -1, 0, 0, 0, tok);
        p_blk_append(p, sid);
        p_blk_push(p, 5, sid);
        return;
    }
    p_parse_expr_or_assign(p);
}

void p_parse_fn_body(struct Parser* p, int fn_id) {
    let open_tok = p.pos;
    if (p_expect(p, 43, "expected '{' to start function body") == false) {
        return;
    }
    p.ast.fn_open_tok[fn_id] = (u64)open_tok;
    p_blk_push(p, 1, fn_id);
    let steps = 0;
    while (steps < limit_tokens()) {
        steps = steps + 1;
        if (p.blk_len == 0) {
            return;
        }
        if (p.had_error != 0) {
            p.blk_len = 0;
            return;
        }
        if (p_kind(p) == 48) {
            p_error(p, "unexpected eof inside block");
            p.blk_len = 0;
            return;
        }
        p_parse_one_stmt(p);
    }
    fail_steps("parse body", limit_tokens());
}
