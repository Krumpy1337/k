struct Tokens {
    u64* kind;
    u64* start;
    u64* end;
    u64* value;
    u64* file;
    int len;
    int cap;
}

void tokens_init(struct Tokens* tokens, struct Arena* arena) {
    tokens.cap = limit_tokens();
    tokens.len = 0;
    tokens.kind = arena_words(arena, tokens.cap);
    tokens.start = arena_words(arena, tokens.cap);
    tokens.end = arena_words(arena, tokens.cap);
    tokens.value = arena_words(arena, tokens.cap);
    tokens.file = arena_words(arena, tokens.cap);
}

void token_push(struct Tokens* tokens, int kind, int start, int end, int value, int file) {
    if (tokens.len >= tokens.cap) {
        fail_capacity("tokens", tokens.cap);
    }
    let id = tokens.len;
    tokens.kind[id] = (u64)kind;
    tokens.start[id] = (u64)start;
    tokens.end[id] = (u64)end;
    tokens.value[id] = (u64)value;
    tokens.file[id] = (u64)file;
    tokens.len = id + 1;
}

int token_open(struct Tokens* tokens, int kind, int start, int file) {
    token_push(tokens, kind, start, start, 0, file);
    return tokens.len - 1;
}

bool token_closed(struct Tokens* tokens, int id) {
    return (int)tokens.end[id] > (int)tokens.start[id];
}

void token_fail(struct Tokens* tokens, int id, int code, int byte, int end) {
    tokens.kind[id] = (u64)49;
    tokens.value[id] = (u64)(code * 256 + byte);
    tokens.end[id] = (u64)end;
}

int byte_at(u8* source, int len, int at) {
    if (at >= len) {
        return -1;
    }
    return (int)source[at];
}

bool in_range(int value, int low, int high) {
    if (value < low) {
        return false;
    }
    return value <= high;
}

bool is_ident_start(int value) {
    if (in_range(value, 97, 122)) {
        return true;
    }
    if (in_range(value, 65, 90)) {
        return true;
    }
    return value == 95;
}

bool is_ident_continue(int value) {
    if (is_ident_start(value)) {
        return true;
    }
    return in_range(value, 48, 57);
}

bool is_space(int value) {
    if (value == 32) {
        return true;
    }
    if (value == 9) {
        return true;
    }
    if (value == 13) {
        return true;
    }
    return value == 10;
}

bool is_printable(int value) {
    return in_range(value, 32, 126);
}

bool at_trivia(u8* source, int len, int at) {
    if (is_space(byte_at(source, len, at))) {
        return true;
    }
    if (byte_at(source, len, at) != 47) {
        return false;
    }
    return byte_at(source, len, at + 1) == 47;
}

int comment_end(u8* source, int len, int at, int fuel) {
    let pos = at;
    let steps = 0;
    while (steps < fuel) {
        steps = steps + 1;
        if (pos >= len) {
            return pos;
        }
        if ((int)source[pos] == 10) {
            return pos;
        }
        pos = pos + 1;
    }
    fail_steps("lexer comment", fuel);
    return pos;
}

int skip_trivia(u8* source, int len, int at, int fuel) {
    let pos = at;
    let steps = 0;
    while (steps < fuel) {
        steps = steps + 1;
        if (at_trivia(source, len, pos) == false) {
            return pos;
        }
        if (is_space((int)source[pos])) {
            pos = pos + 1;
        } else {
            pos = comment_end(source, len, pos, len + 1);
        }
    }
    fail_steps("lexer trivia", fuel);
    return pos;
}

bool is_hex_digit(int v) {
    if (in_range(v, 48, 57)) { return true; }
    if (in_range(v, 65, 70)) { return true; }
    if (in_range(v, 97, 102)) { return true; }
    return v == 95;
}

bool is_num_digit(int v, int base) {
    if (v == 95) { return true; }
    if (base == 16) { return is_hex_digit(v); }
    if (base == 2) { return in_range(v, 48, 49); }
    return in_range(v, 48, 57);
}

int scan_number(u8* source, int len, int at, int fuel) {
    let base = 10;
    let pos = at + 1;
    if ((int)source[at] == 48) {
        let nx = byte_at(source, len, at + 1);
        if (nx == 120) { base = 16; pos = at + 2; }
        if (nx == 88) { base = 16; pos = at + 2; }
        if (nx == 98) { base = 2; pos = at + 2; }
        if (nx == 66) { base = 2; pos = at + 2; }
    }
    let steps = 0;
    while (steps < fuel) {
        steps = steps + 1;
        if (is_num_digit(byte_at(source, len, pos), base) == false) {
            return pos;
        }
        pos = pos + 1;
    }
    fail_steps("lexer number", fuel);
    return pos;
}

bool word_byte(int value, bool digits) {
    if (digits) {
        return in_range(value, 48, 57);
    }
    return is_ident_continue(value);
}

