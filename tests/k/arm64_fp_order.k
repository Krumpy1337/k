// targets: linux-arm64,kos-arm64
// expect-exit: 0
int below(f64 x) {
    let r = 0;
    if (x < (f64)1) { r = 11; } else { r = 22; }
    return r;
}

int ordered(f64 x, f64 y) {
    let hits = 0;
    if (x < y) { hits += 1; }
    if (x <= y) { hits += 2; }
    if (x > y) { hits += 4; }
    if (x >= y) { hits += 8; }
    if (x == y) { hits += 16; }
    if (x != y) { hits += 32; }
    return hits;
}

int negated_start(f64 x, int n) {
    let acc = -x;
    let i = 0;
    while (i < n) {
        acc = acc + x;
        i += 1;
    }
    return (int)acc;
}

int main() {
    let zero = (f64)0;
    let nan = zero / zero;
    if (below(nan) != 22 || below(zero) != 11) { return 1; }
    if (ordered(nan, zero) != 32 || ordered(zero, nan) != 32) { return 2; }
    if (ordered(zero, zero) != 26 || ordered(zero, (f64)1) != 35) { return 3; }
    if (negated_start((f64)2, 10) != 18) { return 4; }
    return 0;
}
