extern int k_rt_reserve(int bytes);
extern int k_rt_argc();
extern int k_rt_argv(int index, int buf, int cap);
extern int k_rt_read_file(int path, int path_len, int buf, int cap);
extern int k_rt_write_file(int path, int path_len, int buf, int len);
extern int k_rt_write(int fd, int buf, int len);
extern void k_rt_exit(int code);

static u8 kc_in_path[256];
static u8 kc_out_path[256];
static u8 kc_src[65536];
static int kc_slen;
static u8 kc_out[131072];
static int kc_olen;
static int kc_pos;
static int kc_depth;
static int kc_in_parens;
static int kc_after_for;
static int kc_in_struct;

static u8 kc_mnames[1024];
static int kc_mnlen[32];
static u8 kc_mvals[2048];
static int kc_mvlen[32];
static int kc_mcnt;

static u8 kc_tok[128];
static int kc_tlen;

void kc_log(char* s) {
    let i = 0;
    let steps = 0;
    while (steps < limit_kc_str()) {
        steps = steps + 1;
        if ((int)s[i] == 0) { let _w = k_rt_write(2, (int)s, i); return; }
        i = i + 1;
    }
    k_rt_exit(1);
}

void kc_emit(u8 c) {
    if (kc_olen < 131000) { kc_out[kc_olen] = c; kc_olen = kc_olen + 1; }
}

void kc_emit_str(char* s) {
    let i = 0;
    let steps = 0;
    while (steps < limit_kc_str()) {
        steps = steps + 1;
        if ((int)s[i] == 0) { return; }
        kc_emit((u8)s[i]);
        i = i + 1;
    }
    k_rt_exit(1);
}

void kc_emit_buf(u8* b, int n) {
    let i = 0;
    let steps = 0;
    while (steps < limit_kc_str()) {
        steps = steps + 1;
        if (i >= n) { return; }
        kc_emit(b[i]);
        i = i + 1;
    }
    k_rt_exit(1);
}

bool kc_is_alpha(int c) {
    if (c >= 65 && c <= 90) { return true; }
    if (c >= 97 && c <= 122) { return true; }
    return c == 95;
}

bool kc_is_alnum(int c) {
    if (kc_is_alpha(c)) { return true; }
    return c >= 48 && c <= 57;
}

bool kc_tok_eq(char* s) {
    let i = 0;
    let steps = 0;
    while (steps < limit_kc_tok()) {
        steps = steps + 1;
        if ((int)s[i] == 0) { return i == kc_tlen; }
        if (i >= kc_tlen || kc_tok[i] != (u8)s[i]) { return false; }
        i = i + 1;
    }
    k_rt_exit(1);
    return false;
}

void kc_read_ident() {
    kc_tlen = 0;
    let steps = 0;
    while (steps < limit_kc_tok()) {
        steps = steps + 1;
        if (kc_pos >= kc_slen || !kc_is_alnum((int)kc_src[kc_pos])) { return; }
        if (kc_tlen < 120) { kc_tok[kc_tlen] = kc_src[kc_pos]; kc_tlen = kc_tlen + 1; }
        kc_pos = kc_pos + 1;
    }
    k_rt_exit(1);
}

void kc_skip_ws_inline() {
    let steps = 0;
    while (steps < limit_kc_tok()) {
        steps = steps + 1;
        if (kc_pos >= kc_slen) { return; }
        let c = (int)kc_src[kc_pos];
        if (c != 32 && c != 9) { return; }
        kc_pos = kc_pos + 1;
    }
    k_rt_exit(1);
}

void kc_skip_to_eol() {
    let steps = 0;
    while (steps < limit_kc_str()) {
        steps = steps + 1;
        if (kc_pos >= kc_slen) { return; }
        let c = (int)kc_src[kc_pos];
        kc_pos = kc_pos + 1;
        if (c == 10) { return; }
    }
    k_rt_exit(1);
}

void kc_copy_mac_name(int idx, int n) {
    let i = 0;
    let steps = 0;
    while (steps < limit_kc_mac()) {
        steps = steps + 1;
        if (i >= n) { kc_mnlen[idx] = n; return; }
        kc_mnames[idx * 32 + i] = kc_tok[i];
        i = i + 1;
    }
    k_rt_exit(1);
}

