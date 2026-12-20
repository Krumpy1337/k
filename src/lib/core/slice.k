struct ByteSlice {
    u8* ptr;
    int len;
    int cap;
}

const SLICE_MAX_SCAN = 1048576;

void slice_empty(struct ByteSlice* s) {
    assert((int)s != 0);
    s.ptr = (u8*)0;
    s.len = 0;
    s.cap = 0;
}

void slice_from_raw(struct ByteSlice* s, u8* ptr, int len, int cap) {
    assert((int)s != 0 && len >= 0);
    assert(cap >= len);
    s.ptr = ptr;
    s.len = len;
    s.cap = cap;
}

void slice_from_cstr(struct ByteSlice* s, char* cstr) {
    assert((int)s != 0 && (int)cstr != 0);
    let p = (u8*)cstr;
    let n = 0;
    for (i in 0..SLICE_MAX_SCAN) {
        if ((int)p[i] == 0) {
            slice_from_raw(s, p, i, i);
            return;
        }
        n = i + 1;
    }
    slice_from_raw(s, p, n, n);
}

int slice_len(struct ByteSlice* s) {
    assert((int)s != 0 && s.len >= 0);
    assert(s.cap >= s.len);
    return s.len;
}

int slice_at(struct ByteSlice* s, int idx) {
    assert((int)s != 0 && idx >= 0 && idx < s.len);
    assert((int)s.ptr != 0);
    return (int)s.ptr[idx];
}

void slice_set(struct ByteSlice* s, int idx, u8 val) {
    assert((int)s != 0 && idx >= 0 && idx < s.len);
    assert((int)s.ptr != 0);
    s.ptr[idx] = val;
}

void slice_sub(struct ByteSlice* out, struct ByteSlice* s, int start, int end) {
    assert((int)out != 0 && (int)s != 0);
    assert(start >= 0 && start <= end && end <= s.len);
    if (start == end) {
        slice_from_raw(out, s.ptr, 0, 0);
        return;
    }
    slice_from_raw(out, (u8*)((int)s.ptr + start), end - start, end - start);
}

bool slice_eq(struct ByteSlice* a, struct ByteSlice* b) {
    assert((int)a != 0 && (int)b != 0);
    assert(a.len >= 0 && b.len >= 0);
    if (a.len != b.len) { return false; }
    for (i in 0..SLICE_MAX_SCAN) {
        if (i >= a.len) { return true; }
        if (a.ptr[i] != b.ptr[i]) { return false; }
    }
    return true;
}

bool slice_eq_cstr(struct ByteSlice* a, char* cstr) {
    assert((int)a != 0 && (int)cstr != 0);
    assert(a.len >= 0);
    struct ByteSlice b;
    slice_from_cstr(&b, cstr);
    return slice_eq(a, &b);
}

bool slice_starts_with(struct ByteSlice* s, struct ByteSlice* prefix) {
    assert((int)s != 0 && (int)prefix != 0);
    assert(s.len >= 0 && prefix.len >= 0);
    if (prefix.len > s.len) { return false; }
    struct ByteSlice sub;
    slice_sub(&sub, s, 0, prefix.len);
    return slice_eq(&sub, prefix);
}

int slice_find_byte(struct ByteSlice* s, int start, u8 needle) {
    assert((int)s != 0 && start >= 0 && start <= s.len);
    assert(s.cap >= s.len);
    for (i in 0..SLICE_MAX_SCAN) {
        let idx = start + i;
        if (idx >= s.len) { return -1; }
        if (s.ptr[idx] == needle) { return idx; }
    }
    return -1;
}

bool slice_is_ws(int c) {
    return c == 32 || c == 9 || c == 10 || c == 13;
}

void slice_trim_ascii(struct ByteSlice* out, struct ByteSlice* s) {
    assert((int)out != 0 && (int)s != 0);
    assert(s.len >= 0 && s.cap >= s.len);
    let lo = 0;
    for (i in 0..SLICE_MAX_SCAN) {
        if (lo >= s.len || !slice_is_ws((int)s.ptr[lo])) { break; }
        lo += 1;
    }
    let hi = s.len;
    for (i in 0..SLICE_MAX_SCAN) {
        if (hi <= lo || !slice_is_ws((int)s.ptr[hi - 1])) { break; }
        hi -= 1;
    }
    slice_sub(out, s, lo, hi);
}

int slice_copy_into(struct ByteSlice* dst, struct ByteSlice* src) {
    assert((int)dst != 0 && (int)src != 0);
    assert(dst.cap >= dst.len && src.len >= 0);
    let n = src.len;
    if (n > dst.cap) { n = dst.cap; }
    for (i in 0..SLICE_MAX_SCAN) {
        if (i >= n) { break; }
        dst.ptr[i] = src.ptr[i];
    }
    dst.len = n;
    return n;
}

bool slice_push(struct ByteSlice* dst, u8 b) {
    assert((int)dst != 0 && dst.len >= 0 && dst.cap >= dst.len);
    assert((int)dst.ptr != 0 || dst.cap == 0);
    if (dst.len >= dst.cap) { return false; }
    dst.ptr[dst.len] = b;
    dst.len += 1;
    return true;
}

int slice_append(struct ByteSlice* dst, struct ByteSlice* src) {
    assert((int)dst != 0 && (int)src != 0);
    assert(dst.len >= 0 && dst.cap >= dst.len && src.len >= 0);
    let avail = dst.cap - dst.len;
    let n = src.len;
    if (n > avail) { n = avail; }
    for (i in 0..SLICE_MAX_SCAN) {
        if (i >= n) { break; }
        dst.ptr[dst.len + i] = src.ptr[i];
    }
    dst.len += n;
    return n;
}

void slice_fill(struct ByteSlice* dst, u8 b) {
    assert((int)dst != 0 && dst.len >= 0 && dst.cap >= dst.len);
    assert((int)dst.ptr != 0 || dst.len == 0);
    for (i in 0..SLICE_MAX_SCAN) {
        if (i >= dst.len) { return; }
        dst.ptr[i] = b;
    }
}
