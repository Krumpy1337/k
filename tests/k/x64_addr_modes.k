// targets: linux,windows,kos
// expect-exit: 0
struct Wide {
    int a;
    int gap1;
    int gap2;
    int gap3;
    int gap4;
    int gap5;
    int gap6;
    int gap7;
    int gap8;
    int gap9;
    int gap10;
    int gap11;
    int gap12;
    int gap13;
    int gap14;
    int gap15;
    int far;
    u8 b;
    u16 w;
    u32 d;
    i32 s;
}

static struct Wide g_wide;
static u8 g_byte;
static u16 g_half;
static i32 g_signed;

int touch(struct Wide* p, struct Wide* q, struct Wide* r, struct Wide* s, struct Wide* t) {
    p.a = 1;
    p.far = p.a + 1;
    q.b = (u8)300;
    q.w = (u16)70000;
    r.d = (u32)4294967297;
    r.s = (i32)2147483648;
    s.far = s.far + 5;
    t.a = t.a + p.far;
    let sum = 0;
    let i = 0;
    while (i < 3) {
        sum += p.far + (int)q.b + (int)q.w + (int)r.d + (int)r.s + s.far + t.a;
        s.far += 1;
        i += 1;
    }
    return sum;
}

int main() {
    struct Wide x;
    x.a = 0;
    x.far = 0;
    if (touch(&x, &x, &x, &x, &x) != 3 * (44 + 4464 + 1 - 2147483648 + 8) + 2 * (7 + 8 + 9)) { return 1; }
    g_wide.far = 10;
    g_wide.s = (i32)-4;
    g_wide.far = g_wide.far + (int)g_wide.s;
    if (g_wide.far != 6) { return 2; }
    g_byte = (u8)511;
    g_half = (u16)(65536 + 9);
    g_signed = (i32)-7;
    if ((int)g_byte != 255 || (int)g_half != 9 || (int)g_signed != -7) { return 3; }
    return 0;
}
