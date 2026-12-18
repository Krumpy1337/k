// expect-exit: 0
int main() {
    let a = 100;
    let b = 7;
    let m7 = -7;
    let m8 = -8;
    let two = 2;
    let one = 1;
    let zero = 0;
    if (100 / 7 != a / b) { return 1; }
    if (100 % 7 != a % b) { return 2; }
    if (100 >> 2 != a >> two) { return 3; }
    if (~100 != ~a) { return 4; }
    if (-7 / 2 != m7 / two) { return 5; }
    if (7 / -2 != b / (0 - two)) { return 6; }
    if (-7 % 2 != m7 % two) { return 7; }
    if (-8 >> 1 != m8 >> one) { return 8; }
    if (1 << 63 != one << 63) { return 9; }
    if (-7 / 2 != -3) { return 10; }
    if (-7 % 2 != -1) { return 11; }
    if (-8 >> 1 != -4) { return 12; }
    if (~0 != -1) { return 13; }
    if (zero == 1) {
        let q = (-9223372036854775807 - 1) / -1;
        let r = (-9223372036854775807 - 1) % -1;
        let d = 7 / 0;
        let e = 7 % 0;
        return q + r + d + e;
    }
    return 0;
}