int scan_word(u8* source, int len, int at, bool digits, int fuel) {
    let pos = at;
    let steps = 0;
    while (steps < fuel) {
        steps = steps + 1;
        if (word_byte(byte_at(source, len, pos), digits) == false) {
            return pos;
        }
        pos = pos + 1;
    }
    fail_steps("lexer word", fuel);
    return pos;
}

bool word_is(u8* source, int start, int count, char* word) {
    return bytes_equal_text(source, start, count, word, count + 1);
}

int keyword_type(u8* source, int start, int count) {
    if (word_is(source, start, count, "int")) { return 4; }
    if (word_is(source, start, count, "char")) { return 5; }
    if (word_is(source, start, count, "u8")) { return 6; }
    if (word_is(source, start, count, "u16")) { return 7; }
    if (word_is(source, start, count, "u32")) { return 8; }
    if (word_is(source, start, count, "u64")) { return 9; }
    if (word_is(source, start, count, "i32")) { return 10; }
    if (word_is(source, start, count, "i64")) { return 11; }
    if (word_is(source, start, count, "bool")) { return 12; }
    return 0;
}

int keyword_kind(u8* source, int start, int count) {
    if (word_is(source, start, count, "struct")) { return 13; }
    if (word_is(source, start, count, "extern")) { return 14; }
    if (word_is(source, start, count, "if")) { return 15; }
    if (word_is(source, start, count, "else")) { return 16; }
    if (word_is(source, start, count, "while")) { return 17; }
    if (word_is(source, start, count, "return")) { return 18; }
    if (word_is(source, start, count, "let")) { return 19; }
    if (word_is(source, start, count, "true")) { return 20; }
    if (word_is(source, start, count, "false")) { return 21; }
    return keyword_type(source, start, count);
}

int punct_arith(int value, int next) {
    if (value == 43) {
        if (next == 61) { return 54; }
        return 22;
    }
    if (value == 45) {
        if (next == 61) { return 55; }
        return 23;
    }
    if (value == 42) {
        if (next == 61) { return 56; }
        return 24;
    }
    if (value == 47) {
        if (next == 61) { return 57; }
        return 25;
    }
    if (value == 37) {
        if (next == 61) { return 59; }
        return 50;
    }
    if (value == 94) {
        if (next == 61) { return 62; }
        return 35;
    }
    return -1;
}

int punct_logic(int value, int next) {
    if (value == 61) {
        if (next == 61) { return 27; }
        return 26;
    }
    if (value == 33) {
        if (next == 61) { return 28; }
        return 51;
    }
    if (value == 38) {
        if (next == 38) { return 52; }
        if (next == 61) { return 60; }
        return 33;
    }
    if (value == 124) {
        if (next == 124) { return 53; }
        if (next == 61) { return 61; }
        return 34;
    }
    return -1;
}

int punct_angle(int value, int next, int third) {
    if (value == 60) {
        if (next == 61) { return 30; }
        if (next != 60) { return 29; }
        if (third == 61) { return 63; }
        return 37;
    }
    if (value == 62) {
        if (next == 61) { return 32; }
        if (next != 62) { return 31; }
        if (third == 61) { return 64; }
        return 38;
    }
    return -1;
}

int punct_pair(int value, int next, int third) {
    let kind = punct_arith(value, next);
    if (kind < 0) {
        kind = punct_logic(value, next);
    }
    if (kind < 0) {
        kind = punct_angle(value, next, third);
    }
    return kind;
}

int punct_single(int value) {
    if (value == 126) { return 36; }
    if (value == 59) { return 39; }
    if (value == 44) { return 40; }
    if (value == 40) { return 41; }
    if (value == 41) { return 42; }
    if (value == 123) { return 43; }
    if (value == 125) { return 44; }
    if (value == 91) { return 45; }
    if (value == 93) { return 46; }
    if (value == 46) { return 47; }
    if (value == 58) { return 58; }
    return -1;
}

int punct_width(int kind) {
    if (kind == 27) { return 2; }
    if (kind == 28) { return 2; }
    if (kind == 30) { return 2; }
    if (kind == 32) { return 2; }
    if (kind == 37) { return 2; }
    if (kind == 38) { return 2; }
    if (kind == 52) { return 2; }
    if (kind == 53) { return 2; }
    if (kind == 63) { return 3; }
    if (kind == 64) { return 3; }
    if (kind >= 54) {
        if (kind <= 57) { return 2; }
    }
    if (kind >= 59) {
        if (kind <= 62) { return 2; }
    }
    return 1;
}

int lex_punct(struct Tokens* tokens, u8* source, int len, int at, int file) {
    let value = (int)source[at];
    if (value == 46 && byte_at(source, len, at + 1) == 46) {
        token_push(tokens, 65, at, at + 2, 0, file);
        return at + 2;
    }
    let kind = punct_single(value);
    if (kind < 0) {
        kind = punct_pair(value, byte_at(source, len, at + 1), byte_at(source, len, at + 2));
    }
    if (kind < 0) {
        token_push(tokens, 49, at, at + 1, 8 * 256 + value, file);
        return at + 1;
    }
    let end = at + punct_width(kind);
    token_push(tokens, kind, at, end, 0, file);
    return end;
}

