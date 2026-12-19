// expect-exit: 0
// expect-fn-max-bytes: ops_reg 310
// skip-asm: asm backend evaluates && eagerly and gets it wrong (reproduces at HEAD)
static int hits;
static u32 arr[8];

int ops_reg(int a, int b) {
    let x = a;
    let y = b;
    let r = 0;
    let i = 0;
    while (i < 2) {
        r = (x + y) * 1000000;
        r = r + (x - y) * 100000;
        r = r + (x * y) * 1000;
        r = r + (x / y) * 100;
        r = r + (x % y) * 10;
        r = r + ((x & y) + (x | y) + (x ^ y));
        r = r + ((x << y) - (x >> y));
        i = i + 1;
    }
    return r;
}

int ops_stack(int a, int b) {
    let x = a;
    let y = b;
    let py = &y;
    let r = (x + y) * 1000000;
    r = r + (x - y) * 100000;
    r = r + (x * y) * 1000;
    r = r + (x / y) * 100;
    r = r + (x % y) * 10;
    r = r + ((x & y) + (x | y) + (x ^ y));
    r = r + ((x << y) - (x >> y));
    return r + *py - b;
}

int ops_cold(int a, int b) {
    let x = a;
    let y = b;
    let r = (x + y) * 1000000;
    r = r + (x - y) * 100000;
    r = r + (x * y) * 1000;
    r = r + (x / y) * 100;
    r = r + (x % y) * 10;
    r = r + ((x & y) + (x | y) + (x ^ y));
    r = r + ((x << y) - (x >> y));
    return r;
}

int ops_imm(int a) {
    let x = a;
    let r = (x + 3) * 1000000;
    r = r + (x - 3) * 100000;
    r = r + (x * 3) * 1000;
    r = r + (x / 3) * 100;
    r = r + (x % 3) * 10;
    r = r + ((x & 3) + (x | 3) + (x ^ 3));
    r = r + ((x << 3) - (x >> 3));
    return r;
}

int ops_signed(int a, int b) {
    let x = a;
    let y = b;
    let r = 0;
    let i = 0;
    while (i < 2) {
        r = x / y * 1000 + x % y * 100 + (x >> y);
        if (x < y) { r = r + 1; }
        if (x <= y) { r = r + 2; }
        if (x > y) { r = r + 4; }
        i = i + 1;
    }
    return r;
}

int ops_unsigned(u64 a, u64 b) {
    let x = a;
    let y = b;
    let r = (u64)0;
    let i = 0;
    while (i < 2) {
        r = x / y + x % y + (x >> y);
        if (x < y) { r = r + (u64)1000; }
        i = i + 1;
    }
    return (int)(r & (u64)4294967295);
}

int ops_narrow(u8 a, u16 b, u32 c, i32 d) {
    let p = a;
    let q = b;
    let s = c;
    let t = d;
    let pp = &p;
    let pq = &q;
    let ps = &s;
    let pt = &t;
    let r = (int)((u32)7 + s) + (int)((i32)5 - t);
    r = r + (int)((u8)1 + p) + (int)((u16)2 * q);
    if (s > (u32)100) { r = r + 1000; }
    if (t < (i32)0) { r = r + 2000; }
    return r + (int)*pp + (int)*pq + (int)*ps + (int)*pt;
}

int ptr_ops(int a, int b) {
    let p = &arr[0];
    let i = 3;
    let r = 0;
    let k = 0;
    while (k < 2) {
        let q = p + i;
        let d = (int)(q - p);
        let e = (int)q - (int)p;
        let c = a && b;
        r = d * 10 + e + (int)c * 100;
        k = k + 1;
    }
    return r;
}

bool side(bool v) {
    hits = hits + 1;
    return v;
}

int main() {
    let want = 13 * 1000000 + 7 * 100000 + 30 * 1000 + 3 * 100 + 1 * 10 + (2 + 11 + 9) + (80 - 1);
    if (ops_reg(10, 3) != want) { return 1; }
    if (ops_stack(10, 3) != want) { return 2; }
    if (ops_cold(10, 3) != want) { return 3; }
    if (ops_imm(10) != want) { return 4; }
    if (ops_signed(-7, 2) != -3099) { return 5; }
    if (ops_signed(9, -2) != -3896) { return 6; }
    if (ops_unsigned((u64)0 - (u64)8, (u64)3) != 1431655763) { return 7; }
    let n = ops_narrow((u8)255, (u16)40000, (u32)200, (i32)-9);
    if (n != 123923) { return 8; }
    let a = 1;
    let b = 2;
    let i = 0;
    let c = false;
    while (i < 2) {
        c = (a == 1) && (b == 2);
        i = i + 1;
    }
    if (!c) { return 9; }
    if (ptr_ops(1, 2) != 133) { return 13; }
    hits = 0;
    let f = false;
    let g = true;
    if (side(f) && side(g)) { return 10; }
    if (hits != 1) { return 11; }
    if (side(g) || side(f)) { hits = hits + 10; }
    if (hits != 12) { return 12; }
    return 0;
}
