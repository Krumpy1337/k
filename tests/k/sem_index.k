// expect-exit: 0

// Tests indexed loads/stores at widths 1, 2, 4, 8, signed loads (i32, int),
// &p[i], struct array p[i].f, compound ops on p[i], u32* RMW loop, and
// functions with 6+ pointer/index locals active at once (exercising r12/r13).
// Note: K has no i8 or i16 types.

struct Item {
    u8 tag;
    u16 flags;
    i32 delta;
    u64 total;
}

static u8 g_u8[16];
static u16 g_u16[16];
static u32 g_u32[16];
static i32 g_i32[16];
static u64 g_u64[16];
static int g_i64[16];
static struct Item g_items[8];

static u8 g_a8[8];
static u16 g_a16[8];
static u32 g_a32[8];
static i32 g_ai32[8];
static u64 g_a64[8];
static int g_ai64[8];

// Check 1: stores & loads at every width (1, 2, 4, 8), checking zero/sign extension
// and verifying adjacent elements are never overwritten.
int check_widths_and_signs(u8* p8, u16* p16, u32* p32, i32* pi32, u64* p64, int* pi64, int n) {
    for (let pass = 0; pass < 4; pass += 1) {
        for (let i = 0; i < n; i += 1) {
            p8[i] = (u8)(240 + i + pass);
            p16[i] = (u16)(65500 + i * 3 + pass);
            p32[i] = (u32)(4294967200 + i * 7 + pass);
            pi32[i] = (i32)(-1000 - i * 17 - pass);
            p64[i] = (u64)1000000000000 + (u64)(i * 11 + pass);
            pi64[i] = -5000000000 - i * 13 - pass;
        }
        // Extreme negative i32 value at index 0
        pi32[0] = (i32)(-2147483648);

        for (let i = 0; i < n; i += 1) {
            let v8 = p8[i];
            if ((int)v8 != ((240 + i + pass) & 255)) { return 1; }

            let v16 = p16[i];
            if ((int)v16 != ((65500 + i * 3 + pass) & 65535)) { return 2; }

            let v32 = p32[i];
            if ((u64)v32 != (u64)(4294967200 + i * 7 + pass)) { return 3; }

            let vi32 = pi32[i];
            if (i == 0) {
                if (vi32 >= (i32)0) { return 4; }
                if ((int)vi32 != -2147483648) { return 5; }
            } else {
                if (vi32 >= (i32)0) { return 6; }
                if ((int)vi32 != -1000 - i * 17 - pass) { return 7; }
            }

            let v64 = p64[i];
            if (v64 != (u64)1000000000000 + (u64)(i * 11 + pass)) { return 8; }

            let vi64 = pi64[i];
            if (vi64 >= 0) { return 9; }
            if (vi64 != -5000000000 - i * 13 - pass) { return 10; }
        }
    }
    return 0;
}

// Check 2: &p[i] at widths 1, 2, 4, 8
int check_addr_of_index(u8* p8, u16* p16, u32* p32, u64* p64, int n) {
    for (let i = 0; i < n; i += 1) {
        let e8 = &p8[i];
        let e16 = &p16[i];
        let e32 = &p32[i];
        let e64 = &p64[i];

        if ((int)e8 - (int)&p8[0] != i) { return 1; }
        if ((int)e16 - (int)&p16[0] != i * 2) { return 2; }
        if ((int)e32 - (int)&p32[0] != i * 4) { return 3; }
        if ((int)e64 - (int)&p64[0] != i * 8) { return 4; }

        *e8 = (u8)(i + 10);
        *e16 = (u16)(i + 2000);
        *e32 = (u32)(i + 300000);
        *e64 = (u64)(i + 4000000);
    }
    for (let i = 0; i < n; i += 1) {
        if ((int)p8[i] != i + 10) { return 5; }
        if ((int)p16[i] != i + 2000) { return 6; }
        if ((int)p32[i] != i + 300000) { return 7; }
        if ((int)p64[i] != i + 4000000) { return 8; }
    }
    return 0;
}

// Check 3: struct array p[i].f reads and writes in a hot loop
int check_struct_array(struct Item* items, int n) {
    for (let pass = 0; pass < 4; pass += 1) {
        for (let i = 0; i < n; i += 1) {
            items[i].tag = (u8)(100 + i + pass);
            items[i].flags = (u16)(40000 + i * 5 + pass);
            items[i].delta = (i32)(-50 - i * 7 - pass);
            items[i].total = (u64)(90000 + i * 100 + pass);
        }
        for (let i = 0; i < n; i += 1) {
            if ((int)items[i].tag != 100 + i + pass) { return 1; }
            if ((int)items[i].flags != 40000 + i * 5 + pass) { return 2; }
            if ((int)items[i].delta != -50 - i * 7 - pass) { return 3; }
            if ((int)items[i].total != 90000 + i * 100 + pass) { return 4; }
        }
    }
    return 0;
}

