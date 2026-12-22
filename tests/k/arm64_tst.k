// targets: linux,linux-arm64,kos-arm64
// expect-exit: 0
// expect-insn: linux-arm64 tst
// expect-insn: kos-arm64 tst
// skip-asm: asm backend evaluates && eagerly and gets it wrong
int count_bits(int v, int mask, int n) {
    let hits = 0;
    let i = 0;
    while (i < n) {
        if (((v + i) & 4) != 0) { hits += 1; }
        if (((v + i) & mask) == 0) { hits += 100; }
        if (((v + i) & 5) != 0) { hits += 10000; }
        i += 1;
    }
    return hits;
}

int operand_changes(int a, int b) {
    let old = a & b;
    a = 0;
    if (old != 0) { return 1; }
    return a;
}

int reused(int a) {
    let m = a & 24;
    if (m != 0) { return m + 1; }
    return m;
}

int loop_header(int v) {
    let n = 0;
    while ((v & 8) == 0) {
        v += 1;
        n += 1;
    }
    return n;
}

int high_mask(int v) {
    if ((v & -16) != 0) { return 1; }
    return 0;
}

int times(int v) {
    return v * 3 + (v * 5) * 1000 + (v * 9) * 1000000;
}

int masks(int v) {
    return (v & 127) + (v & 1016) * 2 + (v & 5) * 3 + (v & -256);
}

int main() {
    if (count_bits(3, 3, 8) != 4 + 200 + 60000) { return 1; }
    if (operand_changes(6, 2) != 1 || operand_changes(6, 1) != 0) { return 2; }
    if (reused(9) != 9 || reused(7) != 0) { return 3; }
    if (loop_header(1) != 7 || loop_header(8) != 0) { return 4; }
    if (high_mask(15) != 0 || high_mask(16) != 1 || high_mask(-1) != 1) { return 5; }
    if (times(7) != 63035021 || times(-7) != -63035021) { return 6; }
    if (masks(4095) != 127 + 2032 + 15 + 3840) { return 7; }
    return 0;
}
