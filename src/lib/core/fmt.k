import "lib/core/slice.k";

struct Fmt {
    u8* buf;
    int len;
    int cap;
    int truncated;
}

const FMT_MAX_WRITE = 65536;

void fmt_init(struct Fmt* f, u8* buf, int cap) {
    assert((int)buf != 0);
    assert(cap > 0);
    f.buf = buf;
    f.len = 0;
    f.cap = cap;
    f.truncated = 0;
    f.buf[0] = (u8)0;
}

void fmt_clear(struct Fmt* f) {
    assert(f.cap > 0);
    f.len = 0;
    f.truncated = 0;
    f.buf[0] = (u8)0;
}

void fmt_slice(struct Fmt* f, struct ByteSlice* out) {
    assert((int)f != 0 && (int)out != 0);
    assert(f.len >= 0 && f.len <= f.cap);
    slice_from_raw(out, f.buf, f.len, f.cap);
}

char* fmt_cstr(struct Fmt* f) {
    assert(f.cap > 0);
    if (f.len < f.cap) { f.buf[f.len] = (u8)0; }
    else { f.buf[f.cap - 1] = (u8)0; }
    return (char*)f.buf;
}

void fmt_byte(struct Fmt* f, u8 b) {
    assert(f.cap > 0);
    if (f.len + 1 < f.cap) {
        f.buf[f.len] = b;
        f.len += 1;
        f.buf[f.len] = (u8)0;
        return;
    }
    f.truncated = 1;
}

void fmt_repeat(struct Fmt* f, u8 b, int count) {
    assert(count >= 0 && count <= FMT_MAX_WRITE);
    for (i in 0..FMT_MAX_WRITE) {
        if (i >= count) { return; }
        fmt_byte(f, b);
    }
}

void fmt_bytes(struct Fmt* f, u8* ptr, int len) {
    assert(len >= 0 && len <= FMT_MAX_WRITE);
    assert((int)ptr != 0 || len == 0);
    for (i in 0..FMT_MAX_WRITE) {
        if (i >= len) { return; }
        fmt_byte(f, ptr[i]);
    }
}

void fmt_str(struct Fmt* f, char* s) {
    assert((int)s != 0);
    let p = (u8*)s;
    for (i in 0..FMT_MAX_WRITE) {
        if ((int)p[i] == 0) { return; }
        fmt_byte(f, p[i]);
    }
}

void fmt_bool(struct Fmt* f, bool v) {
    assert(f.cap > 0);
    if (v) { fmt_str(f, "true"); return; }
    fmt_str(f, "false");
}

struct FmtDigits {
    u64 w0;
    u64 w1;
    u64 w2;
}

void fmt_u64(struct Fmt* f, u64 v) {
    assert(f.cap > 0);
    if (v == (u64)0) { fmt_byte(f, (u8)48); return; }
    struct FmtDigits dig;
    let tmp = (u8*)&dig;
    let n = 0;
    let cur = v;
    for (_ in 0..24) {
        if (cur == (u64)0) { break; }
        let q = cur / (u64)10;
        let d = (int)(cur - q * (u64)10);
        tmp[n] = (u8)(48 + d);
        n += 1;
        cur = q;
    }
    for (i in 0..24) {
        if (i >= n) { return; }
        fmt_byte(f, tmp[n - 1 - i]);
    }
}

void fmt_i64(struct Fmt* f, int v) {
    assert(f.cap > 0);
    if (v < 0) {
        fmt_byte(f, (u8)45);
        let mag = (u64)0 - (u64)v;
        fmt_u64(f, mag);
        return;
    }
    fmt_u64(f, (u64)v);
}

void fmt_hex_pad(struct Fmt* f, u64 v, int digits) {
    assert(digits > 0 && digits <= 16);
    let hex = "0123456789abcdef";
    for (i in 0..16) {
        if (i >= digits) { return; }
        let sh = (digits - 1 - i) * 4;
        let nib = (int)((v >> (u64)sh) & (u64)15);
        fmt_byte(f, (u8)hex[nib]);
    }
}

void fmt_hex_u64(struct Fmt* f, u64 v) {
    assert(f.cap > 0);
    fmt_str(f, "0x");
    if (v == (u64)0) { fmt_byte(f, (u8)48); return; }
    let started = 0;
    let hex = "0123456789abcdef";
    for (i in 0..16) {
        let sh = (15 - i) * 4;
        let nib = (int)((v >> (u64)sh) & (u64)15);
        if (nib != 0) { started = 1; }
        if (started != 0) { fmt_byte(f, (u8)hex[nib]); }
    }
}

void fmt_utf8_encode(struct Fmt* f, int cp) {
    assert(cp >= 0 && cp <= 1114111);
    if (cp <= 127) { fmt_byte(f, (u8)cp); return; }
    if (cp <= 2047) {
        fmt_byte(f, (u8)(192 | (cp >> 6)));
        fmt_byte(f, (u8)(128 | (cp & 63)));
        return;
    }
    if (cp <= 65535) {
        fmt_byte(f, (u8)(224 | (cp >> 12)));
        fmt_byte(f, (u8)(128 | ((cp >> 6) & 63)));
        fmt_byte(f, (u8)(128 | (cp & 63)));
        return;
    }
    fmt_byte(f, (u8)(240 | (cp >> 18)));
    fmt_byte(f, (u8)(128 | ((cp >> 12) & 63)));
    fmt_byte(f, (u8)(128 | ((cp >> 6) & 63)));
    fmt_byte(f, (u8)(128 | (cp & 63)));
}

int fmt_utf8_decode(struct ByteSlice* s, int* idx) {
    let i = *idx;
    assert((int)s != 0 && i >= 0 && i < s.len);
    let b0 = (int)s.ptr[i];
    if ((b0 & 128) == 0) { *idx = i + 1; return b0; }
    if ((b0 & 224) == 192 && i + 1 < s.len) {
        *idx = i + 2;
        return ((b0 & 31) << 6) | ((int)s.ptr[i + 1] & 63);
    }
    if ((b0 & 240) == 224 && i + 2 < s.len) {
        *idx = i + 3;
        return ((b0 & 15) << 12) | (((int)s.ptr[i + 1] & 63) << 6) | ((int)s.ptr[i + 2] & 63);
    }
    if ((b0 & 248) == 240 && i + 3 < s.len) {
        *idx = i + 4;
        return ((b0 & 7) << 18) | (((int)s.ptr[i + 1] & 63) << 12) | (((int)s.ptr[i + 2] & 63) << 6) | ((int)s.ptr[i + 3] & 63);
    }
    *idx = i + 1;
    return 65533;
}
