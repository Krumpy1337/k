// targets: linux,linux-arm64,kos-arm64
// expect-exit: 0
// expect-insn: linux-arm64 csel
// expect-insn: linux-arm64 cinc
// expect-insn: kos-arm64 csel
// skip-asm: asm backend evaluates && eagerly and gets it wrong
static int calls;

int max_of(int a, int b) {
    let r = 0;
    if (a > b) { r = a; } else { r = b; }
    return r;
}

u64 max_unsigned(u64 a, u64 b) {
    let r = (u64)0;
    if (a > b) { r = a; } else { r = b; }
    return r;
}

int arms(int a, int b, int c) {
    let r = 0;
    if (a < b) { r = (a + b) * c; } else { r = (a - b) ^ (c << 3); }
    return r;
}

int plus_one(int a, int b) {
    let r = 0;
    if (a == b) { r = a; } else { r = 7; }
    let s = 0;
    if (a <= b) { s = 5; } else { s = 4; }
    let t = 0;
    if (a <= b) { t = 4; } else { t = 5; }
    return r * 100 + s * 10 + t;
}

int count_steps(int n, int cut) {
    let up = 0;
    let down = 100;
    let far = 0;
    let i = 0;
    while (i < n) {
        if (i < cut) { up += 1; }
        if (i >= cut) { down -= 1; }
        if (i != cut) { far += 4000; }
        i += 1;
    }
    return up * 1000000 + down * 100000 + far;
}

int swap_self(int a, int b) {
    let r = a;
    if (r < b) { r = b - r; } else { r = r - b; }
    return r;
}

int nan_picks(f64 x) {
    let r = 0;
    if (x < (f64)1) { r = 11; } else { r = 22; }
    return r;
}

int note(int v) {
    calls += 1;
    return v;
}

int load_arm(int* p) {
    let r = 0;
    if ((int)p != 0) { r = *p; } else { r = 9; }
    return r;
}

int div_arm(int a, int b) {
    let r = 0;
    if (b != 0) { r = a / b; } else { r = 77; }
    return r;
}

int mod_arm(int a, int b) {
    let r = 0;
    if (b != 0) { r = a % b; } else { r = 78; }
    return r;
}

int call_arm(int a) {
    let r = 0;
    if (a > 3) { r = note(a); } else { r = 1; }
    return r;
}

int main() {
    if (max_of(3, 9) != 9 || max_of(9, 3) != 9 || max_of(-1, -2) != -1) { return 1; }
    if (max_unsigned((u64)-1, (u64)4) != (u64)-1) { return 2; }
    if (arms(2, 5, 3) != 21 || arms(5, 2, 3) != 27) { return 3; }
    if (plus_one(4, 4) != 454 || plus_one(5, 4) != 745) { return 4; }
    if (count_steps(10, 4) != 4 * 1000000 + 94 * 100000 + 36000) { return 5; }
    if (swap_self(3, 10) != 7 || swap_self(10, 3) != 7) { return 6; }
    let zero = (f64)0;
    if (nan_picks(zero) != 11 || nan_picks((f64)2) != 22) { return 7; }
    let v = 41;
    if (load_arm(&v) != 41 || load_arm((int*)0) != 9) { return 8; }
    if (div_arm(40, 5) != 8 || div_arm(40, 0) != 77) { return 9; }
    if (mod_arm(43, 5) != 3 || mod_arm(43, 0) != 78) { return 10; }
    if (call_arm(2) != 1 || calls != 0 || call_arm(5) != 5 || calls != 1) { return 11; }
    return 0;
}
