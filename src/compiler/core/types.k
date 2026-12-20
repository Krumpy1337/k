int ty_invalid() { return 0; }
int ty_int() { return 1; }
int ty_char() { return 2; }
int ty_u8() { return 3; }
int ty_u16() { return 4; }
int ty_u32() { return 5; }
int ty_u64() { return 6; }
int ty_i32() { return 7; }
int ty_i64() { return 8; }
int ty_bool() { return 9; }
int ty_void() { return 10; }
int ty_f64() { return 11; }
int ty_struct_base() { return 16; }

int ty_make(int base, int ptr_depth) {
    return base + ptr_depth * 65536;
}

int ty_base(int ty) {
    return ty & 65535;
}

int ty_ptr(int ty) {
    return (ty >> 16) & 255;
}

int ty_quals(int ty) {
    return ty & 50331648;
}

bool ty_is_volatile(int ty) {
    return (ty & 16777216) != 0;
}

bool ty_is_const(int ty) {
    return (ty & 33554432) != 0;
}

int ty_with_volatile(int ty) {
    return ty | 16777216;
}

int ty_with_const(int ty) {
    return ty | 33554432;
}

int ty_strip_quals(int ty) {
    return ty & 16777215;
}

bool ty_is_ptr(int ty) {
    return ty_ptr(ty) > 0;
}

int ty_addr_of(int ty) {
    return ty_make(ty_base(ty), ty_ptr(ty) + 1) | ty_quals(ty);
}

int ty_deref(int ty) {
    let p = ty_ptr(ty);
    if (p == 0) {
        return 0;
    }
    if (p > 1) {
        return ty_make(ty_base(ty), p - 1) | ty_quals(ty);
    }
    return ty_make(ty_base(ty), 0) | (ty & 16777216);
}

bool ty_is_struct_base(int ty) {
    return ty_base(ty) >= 16;
}

int ty_struct_id(int ty) {
    return ty_base(ty) - 16;
}

bool ty_is_signed(int ty) {
    if (ty_is_ptr(ty)) {
        return false;
    }
    let b = ty_base(ty);
    if (b == 1) { return true; }
    if (b == 7) { return true; }
    return b == 8;
}

bool ty_is_float(int ty) {
    if (ty_is_ptr(ty)) {
        return false;
    }
    return ty_base(ty) == 11;
}

bool ty_is_numeric(int ty) {
    if (ty_is_ptr(ty)) {
        return false;
    }
    let b = ty_base(ty);
    if (b == 11) {
        return true;
    }
    if (b < 1) {
        return false;
    }
    return b <= 8;
}

int ty_prim_size(int base) {
    if (base == 2) { return 1; }
    if (base == 3) { return 1; }
    if (base == 9) { return 1; }
    if (base == 4) { return 2; }
    if (base == 5) { return 4; }
    if (base == 7) { return 4; }
    if (base == 10) { return 0; }
    return 8;
}

int ty_from_keyword(int kind) {
    if (kind == 4) { return ty_int(); }
    if (kind == 5) { return ty_char(); }
    if (kind == 6) { return ty_u8(); }
    if (kind == 7) { return ty_u16(); }
    if (kind == 8) { return ty_u32(); }
    if (kind == 9) { return ty_u64(); }
    if (kind == 10) { return ty_i32(); }
    if (kind == 11) { return ty_i64(); }
    if (kind == 12) { return ty_bool(); }
    return 0;
}

int align_up(int value, int align) {
    if (align <= 1) {
        return value;
    }
    let rem = value - (value / align) * align;
    if (rem == 0) {
        return value;
    }
    return value + (align - rem);
}
