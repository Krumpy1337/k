// expect-exit: 0
bool tb(bool b) {
    let c = b;
    let i = 0;
    while (i < 3) {
        c = b;
        i = i + 1;
    }
    return c;
}

int narrow_hot(int n) {
    let a = (u8)248;
    let w = (u16)65528;
    let d = (u32)4294967288;
    let s = (i32)2147483640;
    let i = 0;
    while (i < n) {
        a = a + (u8)1;
        w = w + (u16)1;
        d = d + (u32)1;
        s = s + (i32)1;
        i = i + 1;
    }
    if ((int)a != 0) { return 1; }
    if ((int)w != 0) { return 2; }
    if ((int)d != 0) { return 3; }
    if ((int)s != -2147483648) { return 4; }
    if (s >= (i32)0) { return 5; }
    return 0;
}

int narrow_params(u8 a, u16 b, u32 c, i32 d) {
    let k = 0;
    let acc = 0;
    while (k < 2) {
        acc = acc + (int)a + (int)b + (int)c + (int)d;
        k = k + 1;
    }
    return acc;
}

int wrap_more(int n) {
    let x = (u8)255;
    let y = (i32)-1;
    let z = (u32)0;
    let i = 0;
    while (i < n) {
        x = x + (u8)1;
        y = y * (i32)2;
        z = z - (u32)1;
        i = i + 1;
    }
    if ((int)x != 0) { return 1; }
    if ((int)y != -2) { return 2; }
    if ((int)z != 4294967295) { return 3; }
    return 0;
}

int main() {
    let r = narrow_hot(8);
    if (r != 0) { return 10 + r; }
    if (tb(256)) { return 20; }
    if (!tb(true)) { return 21; }
    r = wrap_more(1);
    if (r != 0) { return 30 + r; }
    let x = (u8)200;
    if (narrow_params(x + x, (u16)70000, (u32)5, (i32)-3) != 2 * (144 + 4464 + 5 - 3)) { return 40; }
    return 0;
}
