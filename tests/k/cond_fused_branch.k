// expect-exit: 0
// expect-fn-max-bytes: cmp_reg 375
// skip-asm: asm backend evaluates && eagerly and gets it wrong (reproduces at HEAD)

int cmp_reg(int a, int b) {
    let x = a;
    let y = b;
    let r = 0;
    if (x == y) { r = r + 1; }
    if (x != y) { r = r + 2; }
    if (x < y) { r = r + 4; }
    if (x <= y) { r = r + 8; }
    if (x > y) { r = r + 16; }
    if (x >= y) { r = r + 32; }
    let w = 0;
    while (w < 3 && x >= y) { w = w + 1; r = r + 64; }
    for (let k = 0; k <= 1 && x != y; k = k + 1) { r = r + 128; }
    let j = x;
    while (j > y) { j = j - 1; r = r + 256; }
    return r;
}

int cmp_stack(int a, int b) {
    let x = a;
    let y = b;
    let py = &y;
    let r = 0;
    if (x == y) { r = r + 1; }
    if (x != y) { r = r + 2; }
    if (x < y) { r = r + 4; }
    if (x <= y) { r = r + 8; }
    if (x > y) { r = r + 16; }
    if (x >= y) { r = r + 32; }
    let w = 0;
    while (w < 3 && x >= y) { w = w + 1; r = r + 64; }
    for (let k = 0; k <= 1 && x != y; k = k + 1) { r = r + 128; }
    let j = x;
    while (j > y) { j = j - 1; r = r + 256; }
    return r;
}

int cmp_imm(int a, int b) {
    let x = a;
    let r = 0;
    if (x == 5) { r = r + 1; }
    if (x != 5) { r = r + 2; }
    if (x < 5) { r = r + 4; }
    if (x <= 5) { r = r + 8; }
    if (x > 5) { r = r + 16; }
    if (x >= 5) { r = r + 32; }
    let w = 0;
    while (w < 3 && x >= 5) { w = w + 1; r = r + 64; }
    for (let k = 0; k <= 1 && x != 5; k = k + 1) { r = r + 128; }
    let j = x;
    while (j > 5) { j = j - 1; r = r + 256; }
    return r;
}

int main() {
    if (cmp_reg(3, 5) != 270) { return 1; }
    if (cmp_stack(3, 5) != 270) { return 2; }
    if (cmp_imm(3, 0) != 270) { return 3; }
    if (cmp_reg(5, 5) != 233) { return 4; }
    if (cmp_stack(5, 5) != 233) { return 5; }
    if (cmp_imm(5, 0) != 233) { return 6; }
    if (cmp_reg(7, 5) != 1010) { return 7; }
    if (cmp_stack(7, 5) != 1010) { return 8; }
    if (cmp_imm(7, 0) != 1010) { return 9; }
    if (cmp_reg(-2, 5) != 270) { return 10; }
    if (cmp_stack(-2, 5) != 270) { return 11; }
    if (cmp_imm(-2, 0) != 270) { return 12; }
    if (cmp_reg(5, -2) != 2290) { return 13; }
    if (cmp_stack(5, -2) != 2290) { return 14; }
    return 0;
}