void kc_read_mac_val(int idx) {
    let vlen = 0;
    let steps = 0;
    while (steps < limit_kc_mval()) {
        steps = steps + 1;
        if (kc_pos >= kc_slen) { kc_mvlen[idx] = vlen; return; }
        let c = (int)kc_src[kc_pos];
        kc_pos = kc_pos + 1;
        if (c == 10) { kc_mvlen[idx] = vlen; return; }
        if (c != 13 && vlen < 63) { kc_mvals[idx * 64 + vlen] = (u8)c; vlen = vlen + 1; kc_mvlen[idx] = vlen; }
    }
    kc_skip_to_eol();
}

void kc_parse_define() {
    kc_skip_ws_inline();
    kc_read_ident();
    if (kc_tlen == 0 || kc_mcnt >= 32) { kc_skip_to_eol(); return; }
    let idx = kc_mcnt;
    let n = kc_tlen;
    if (n > 31) { n = 31; }
    kc_copy_mac_name(idx, n);
    kc_skip_ws_inline();
    kc_read_mac_val(idx);
    kc_mcnt = kc_mcnt + 1;
}

void kc_handle_preproc() {
    kc_pos = kc_pos + 1;
    kc_skip_ws_inline();
    kc_read_ident();
    if (kc_tok_eq("define")) { kc_parse_define(); return; }
    kc_skip_to_eol();
}

bool kc_mac_eq(int idx) {
    if (kc_mnlen[idx] != kc_tlen) { return false; }
    let j = 0;
    let steps = 0;
    while (steps < limit_kc_mac()) {
        steps = steps + 1;
        if (j >= kc_tlen) { return true; }
        if (kc_mnames[idx * 32 + j] != kc_tok[j]) { return false; }
        j = j + 1;
    }
    k_rt_exit(1);
    return false;
}

int kc_find_macro() {
    let i = 0;
    let steps = 0;
    while (steps < limit_kc_mac()) {
        steps = steps + 1;
        if (i >= kc_mcnt) { return -1; }
        if (kc_mac_eq(i)) { return i; }
        i = i + 1;
    }
    k_rt_exit(1);
    return -1;
}

bool kc_is_c_type() {
    if (kc_tok_eq("int") || kc_tok_eq("char") || kc_tok_eq("long")) { return true; }
    if (kc_tok_eq("short") || kc_tok_eq("unsigned") || kc_tok_eq("size_t")) { return true; }
    if (kc_tok_eq("uint8_t") || kc_tok_eq("uint16_t") || kc_tok_eq("uint32_t") || kc_tok_eq("uint64_t")) { return true; }
    return kc_tok_eq("u8") || kc_tok_eq("u16") || kc_tok_eq("u32") || kc_tok_eq("u64");
}

void kc_emit_c_type() {
    if (kc_tok_eq("long") || kc_tok_eq("short")) { kc_emit_str("int"); return; }
    if (kc_tok_eq("unsigned") || kc_tok_eq("size_t") || kc_tok_eq("uint64_t")) { kc_emit_str("u64"); return; }
    if (kc_tok_eq("uint32_t")) { kc_emit_str("u32"); return; }
    if (kc_tok_eq("uint16_t")) { kc_emit_str("u16"); return; }
    if (kc_tok_eq("uint8_t")) { kc_emit_str("u8"); return; }
    kc_emit_buf(kc_tok, kc_tlen);
}

void kc_emit_local_decl() {
    if (kc_tok_eq("unsigned")) {
        kc_skip_ws_inline();
        if (kc_pos < kc_slen && kc_is_alpha((int)kc_src[kc_pos])) { kc_read_ident(); }
    }
    kc_skip_ws_inline();
    if (kc_pos < kc_slen && kc_src[kc_pos] == (u8)42) { kc_pos = kc_pos + 1; kc_skip_ws_inline(); }
    kc_emit_str("let ");
    kc_read_ident();
    kc_emit_buf(kc_tok, kc_tlen);
    kc_skip_ws_inline();
    if (kc_pos < kc_slen && kc_src[kc_pos] == (u8)59) { kc_emit_str(" = 0"); }
}

