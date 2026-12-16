// expect-exit: 1
// targets: windows
extern int k_test_rdi_rsi_probe();

int k_test_probe_callee(int a, int b, int c, int d, int e) {
    let quotient = (a * 100 + b) / (c + 1);
    let shifted = (d << 3) >> 1;
    let mixed = (quotient ^ shifted) | (e & 7);
    return mixed - mixed + a + b + c + d + e;
}

int main() {
    return k_test_rdi_rsi_probe();
}
