// targets: linux,windows,kos
// expect-exit: 0
static u8 buf[64];
static int sink;

int stack_skew() {
    let x = 0;
    let p = &x;
    *p = sink;
    return ((int)p + 8) & 15;
}

void fill_seq(u8* b, int n) {
    let i = 0;
    while (i < n) {
        b[i] = (u8)(i & 255);
        i = i + 1;
    }
}

int fill_then_probe(int n) {
    fill_seq(buf, n);
    return stack_skew();
}

int one_saved(int a) {
    let r = stack_skew();
    if (r != 0) { return 1000; }
    return a + stack_skew();
}

int two_saved(int a, int b) {
    let r = stack_skew() + stack_skew();
    return a * 2 + b + r;
}

int three_saved(int a, int b, int c) {
    let r = stack_skew() + stack_skew();
    return a * 4 + b * 2 + c + r;
}

int many_args(int n, int a, int b, int c, int d, int e, int f, int g) {
    if (n == 0) { return a + b * 2 + c * 3 + d * 4 + e * 5 + f * 6 + g * 7 + stack_skew(); }
    let sub = many_args(n - 1, b, c, d, e, f, g, a);
    return sub * 2 + a + stack_skew();
}

int main() {
    if (stack_skew() != 0) { return 1; }
    if (fill_then_probe(64) != 0) { return 2; }
    if ((int)buf[0] != 0 || (int)buf[63] != 63) { return 3; }
    if (one_saved(7) != 7) { return 4; }
    if (two_saved(7, 3) != 17) { return 5; }
    if (three_saved(7, 3, 1) != 35) { return 6; }
    if (many_args(3, 1, 2, 3, 4, 5, 6, 7) != 801) { return 7; }
    return 0;
}
