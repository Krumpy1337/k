// targets: linux,windows,kos
// expect-exit: 55
// skip-asm: asm backend has no f64 arithmetic
static u8 buf[64];

int sum_with_live_f64(u8* b, int n) {
    let k = (f64)3;
    let y = k * (f64)2;
    let acc = 0;
    let i = 0;
    while (i < n) {
        acc = acc + (int)b[i];
        i = i + 1;
    }
    let j = 0;
    while (j < 3) {
        y = y + k;
        j = j + 1;
    }
    return acc + (int)y;
}

int main() {
    let i = 0;
    while (i < 64) {
        buf[i] = (u8)1;
        i = i + 1;
    }
    return sum_with_live_f64(buf, 40);
}
