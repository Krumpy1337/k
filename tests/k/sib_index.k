// targets: linux,windows,krumpyos
// expect-exit: 0
// expect-fn-max-bytes: sum_widths 230
static u8 b8[16];
static u16 b16[16];
static u32 b32[16];
static u64 b64[16];
static i32 s32[16];

struct Pair {
    u32 lo;
    u32 hi;
}

static struct Pair pairs[4];

int touch(int v) {
    return v;
}

int sum_widths(u8* p8, u16* p16, u32* p32, u64* p64, i32* q32, int n) {
    let acc = 0;
    let i = 0;
    while (i < n) {
        acc = acc + (int)p8[i] + (int)p16[i] + (int)p32[i] + (int)(p64[i] >> (u64)32) + (int)q32[i];
        i = i + 1;
    }
    return acc;
}

int sum_signed(i32* q, int n) {
    let acc = 0;
    let i = 0;
    while (i < n) {
        acc = acc + (int)q[i];
        i = i + 1;
    }
    return acc;
}

void fill(u8* p8, u16* p16, u32* p32, u64* p64, i32* q32, int n) {
    let i = 0;
    while (i < n) {
        p8[i] = (u8)(i + 250);
        p16[i] = (u16)(i + 65530);
        p32[i] = (u32)(i * 3 + 1);
        p64[i] = (u64)i * (u64)4294967296;
        q32[i] = (i32)(0 - i - 1);
        i = i + 1;
    }
}

int r12_r13(u32* p, int n) {
    let k = 0;
    let j = 0;
    let q = p;
    let t = 0;
    while (k < n) {
        k = k + 1;
        k = k + 0;
        k = k + 0;
        j = k - 1;
        j = j + 0;
        q[j] = q[j] + (u32)5;
        t = t + (int)q[j];
    }
    return t + touch(0);
}

int addr_and_fields(u32* p, struct Pair* ps, int n) {
    let i = 0;
    let s = 0;
    while (i < n) {
        let a = &p[i];
        *a = *a + (u32)1;
        ps[i].lo = (u32)i;
        ps[i].hi = (u32)(i * 2);
        s = s + (int)ps[i].lo + (int)ps[i].hi;
        p[i] += (u32)10;
        i = i + 1;
    }
    return s;
}

int main() {
    fill(&b8[0], &b16[0], &b32[0], &b64[0], &s32[0], 8);
    if ((int)b8[7] != 1) { return 1; }
    if ((int)b16[7] != 1) { return 2; }
    if ((int)b32[7] != 22) { return 3; }
    if (b64[1] != (u64)4294967296) { return 4; }
    if ((int)s32[2] != -3) { return 5; }
    let sw = sum_widths(&b8[0], &b16[0], &b32[0], &b64[0], &s32[0], 6);
    let want = (250 + 251 + 252 + 253 + 254 + 255) + (65530 + 65531 + 65532 + 65533 + 65534 + 65535) + (1 + 4 + 7 + 10 + 13 + 16) + 15 - 21;
    if (sw != want) { return 6; }
    if (sum_signed(&s32[0], 5) != -15) { return 11; }
    if (r12_r13(&b32[0], 4) != (6 + 9 + 12 + 15)) { return 7; }
    if (addr_and_fields(&b32[0], &pairs[0], 4) != 18) { return 8; }
    if ((int)b32[0] != 17 || (int)b32[3] != 26) { return 9; }
    if ((int)pairs[3].hi != 6) { return 10; }
    return 0;
}
