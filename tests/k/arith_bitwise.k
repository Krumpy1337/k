// expect-exit: 56
int main() {
    let a = 12;
    let b = 10;
    let and_v = a & b;
    let or_v = a | b;
    let xor_v = a ^ b;
    let shl = 1 << 5;
    let shr = 64 >> 3;
    return and_v + or_v + xor_v + shl - shr + 4;
}