void kc_handle_ident() {
    kc_read_ident();
    let mid = kc_find_macro();
    if (mid >= 0) { kc_emit_buf((u8*)((int)kc_mvals + mid * 64), kc_mvlen[mid]); return; }
    if (kc_tok_eq("const")) { kc_skip_ws_inline(); return; }
    if (kc_tok_eq("NULL")) { kc_emit((u8)48); return; }
    if (kc_tok_eq("printf")) { kc_emit_str("kc_printf"); return; }
    if (kc_tok_eq("puts")) { kc_emit_str("kc_puts"); return; }
    if (kc_tok_eq("putchar")) { kc_emit_str("kc_putchar"); return; }
    if (kc_tok_eq("struct")) {
        kc_emit_str("struct");
        if (kc_depth == 0) { kc_in_struct = 1; }
        return;
    }
    if (kc_tok_eq("for")) { kc_emit_str("for"); kc_after_for = 1; return; }
    if (kc_depth > 0 && kc_in_struct == 0 && (kc_in_parens == 0 || kc_after_for != 0) && kc_is_c_type()) {
        kc_after_for = 0;
        kc_emit_local_decl();
        return;
    }
    if (kc_is_c_type()) { kc_emit_c_type(); return; }
    kc_emit_buf(kc_tok, kc_tlen);
    if (kc_pos + 1 < kc_slen && kc_src[kc_pos] == (u8)43 && kc_src[kc_pos + 1] == (u8)43) {
        kc_pos = kc_pos + 2;
        kc_emit_str(" = "); kc_emit_buf(kc_tok, kc_tlen); kc_emit_str(" + 1");
        return;
    }
    if (kc_pos + 1 < kc_slen && kc_src[kc_pos] == (u8)45 && kc_src[kc_pos + 1] == (u8)45) {
        kc_pos = kc_pos + 2;
        kc_emit_str(" = "); kc_emit_buf(kc_tok, kc_tlen); kc_emit_str(" - 1");
    }
}

void kc_copy_string(u8 quote) {
    kc_emit(quote);
    kc_pos = kc_pos + 1;
    let steps = 0;
    while (steps < limit_kc_str()) {
        steps = steps + 1;
        if (kc_pos >= kc_slen) { return; }
        let c = kc_src[kc_pos];
        kc_emit(c);
        kc_pos = kc_pos + 1;
        if (c == (u8)92 && kc_pos < kc_slen) { kc_emit(kc_src[kc_pos]); kc_pos = kc_pos + 1; }
        else if (c == quote) { return; }
    }
    k_rt_exit(1);
}

void kc_skip_block_comment() {
    kc_pos = kc_pos + 2;
    let steps = 0;
    while (steps < limit_kc_src()) {
        steps = steps + 1;
        if (kc_pos + 1 >= kc_slen) { kc_pos = kc_slen; return; }
        if (kc_src[kc_pos] == (u8)42 && kc_src[kc_pos + 1] == (u8)47) { kc_pos = kc_pos + 2; return; }
        kc_pos = kc_pos + 1;
    }
    k_rt_exit(1);
}

void kc_emit_klibc_io() {
    kc_emit_str("extern int k_rt_write(int fd, int buf, int len);\n");
    kc_emit_str("extern int k_rt_reserve(int bytes);\n");
    kc_emit_str("extern int k_rt_read_file(int p, int pl, int b, int cap);\n");
    kc_emit_str("extern int k_rt_write_file(int p, int pl, int b, int len);\n\n");
    kc_emit_str("void kc_putchar(int c) { let b = (u8)c; let _w = k_rt_write(1, (int)&b, 1); }\n");
    kc_emit_str("int strlen(char* s) { let i = 0; while (i < 4096 && (int)s[i] != 0) { i = i + 1; } return i; }\n");
    kc_emit_str("int strcmp(char* a, char* b) {\n");
    kc_emit_str("    let i = 0;\n");
    kc_emit_str("    while (i < 4096 && (int)a[i] != 0 && a[i] == b[i]) { i = i + 1; }\n");
    kc_emit_str("    return (int)a[i] - (int)b[i];\n");
    kc_emit_str("}\n");
    kc_emit_str("void memcpy(u8* d, u8* s, int n) { let i = 0; while (i < n) { d[i] = s[i]; i = i + 1; } }\n");
    kc_emit_str("void memset(u8* d, int v, int n) { let i = 0; while (i < n) { d[i] = (u8)v; i = i + 1; } }\n");
    kc_emit_str("int malloc(int n) { return k_rt_reserve(n); }\n");
    kc_emit_str("int read_file(char* p, u8* b, int cap) { return k_rt_read_file((int)p, strlen(p), (int)b, cap); }\n");
    kc_emit_str("int write_file(char* p, u8* b, int len) { return k_rt_write_file((int)p, strlen(p), (int)b, len); }\n\n");
}

