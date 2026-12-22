// targets: linux,linux-arm64,kos-arm64
// expect-exit: 0
// expect-insn: linux-arm64 fadd
// expect-insn: linux-arm64 fmul
// expect-insn: linux-arm64 fdiv
// expect-insn: linux-arm64 fneg
// expect-insn: linux-arm64 fcmp
// expect-insn: kos-arm64 fadd
// skip-asm: asm backend has no f64 arithmetic
static f64 cells[16];
static int calls;

struct Point {
    f64 x;
    int tag;
    f64 y;
}

f64 busy(f64 seed, int depth) {
    calls += 1;
    let a = seed + (f64)1;
    let b = a * (f64)2;
    let c = b - seed;
    let d = c / (f64)4;
    let e = a + b;
    let g = c + d;
    if (depth > 0) {
        let inner = busy(seed, depth - 1);
        if (inner != a + b + c + d + e + g) { return (f64)0 - (f64)1000000; }
    }
    return a + b + c + d + e + g;
}

int live_across_call(f64 x) {
    let kept = x * (f64)3;
    let r = busy(x, 2);
    return (int)(kept + r);
}

int live_across_loop_with_call(int n) {
    let sum = (f64)0;
    let scale = (f64)1 / (f64)2;
    let i = 0;
    while (i < n) {
        let r = busy((f64)i, 1);
        sum = sum + r * scale;
        i += 1;
    }
    return (int)(sum * (f64)8);
}

f64 pressure(f64 a, f64 b) {
    let v0 = a + b;
    let v1 = a - b;
    let v2 = a * b;
    let v3 = a / b;
    let v4 = v0 + v1;
    let v5 = v1 + v2;
    let v6 = v2 + v3;
    let v7 = v3 + v0;
    let v8 = v4 * v5;
    let v9 = v6 * v7;
    let i = 0;
    while (i < 3) {
        v0 = v0 + v9;
        v1 = v1 + v8;
        v2 = v2 - v7;
        v3 = v3 + v6;
        v4 = v4 - v5;
        v5 = v5 + v4;
        v6 = v6 + v3;
        v7 = v7 - v2;
        v8 = v8 + v1;
        v9 = v9 - v0;
        i += 1;
    }
    return (((v0 + v1) + (v2 + v3)) + ((v4 + v5) + (v6 + v7))) + (v8 + v9);
}

f64 nine(f64 a, f64 b, f64 c, f64 d, f64 e, f64 g, f64 h, f64 i, f64 j) {
    return a + b * (f64)2 + c - d + e * g - h / i + j;
}

f64 weighted(f64 x, int n) {
    let acc = (f64)0 - x;
    let i = 0;
    while (i < n) {
        cells[i] = x * (f64)i;
        acc = acc + cells[i];
        i += 1;
    }
    return acc;
}

int through_memory(struct Point* p) {
    p.x = p.x + p.y;
    p.y = -p.x;
    if (p.x > p.y) { p.tag = p.tag + 1; }
    let copy = p.x;
    let ptr = &copy;
    *ptr = *ptr + (f64)1;
    return (int)(copy - p.y) + p.tag;
}

int main() {
    if (live_across_call((f64)4) != 57) { return 1; }
    if (calls != 3) { return 2; }
    if (live_across_loop_with_call(5) != 560) { return 3; }
    if ((int)pressure((f64)6, (f64)3) != 5516) { return 4; }
    if ((int)nine((f64)1, (f64)2, (f64)3, (f64)4, (f64)5, (f64)6, (f64)8, (f64)2, (f64)9) != 39) { return 5; }
    if ((int)weighted((f64)2, 10) != 88) { return 6; }
    struct Point p;
    p.x = (f64)3;
    p.y = (f64)4;
    p.tag = 5;
    if (through_memory(&p) != 21) { return 7; }
    if ((int)((f64)-7 / (f64)2) != -3) { return 8; }
    return 0;
}
