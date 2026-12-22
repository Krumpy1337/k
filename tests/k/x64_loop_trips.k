// targets: linux,windows,kos
// expect-exit: 0
static u8 bytes[128];
static u32 words[64];

void clear() {
    let k = 0;
    while (k < 128) {
        bytes[k] = (u8)(200 - k);
        k = k + 2;
    }
    k = 1;
    while (k < 128) {
        bytes[k] = (u8)(200 - k);
        k = k + 2;
    }
}

int fill_seq(u8* b, int from, int n) {
    let i = from;
    while (i < n) {
        b[i] = (u8)(i & 255);
        i = i + 1;
    }
    return i;
}

int fill_const(u8* b, int n) {
    let i = 0;
    while (i < n) {
        b[i] = (u8)7;
        i = i + 1;
    }
    return i;
}

int sum_u8(u8* b, int from, int n) {
    let acc = 5;
    let i = from;
    while (i < n) {
        acc = acc + (int)b[i];
        i = i + 1;
    }
    return acc * 1000 + i;
}

int sum_u32(u32* b, int n) {
    let acc = 5;
    let i = 0;
    while (i < n) {
        acc = acc + (int)b[i];
        i = i + 1;
    }
    return acc;
}

int count_nonzero(u8* b, int n) {
    let hits = 0;
    let i = 0;
    while (i < n) {
        if ((int)b[i] != 0) { hits = hits + 1; }
        i = i + 1;
    }
    return hits;
}

int sum_own_bytes() {
    let acc = 513;
    let b = (u8*)&acc;
    let i = 0;
    while (i < 8) {
        acc = acc + (int)b[i];
        i = i + 1;
    }
    return acc;
}

int check(int n) {
    clear();
    let end = fill_seq(bytes, 0, n);
    if (end != n) { return 1; }
    for (let k = 0; k < 128; k += 1) {
        let want = 200 - k;
        if (k < n) { want = k; }
        if ((int)bytes[k] != want) { return 2; }
    }
    if (sum_u8(bytes, 0, n) != (n * (n - 1) / 2 + 5) * 1000 + n) { return 3; }
    let nonzero = n - 1;
    if (n == 0) { nonzero = 0; }
    if (count_nonzero(bytes, n) != nonzero) { return 4; }
    if (fill_const(bytes, n) != n) { return 5; }
    if (sum_u8(bytes, 0, n) != (n * 7 + 5) * 1000 + n) { return 6; }
    if ((int)bytes[n] != 200 - n) { return 7; }
    let want32 = 5;
    for (let k = 0; k < 64; k += 1) {
        words[k] = (u32)(4294967295 - k);
        if (k < n) { want32 += 4294967295 - k; }
    }
    if (sum_u32(words, n) != want32) { return 8; }
    return 0;
}

int main() {
    let r = check(0) + check(1) + check(7) + check(8) + check(9);
    if (r != 0) { return 10 + r; }
    r = check(15) + check(16) + check(17) + check(31) + check(32) + check(33) + check(63);
    if (r != 0) { return 30 + r; }
    clear();
    if (fill_seq(bytes, 3, 90) != 90) { return 60; }
    if ((int)bytes[2] != 198 || (int)bytes[3] != 3 || (int)bytes[89] != 89 || (int)bytes[90] != 110) { return 61; }
    if (sum_u8(bytes, 3, 90) != 4007 * 1000 + 90) { return 62; }
    if (fill_seq(bytes, 5, -9223372036854775807) != 5) { return 63; }
    if (sum_u8(bytes, 5, -9223372036854775807) != 5005) { return 64; }
    if (sum_own_bytes() != 516) { return 65; }
    return 0;
}