void kc_emit_preamble() {
    kc_emit_klibc_io();
    kc_emit_str("static u8 kc_ibuf[24];\n\n");
    kc_emit_str("void print_int(int v) {\n");
    kc_emit_str("    if (v < 0) { kc_putchar(45); v = 0 - v; }\n");
    kc_emit_str("    let n = 0;\n");
    kc_emit_str("    if (v == 0) { kc_putchar(48); return; }\n");
    kc_emit_str("    while (v > 0 && n < 20) { kc_ibuf[n] = (u8)(48 + (v % 10)); v = v / 10; n = n + 1; }\n");
    kc_emit_str("    while (n > 0) { n = n - 1; kc_putchar((int)kc_ibuf[n]); }\n");
    kc_emit_str("}\n\n");
    kc_emit_str("void print_hex(int v) {\n");
    kc_emit_str("    let n = 0;\n");
    kc_emit_str("    if (v == 0) { kc_putchar(48); return; }\n");
    kc_emit_str("    while (v > 0 && n < 16) {\n");
    kc_emit_str("        let d = v & 15;\n");
    kc_emit_str("        if (d < 10) { kc_ibuf[n] = (u8)(48 + d); } else { kc_ibuf[n] = (u8)(87 + d); }\n");
    kc_emit_str("        v = v >> 4; n = n + 1;\n");
    kc_emit_str("    }\n");
    kc_emit_str("    while (n > 0) { n = n - 1; kc_putchar((int)kc_ibuf[n]); }\n");
    kc_emit_str("}\n\n");
    kc_emit_str("void kc_printf(char* s) { let _w = k_rt_write(1, (int)s, strlen(s)); }\n");
    kc_emit_str("void kc_puts(char* s) { kc_printf(s); kc_putchar(10); }\n\n");
}

void kc_step_char(int c) {
    if (c == 35) { kc_handle_preproc(); return; }
    if (c == 47 && kc_pos + 1 < kc_slen && kc_src[kc_pos + 1] == (u8)47) { kc_skip_to_eol(); return; }
    if (c == 47 && kc_pos + 1 < kc_slen && kc_src[kc_pos + 1] == (u8)42) { kc_skip_block_comment(); return; }
    if (c == 45 && kc_pos + 1 < kc_slen && kc_src[kc_pos + 1] == (u8)62) { kc_emit((u8)46); kc_pos = kc_pos + 2; return; }
    if (c == 34 || c == 39) { kc_copy_string((u8)c); return; }
    if (kc_is_alpha(c)) { kc_handle_ident(); return; }
    if (c == 123) { kc_depth = kc_depth + 1; }
    if (c == 125 && kc_depth > 0) {
        kc_depth = kc_depth - 1;
        if (kc_depth == 0) { kc_in_struct = 0; }
    }
    if (c == 40) { kc_in_parens = kc_in_parens + 1; }
    if (c == 41 && kc_in_parens > 0) { kc_in_parens = kc_in_parens - 1; kc_after_for = 0; }
    kc_emit((u8)c);
    kc_pos = kc_pos + 1;
}

void kc_transpile() {
    kc_olen = 0;
    kc_pos = 0;
    kc_depth = 0;
    kc_in_parens = 0;
    kc_mcnt = 0;
    kc_emit_preamble();
    let steps = 0;
    while (steps < limit_kc_src()) {
        steps = steps + 1;
        if (kc_pos >= kc_slen) { return; }
        kc_step_char((int)kc_src[kc_pos]);
    }
    k_rt_exit(1);
}

int main() {
    if (k_rt_argc() < 4) {
        kc_log("usage: kc <input.c> -o <output.k>\n");
        return 1;
    }
    let ilen = k_rt_argv(1, (int)kc_in_path, 255);
    let olen = k_rt_argv(3, (int)kc_out_path, 255);
    kc_slen = k_rt_read_file((int)kc_in_path, ilen, (int)kc_src, 65535);
    if (kc_slen <= 0) {
        kc_log("kc: failed to read input file\n");
        return 1;
    }
    kc_transpile();
    let w = k_rt_write_file((int)kc_out_path, olen, (int)kc_out, kc_olen);
    if (w < 0) {
        kc_log("kc: failed to write output file\n");
        return 1;
    }
    return 0;
}
