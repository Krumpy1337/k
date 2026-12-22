// targets: linux-arm64,kos-arm64
// expect-exit: 0
static u8 bytes[64];

int sum_as_bool(u8* b, int n) {
    let acc = 0;
    let i = 0;
    while (i < n) {
        acc = acc + (int)(bool)b[i];
        i += 1;
    }
    return acc;
}

int sum_as_f64(u8* b, int n) {
    let acc = (f64)0;
    let i = 0;
    while (i < n) {
        acc = acc + (f64)b[i];
        i += 1;
    }
    return (int)acc;
}

int main() {
    let i = 0;
    while (i < 64) {
        bytes[i] = (u8)(i % 3);
        i += 1;
    }
    if (sum_as_bool(bytes, 63) != 42) { return 1; }
    if (sum_as_f64(bytes, 63) != 63) { return 2; }
    return 0;
}
