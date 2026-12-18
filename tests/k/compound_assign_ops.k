// expect-exit: 42
struct Box {
    int v;
}

static int g;

int apply(int* p, int start) {
    *p = start;
    *p += 10;
    *p -= 3;
    *p *= 6;
    *p /= 4;
    *p %= 7;
    *p &= 6;
    *p |= 8;
    *p ^= 3;
    *p <<= 2;
    *p >>= 1;
    return *p;
}

int main() {
    let local = 0;
    let r1 = apply(&local, 5);
    local = 5;
    local += 10; local -= 3; local *= 6; local /= 4; local %= 7;
    local &= 6; local |= 8; local ^= 3; local <<= 2; local >>= 1;
    g = 5;
    g += 10; g -= 3; g *= 6; g /= 4; g %= 7;
    g &= 6; g |= 8; g ^= 3; g <<= 2; g >>= 1;
    struct Box b;
    b.v = 5;
    b.v += 10; b.v -= 3; b.v *= 6; b.v /= 4; b.v %= 7;
    b.v &= 6; b.v |= 8; b.v ^= 3; b.v <<= 2; b.v >>= 1;
    struct Box arr;
    let p = &arr.v;
    let i = 0;
    p[i] = 5;
    p[i] += 10; p[i] -= 3; p[i] *= 6; p[i] /= 4; p[i] %= 7;
    p[i] &= 6; p[i] |= 8; p[i] ^= 3; p[i] <<= 2; p[i] >>= 1;
    if (r1 != 30) { return 1; }
    if (local != 30) { return 2; }
    if (g != 30) { return 3; }
    if (b.v != 30) { return 4; }
    if (p[i] != 30) { return 5; }
    return r1 + 12;
}
