// targets: linux,linux-arm64,kos-arm64
// expect-exit: 0
// expect-insn: linux-arm64 movi
// expect-insn: linux-arm64 uadalp
// expect-insn: linux-arm64 stp
// expect-insn: kos-arm64 uadalp
// skip-asm: asm backend evaluates && eagerly and has no f64 arithmetic
static u8 bytes[128];

int fill(u8* b, int from, int n) {
    let i = from;
    while (i < n) {
        b[i] = (u8)201;
        i += 1;
    }
    return i;
}

int sum(u8* b, int from, int n) {
    let acc = 5;
    let i = from;
    while (i < n) {
        acc += (int)b[i];
        i += 1;
    }
    return acc * 1000 + i;
}

int sum_const_bound(u8* b) {
    let acc = 0;
    let i = 0;
    while (i < 33) {
        acc = acc + (int)b[i];
        i += 1;
    }
    return acc;
}

int sum_own_bytes() {
    let acc = 513;
    let b = (u8*)&acc;
    let i = 0;
    while (i < 8) {
        acc = acc + (int)b[i];
        i += 1;
    }
    return acc;
}

void sum_into_buffer(u8* b, int n) {
    let i = 0;
    while (i < n) {
        b[2] = (u8)((int)b[2] + (int)b[i]);
        i += 1;
    }
}

int sum_rows(u8* b, int rows, int n) {
    let acc = 0;
    let r = 0;
    while (r < rows) {
        let i = 0;
        while (i < n) {
            acc += (int)b[i];
            i += 1;
        }
        r += 1;
    }
    return acc;
}

int check(int n) {
    let k = 0;
    while (k < 128) {
        bytes[k] = (u8)(k * 7 + 1);
        k += 1;
    }
    let want = 5;
    for (let j = 0; j < n; j += 1) { want += (j * 7 + 1) & 255; }
    if (sum(bytes, 0, n) != want * 1000 + n) { return 1; }
    if (sum_rows(bytes, 3, n) != (want - 5) * 3) { return 2; }
    if (fill(bytes, 0, n) != n) { return 4; }
    for (let j = 0; j < 128; j += 1) {
        let expect = (j * 7 + 1) & 255;
        if (j < n) { expect = 201; }
        if ((int)bytes[j] != expect) { return 5; }
    }
    return 0;
}

int main() {
    let r = check(0) + check(1) + check(15) + check(16) + check(17);
    if (r != 0) { return 10 + r; }
    r = check(31) + check(32) + check(33) + check(48) + check(63) + check(64) + check(100);
    if (r != 0) { return 40 + r; }
    if (fill(bytes, 0, 128) != 128 || sum_const_bound(bytes) != 6633) { return 100; }
    if (fill(bytes, 5, 5) != 5 || fill(bytes, 5, -9223372036854775807) != 5) { return 101; }
    if (sum(bytes, 3, 90) != (87 * 201 + 5) * 1000 + 90) { return 102; }
    if (sum(bytes, 7, -3) != 5007) { return 103; }
    if (sum_own_bytes() != 516) { return 104; }
    for (let j = 0; j < 40; j += 1) { bytes[j] = (u8)1; }
    sum_into_buffer(bytes, 40);
    if ((int)bytes[2] != 43) { return 105; }
    return 0;
}
