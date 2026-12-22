// targets: linux,linux-arm64,kos-arm64
// expect-exit: 0
// skip-asm: asm backend has no f64 arithmetic
struct Row {
    f64 a;
    f64 b;
    int c;
    int d;
}

struct Block {
    struct Row r0;
    struct Row r1;
    struct Row r2;
    struct Row r3;
    struct Row r4;
    struct Row r5;
    struct Row r6;
    struct Row r7;
}

struct Page {
    struct Block b0;
    struct Block b1;
    struct Block b2;
    struct Block b3;
    struct Block b4;
    struct Block b5;
    struct Block b6;
    struct Block b7;
}

struct Wide {
    struct Page p0;
    struct Page p1;
    struct Page p2;
    struct Page p3;
    struct Page p4;
    struct Page p5;
    struct Page p6;
    struct Page p7;
}

f64 add_to(f64* p, f64 v) {
    *p = *p + v;
    return *p;
}

f64 far_locals(f64 x) {
    struct Wide first;
    struct Wide second;
    struct Wide third;
    let kept = x * (f64)5;
    let cell = x;
    let word = 7;
    let q = &word;
    first.p0.b0.r0.a = x;
    second.p7.b7.r7.b = x * (f64)2;
    third.p7.b7.r7.b = x * (f64)3;
    let t = add_to(&cell, second.p7.b7.r7.b) + add_to(&cell, third.p7.b7.r7.b);
    *q = *q + 1;
    let copy = cell;
    return kept + t + copy + first.p0.b0.r0.a + (f64)word;
}

int main() {
    if (sizeof(struct Wide) < 16000) { return 2; }
    if ((int)far_locals((f64)2) != 10 + 6 + 12 + 12 + 2 + 8) { return 1; }
    return 0;
}
