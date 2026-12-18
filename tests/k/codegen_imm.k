// expect-exit: 42
int pick(bool c, int z) {
    if (c) {
        return z + 1;
    }
    return z + 2;
}

int check_pow2(u64 x, u64 d8, u64 d1) {
    if (x / 8 != x / d8) { return 1; }
    if (x % 8 != x % d8) { return 2; }
    if (x * 8 != x * d8) { return 3; }
    if (x * 1 != x * d1) { return 4; }
    if (x / 1 != x / d1) { return 5; }
    if (x % 1 != x % d1) { return 6; }
    if (x % 1 != (u64)0) { return 7; }
    return 0;
}

int check_wide(u64 x, u64 p32, u64 p40, u64 lo32, u64 bit31) {
    if (x % 4294967296 != x % p32) { return 11; }
    if (x % 1099511627776 != x % p40) { return 12; }
    if (x / 1099511627776 != x / p40) { return 13; }
    if ((x & 4294967295) != (x & lo32)) { return 14; }
    if ((x | 2147483648) != (x | bit31)) { return 15; }
    let low = x & lo32;
    if (!(low == 4294967289)) { return 16; }
    if (x == 4294967295) { return 17; }
    return 0;
}

int check_shift(u64 x, int s, int zero, int s63) {
    if (x << 0 != x << zero) { return 21; }
    if (x >> 0 != x >> zero) { return 22; }
    if (x << 63 != x << s63) { return 23; }
    if (x >> 63 != x >> s63) { return 24; }
    if (s >> 63 != s >> s63) { return 25; }
    if (s >> 63 != -1) { return 26; }
    if (s << 63 != s << s63) { return 27; }
    if (s * 8 != s * (zero + 8)) { return 28; }
    if (s / 4 != s / (zero + 4)) { return 29; }
    if (s % 4 != s % (zero + 4)) { return 30; }
    return 0;
}

int check_cmp(int a, int b) {
    let n = 0;
    let i = 0;
    while (i < 10) {
        i = i + 1;
        if (i > -5) { n = n + 1; }
    }
    if (n != 10) { return 31; }
    if ((int)(a == 5) + (int)(b == 0) != 2) { return 32; }
    if ((a == 5) != (b == 0)) { return 33; }
    if (pick(a == 5, 0) != 1) { return 34; }
    if (pick(a < 3, 0) != 2) { return 35; }
    let t = (int)(a > 4) * 0;
    if (t != 0) { return 36; }
    return 0;
}

int check_ops(int a, int seven) {
    if (a + 100 != a + (seven * 0 + 100)) { return 41; }
    if (a - 1000 != a - (seven * 0 + 1000)) { return 42; }
    if (a * 7 != a * seven) { return 43; }
    if (a * 300 != a * (seven * 0 + 300)) { return 44; }
    if ((a & 6) != (a & (seven - 1))) { return 45; }
    if ((a ^ 7) != (a ^ seven)) { return 46; }
    if ((a | -2) != (a | (0 - 2))) { return 47; }
    if (a + 5000000000 != a + (seven * 0 + 5000000000)) { return 48; }
    let k = 0;
    let j = 0;
    while (j < 3) {
        k = k + 4294967296;
        j = j + 1;
    }
    if (k != 12884901888) { return 49; }
    return 0;
}

int main() {
    let big = (u64)0 - (u64)7;
    let r = check_pow2(big, (u64)8, (u64)1);
    if (r != 0) { return r; }
    r = check_pow2((u64)12345, (u64)8, (u64)1);
    if (r != 0) { return r; }
    r = check_wide(big, (u64)4294967296, (u64)1099511627776, (u64)4294967295, (u64)2147483648);
    if (r != 0) { return r; }
    r = check_shift(big, -3, 0, 63);
    if (r != 0) { return r; }
    r = check_cmp(5, 0);
    if (r != 0) { return r; }
    r = check_ops(-77, 7);
    if (r != 0) { return r; }
    return 42;
}
