// targets: linux,windows,krumpyos
// expect-exit: 0
// expect-no-fn: add2
// expect-no-fn: twice
// expect-no-fn: first_u8
// expect-no-fn: widen
// expect-no-fn: get
// expect-no-fn: field_hi
// skip-asm: asm backend has no codegen for function addresses
static int order;
static u32 table[8];

struct Pair {
    int lo;
    int hi;
}

int add2(int a, int b) {
    return a + b;
}

int twice(int a) {
    return a * 10 + a;
}

u8 first_u8(u8 a) {
    return a;
}

u8 widen(int a) {
    return a;
}

u32 get(u32* p, int i) {
    return p[i];
}

int field_hi(struct Pair* p) {
    return p.hi - p.lo;
}

int taken(int a) {
    return a + 7;
}

int bump(int v) {
    order = order * 10 + v;
    return v;
}

int hot(u32* p, int n) {
    let acc = 0;
    let i = 0;
    while (i < n) {
        acc = add2(acc, (int)get(p, i));
        i = i + 1;
    }
    return acc;
}

int main() {
    order = 0;
    if (twice(bump(3)) != 33) { return 1; }
    if (order != 3) { return 2; }
    if (add2(bump(1), bump(2)) != 3) { return 3; }
    if (order != 312) { return 4; }
    let x = (u8)200;
    if ((int)first_u8(x + x) != 144) { return 5; }
    if ((int)widen(300) != 300) { return 6; }
    let i = 0;
    while (i < 8) {
        table[i] = (u32)(i * 3);
        i = i + 1;
    }
    if (hot(&table[0], 8) != 84) { return 7; }
    struct Pair pr;
    pr.lo = 5;
    pr.hi = 47;
    if (field_hi(&pr) != 42) { return 8; }
    let fp = taken;
    if (taken(1) != 8) { return 9; }
    if ((int)call_fn(fp, 2) != 9) { return 12; }
    if (add2(add2(1, 2), twice(add2(3, 4))) != 80) { return 10; }
    return 0;
}