// Check 4: compound assignments (+= -= *= /= %= &= |= ^= <<= >>=) on p[i]
int check_compound_indexed(int* pi, u32* pu, u8* pb, int n) {
    for (let i = 0; i < n; i += 1) {
        pi[i] = 5;
        pi[i] += 10;
        pi[i] -= 3;
        pi[i] *= 6;
        pi[i] /= 4;
        pi[i] %= 7;
        pi[i] &= 6;
        pi[i] |= 8;
        pi[i] ^= 3;
        pi[i] <<= 2;
        pi[i] >>= 1;
        if (pi[i] != 30) { return 1; }

        pu[i] = (u32)(100 + i);
        pu[i] += (u32)50;
        pu[i] -= (u32)20;
        pu[i] ^= (u32)15;
        let expect_u = (100 + i + 50 - 20) ^ 15;
        if ((int)pu[i] != expect_u) { return 2; }

        pb[i] = (u8)250;
        pb[i] += (u8)(10 + i);
        if ((int)pb[i] != ((260 + i) & 255)) { return 3; }
    }
    return 0;
}

// Check 5: u32* read-modify-write loop over multiple passes
int check_u32_rmw(u32* p, int n) {
    for (let i = 0; i < n; i += 1) {
        p[i] = (u32)(i + 1);
    }
    for (let round = 0; round < 5; round += 1) {
        for (let i = 0; i < n; i += 1) {
            let v = p[i];
            p[i] = v * (u32)3 + (u32)(i + round);
        }
    }
    // Verify against independent scalar recurrence
    for (let i = 0; i < n; i += 1) {
        let ref = (u32)(i + 1);
        for (let round = 0; round < 5; round += 1) {
            ref = ref * (u32)3 + (u32)(i + round);
        }
        if (p[i] != ref) { return 1; }
    }
    return 0;
}

// Helper to prevent inlining/leaf classification so callee-saved r12/r13 are
// allocated to base and index locals in check_many_ptrs_nonleaf.
int sink(int x) {
    return x + 1;
}

// Check 6: leaf function with 6 pointer locals + 2 index locals (8 total) hot in a loop.
int check_many_ptrs_leaf(int n) {
    let p0 = g_a8;
    let p1 = g_a16;
    let p2 = g_a32;
    let p3 = g_ai32;
    let p4 = g_a64;
    let p5 = g_ai64;
    let idx_f = 0;
    let idx_r = n - 1;
    let acc = 0;

    while (idx_f < n) {
        p0[idx_f] = (u8)(idx_f + 1);
        p1[idx_f] = (u16)(idx_f * 10 + 2);
        p2[idx_f] = (u32)(idx_f * 100 + 3);
        p3[idx_r] = (i32)(-10 - idx_f);
        p4[idx_r] = (u64)(idx_f * 1000 + 5);
        p5[idx_f] = -20 - idx_r;
        idx_f += 1;
        idx_r -= 1;
    }

    idx_f = 0;
    idx_r = n - 1;
    while (idx_f < n) {
        acc += (int)p0[idx_f] + (int)p1[idx_f] + (int)p2[idx_f];
        acc += (int)p3[idx_r] + (int)p4[idx_r] + p5[idx_f];
        idx_f += 1;
        idx_r -= 1;
    }
    return acc;
}

// Check 7: non-leaf function with 6 pointer locals + 2 index locals hot in a loop,
// ensuring callee-saved registers (rbx, r12, r13, r14, r15) are used as SIB base & index.
int check_many_ptrs_nonleaf(int n) {
    let p0 = g_a8;
    let p1 = g_a16;
    let p2 = g_a32;
    let p3 = g_ai32;
    let p4 = g_a64;
    let p5 = g_ai64;
    let i = 0;
    let j = n - 1;
    let acc = 0;

    while (i < n) {
        let sum = (int)p0[i] + (int)p1[i] + (int)p2[i] + (int)p3[j] + (int)p4[j] + p5[i];
        acc += sink(sum) - 1;
        i += 1;
        j -= 1;
    }
    return acc;
}

int main() {
    if (check_widths_and_signs(g_u8, g_u16, g_u32, g_i32, g_u64, g_i64, 12) != 0) { return 1; }
    if (check_addr_of_index(g_u8, g_u16, g_u32, g_u64, 12) != 0) { return 2; }
    if (check_struct_array(g_items, 8) != 0) { return 3; }
    if (check_compound_indexed(g_i64, g_u32, g_u8, 10) != 0) { return 4; }
    if (check_u32_rmw(g_u32, 12) != 0) { return 5; }

    for (let r = 0; r < 4; r += 1) {
        // n = 8:
        // p0: sum(1..8) = 36
        // p1: sum(10*k+2, k=0..7) = 280 + 16 = 296
        // p2: sum(100*k+3, k=0..7) = 2800 + 24 = 2824
        // p3[j] = -10 - k: sum = -80 - 28 = -108
        // p4[j] = 1000*k + 5: sum = 28000 + 40 = 28040
        // p5[k] = -20 - (7-k): sum = -160 - 28 = -188
        // total = 36 + 296 + 2824 - 108 + 28040 - 188 = 30900
        if (check_many_ptrs_leaf(8) != 30900) { return 6; }
        if (check_many_ptrs_nonleaf(8) != 30900) { return 7; }
    }

    return 0;
}
