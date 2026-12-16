void p_parse_struct_fields(struct Parser* p, int sid) {
    let ast = p.ast;
    let first_field = ast.field_len;
    let count = 0;
    let steps = 0;
    while (steps < limit_fields()) {
        steps = steps + 1;
        if (p_kind(p) == 44) {
            p.pos = p.pos + 1;
            ast.struct_field_start[sid] = (u64)first_field;
            ast.struct_field_len[sid] = (u64)count;
            ast.struct_defined[sid] = (u64)1;
            return;
        }
        let fty = p_parse_type(p);
        if (p.had_error != 0) {
            return;
        }
        if (p_kind(p) != 0) {
            p_error(p, "expected field name");
            return;
        }
        let ftok = p.pos;
        p.pos = p.pos + 1;
        if (p_expect(p, 39, "expected ';' after struct field") == false) {
            return;
        }
        if (ast.field_len >= limit_fields()) {
            fail_capacity("fields", limit_fields());
        }
        let fid = ast.field_len;
        ast.field_file[fid] = p.tokens.file[ftok];
        ast.field_start[fid] = p.tokens.start[ftok];
        ast.field_end[fid] = p.tokens.end[ftok];
        ast.field_type[fid] = (u64)fty;
        ast.field_offset[fid] = (u64)0;
        ast.field_len = fid + 1;
        count = count + 1;
    }
    fail_steps("struct fields", limit_fields());
}

void p_parse_struct_decl(struct Parser* p) {
    p.pos = p.pos + 1;
    if (p_kind(p) != 0) {
        p_error(p, "expected struct name");
        return;
    }
    let sid = p_intern_struct(p, p.pos);
    p.pos = p.pos + 1;
    if (p_expect(p, 43, "expected '{' after struct name") == false) {
        return;
    }
    p_parse_struct_fields(p, sid);
}

int p_parse_params(struct Parser* p) {
    let ast = p.ast;
    let count = 0;
    let steps = 0;
    while (steps < limit_params()) {
        steps = steps + 1;
        if (p_kind(p) == 42) {
            p.pos = p.pos + 1;
            return count;
        }
        if (count > 0) {
            if (p_expect(p, 40, "expected ',' between parameters") == false) {
                return count;
            }
        }
        let pty = p_parse_type(p);
        if (p.had_error != 0) {
            return count;
        }
        if (p_kind(p) != 0) {
            p_error(p, "expected parameter name");
            return count;
        }
        let ptok = p.pos;
        p.pos = p.pos + 1;
        if (ast.param_len >= limit_params()) {
            fail_capacity("params", limit_params());
        }
        let pid = ast.param_len;
        ast.param_file[pid] = p.tokens.file[ptok];
        ast.param_start[pid] = p.tokens.start[ptok];
        ast.param_end[pid] = p.tokens.end[ptok];
        ast.param_type[pid] = (u64)pty;
        ast.param_local[pid] = (u64)0;
        ast.param_len = pid + 1;
        count = count + 1;
    }
    fail_steps("parse params", limit_params());
    return count;
}

void p_parse_fn_decl(struct Parser* p, int is_extern) {
    let ret = p_parse_type(p);
    if (p.had_error != 0) {
        return;
    }
    if (p_kind(p) != 0) {
        p_error(p, "expected function name");
        return;
    }
    let ntok = p.pos;
    p.pos = p.pos + 1;
    if (p_expect(p, 41, "expected '(' after function name") == false) {
        return;
    }
    let ast = p.ast;
    let pstart = ast.param_len;
    let pcount = p_parse_params(p);
    if (p.had_error != 0) {
        return;
    }
    if (ast.fn_len >= limit_functions()) {
        fail_capacity("functions", limit_functions());
    }
    let fid = ast.fn_len;
    ast.fn_file[fid] = p.tokens.file[ntok];
    ast.fn_start[fid] = p.tokens.start[ntok];
    ast.fn_end[fid] = p.tokens.end[ntok];
    ast.fn_ret[fid] = (u64)ret;
    ast.fn_param_start[fid] = (u64)pstart;
    ast.fn_param_len[fid] = (u64)pcount;
    ast.fn_is_extern[fid] = (u64)is_extern;
    ast.fn_body_first[fid] = (u64)0 - (u64)1;
    ast.fn_local_start[fid] = (u64)0;
    ast.fn_local_len[fid] = (u64)0;
    ast.fn_frame_size[fid] = (u64)0;
    ast.fn_open_tok[fid] = (u64)0;
    ast.fn_close_tok[fid] = (u64)0;
    ast.fn_len = fid + 1;
    if (is_extern != 0) {
        let ok = p_expect(p, 39, "expected ';' after extern declaration");
        if (ok == false) {
            return;
        }
        return;
    }
    p_parse_fn_body(p, fid);
}

void p_parse_all(struct Parser* p) {
    let steps = 0;
    while (steps < limit_tokens()) {
        steps = steps + 1;
        if (p.had_error != 0) {
            return;
        }
        let k = p_kind(p);
        if (k == 48) {
            return;
        }
        if (k == 13) {
            p_parse_struct_decl(p);
        } else {
            if (k == 14) {
                p.pos = p.pos + 1;
                p_parse_fn_decl(p, 1);
            } else {
                p_parse_fn_decl(p, 0);
            }
        }
    }
    fail_steps("parse program", limit_tokens());
}