int escape_value(int value, int quote) {
    if (value == 110) { return 10; }
    if (value == 114) { return 13; }
    if (value == 116) { return 9; }
    if (value == 92) { return 92; }
    if (value == quote) { return quote; }
    return -1;
}

int char_escape(struct Tokens* tokens, int id, u8* source, int len, int at) {
    let value = byte_at(source, len, at);
    if (value < 0) {
        token_fail(tokens, id, 2, 0, at);
        return at;
    }
    let decoded = escape_value(value, 39);
    if (decoded < 0) {
        token_fail(tokens, id, 1, value, at + 1);
        return at + 1;
    }
    tokens.value[id] = (u64)decoded;
    return at + 1;
}

int char_body(struct Tokens* tokens, int id, u8* source, int len, int at) {
    let value = byte_at(source, len, at);
    if (value < 0) {
        token_fail(tokens, id, 2, 0, at);
        return at;
    }
    if (value == 92) {
        return char_escape(tokens, id, source, len, at + 1);
    }
    if (is_printable(value)) {
        tokens.value[id] = (u64)value;
        return at + 1;
    }
    token_fail(tokens, id, 3, value, at + 1);
    return at + 1;
}

int lex_char(struct Tokens* tokens, u8* source, int len, int at, int file) {
    let id = token_open(tokens, 2, at, file);
    let pos = char_body(tokens, id, source, len, at + 1);
    if (token_closed(tokens, id)) {
        return pos;
    }
    let close = byte_at(source, len, pos);
    if (close < 0) {
        token_fail(tokens, id, 4, 0, pos);
        return pos;
    }
    if (close != 39) {
        token_fail(tokens, id, 4, 0, pos + 1);
        return pos + 1;
    }
    tokens.end[id] = (u64)(pos + 1);
    return pos + 1;
}

int string_escape(struct Tokens* tokens, int id, u8* source, int len, int at) {
    let value = byte_at(source, len, at);
    if (value < 0) {
        token_fail(tokens, id, 6, 0, at);
        return at;
    }
    if (escape_value(value, 34) < 0) {
        token_fail(tokens, id, 5, value, at + 1);
    }
    return at + 1;
}

int string_step(struct Tokens* tokens, int id, u8* source, int len, int at) {
    let value = byte_at(source, len, at);
    if (value < 0) {
        token_fail(tokens, id, 6, 0, at);
        return at;
    }
    if (value == 34) {
        tokens.end[id] = (u64)(at + 1);
        return at + 1;
    }
    if (value == 92) {
        return string_escape(tokens, id, source, len, at + 1);
    }
    if (is_printable(value)) {
        return at + 1;
    }
    token_fail(tokens, id, 7, value, at + 1);
    return at + 1;
}

int lex_string(struct Tokens* tokens, int id, u8* source, int len, int at, int fuel) {
    let pos = at;
    let steps = 0;
    while (steps < fuel) {
        steps = steps + 1;
        if (token_closed(tokens, id)) {
            return pos;
        }
        pos = string_step(tokens, id, source, len, pos);
    }
    fail_steps("lexer string", fuel);
    return pos;
}

int lex_next(struct Tokens* tokens, u8* source, int len, int pos, int file) {
    let at = skip_trivia(source, len, pos, len + 1);
    let value = byte_at(source, len, at);
    if (value < 0) {
        token_push(tokens, 48, at, at, 0, file);
        return len + 1;
    }
    if (is_ident_start(value)) {
        let word_end = scan_word(source, len, at + 1, false, len + 1);
        let kind = keyword_kind(source, at, word_end - at);
        token_push(tokens, kind, at, word_end, 0, file);
        return word_end;
    }
    if (in_range(value, 48, 57)) {
        let number_end = scan_number(source, len, at, len + 1);
        token_push(tokens, 1, at, number_end, 0, file);
        return number_end;
    }
    if (value == 39) {
        return lex_char(tokens, source, len, at, file);
    }
    if (value == 34) {
        let id = token_open(tokens, 3, at, file);
        return lex_string(tokens, id, source, len, at + 1, len + 1);
    }
    return lex_punct(tokens, source, len, at, file);
}

int lex_source(struct Tokens* tokens, u8* source, int len, int file, int fuel) {
    let pos = 0;
    let steps = 0;
    while (steps < fuel) {
        steps = steps + 1;
        if (pos > len) {
            return tokens.len;
        }
        pos = lex_next(tokens, source, len, pos, file);
    }
    fail_steps("lexer", fuel);
    return tokens.len;
}

int lex_file(struct Tokens* tokens, struct Files* files, int file) {
    let len = file_length(files, file);
    return lex_source(tokens, file_source(files, file), len, file, len + 2);
}
