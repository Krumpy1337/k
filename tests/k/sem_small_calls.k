// expect-exit: 0
// skip-asm: asm backend has no codegen for function addresses or call_fn

struct Box {
    int val;
    u32 tag;
}

static u32 g_u32[8];
static i32 g_i32[8];
static u8 g_u8[8];
static int g_log[16];
static int g_log_len;

// Tiny one-line helpers (candidates for inlining)
u32 get_u32(u32* p, int i) { return p[i]; }
i32 get_i32(i32* p, int i) { return p[i]; }
u8 get_u8(u8* p, int i) { return p[i]; }
int get_box_val(struct Box* b) { return b.val; }
int add_step(int a, int b) { return a + b; }
int mix4(int a, int b, int c, int d) { return a * 1000 + b * 100 + c * 10 + d; }

// Helpers using a param twice
int twice(int a) { return a + a; }
int combine_twice(int a, int b) { return a * 10 + a + b * 100 + b; }

// Side-effecting argument generator that logs call order
int log_arg(int tag) {
    let idx = g_log_len;
    g_log[idx] = tag;
    g_log_len = idx + 1;
    return tag * 3 + idx;
}

// Narrow parameter helper: u8 param narrows argument on entry
u8 f_u8(u8 a) { return a; }

// Signed 32-bit param helper & narrow-param binop helpers
i32 f_i32(i32 a) { return a; }
int sub_i32(int a, i32 b) { return a - b; }
int shl_u8(int a, u8 s) { return a << s; }
int div_i32(int a, i32 b) { return a / b; }

// Current K compiler behavior: return values are NOT narrowed on exit, so
// (int)h_u8(300) returns 300 (unlike C, which would narrow to 44).
u8 h_u8(int a) { return a; }

// Tiny helper whose address is taken and called indirectly (must remain emitted)
int indir_add(int a) { return a + 7; }

// Recursive helper (must not be mis-inlined)
int fact(int n) {
    if (n <= 1) { return 1; }
    return n * fact(n - 1);
}

int fib(int n) {
    if (n <= 1) { return n; }
    return fib(n - 1) + fib(n - 2);
}

int main() {
    for (let i = 0; i < 8; i += 1) {
        g_u32[i] = (u32)(100 + i * 10);
        g_i32[i] = (i32)(-20 - i * 3);
        g_u8[i] = (u8)(200 + i);
    }

    // Check 1: tiny getters and arithmetic helpers in a hot loop
    struct Box box;
    box.val = 42;
    box.tag = (u32)9;
    let sum = 0;
    for (let i = 0; i < 8; i += 1) {
        let a = (int)get_u32(g_u32, i);
        let b = (int)get_i32(g_i32, i);
        let c = (int)get_u8(g_u8, i);
        let d = get_box_val(&box);
        if (a != 100 + i * 10) { return 1; }
        if (b != -20 - i * 3) { return 2; }
        if (c != 200 + i) { return 3; }
        if (d != 42) { return 4; }
        sum = add_step(sum, add_step(a, b));
        // Verify 4-arg param slot ordering
        if (mix4(1, 2, 3, i) != 1230 + i) { return 5; }
    }
    // sum_{i=0..7} (80 + 7*i) = 640 + 7*28 = 836
    if (sum != 836) { return 6; }

    // Check 2: helper using param twice with side-effecting args (once, left-to-right)
    for (let r = 0; r < 5; r += 1) {
        g_log_len = 0;
        let v1 = twice(log_arg(4));
        // log_arg(4) runs once: idx=0, returns 4*3 + 0 = 12 -> twice(12) = 24
        if (g_log_len != 1) { return 7; }
        if (g_log[0] != 4) { return 8; }
        if (v1 != 24) { return 9; }

        g_log_len = 0;
        let v2 = combine_twice(log_arg(2), log_arg(5));
        // Left-to-right:
        //   arg0 = log_arg(2): idx=0, g_log[0]=2, ret=6
        //   arg1 = log_arg(5): idx=1, g_log[1]=5, ret=16
        // combine_twice(6, 16) = 6*11 + 16*101 = 66 + 1616 = 1682
        if (g_log_len != 2) { return 10; }
        if (g_log[0] != 2 || g_log[1] != 5) { return 11; }
        if (v2 != 1682) { return 12; }
    }

    // Check 3: u8 f_u8(u8 a) called as f_u8(x + x) with x = 200 -> 144,
    // plus narrow-param binop helpers (signed/unsigned rhs in inlined body)
    for (let r = 0; r < 6; r += 1) {
        let x = 200;
        if ((int)f_u8(x + x) != 144) { return 13; }
        let y = 2147483647 + 1;
        if ((int)f_i32(y) != -2147483648) { return 14; }
        if (sub_i32(10, (i32)(-5)) != 15) { return 21; }
        if (shl_u8(3, (u8)4) != 48) { return 22; }
        if (div_i32(-21, (i32)4) != -5) { return 23; }
    }

    // Check 4: u8 h_u8(int a) { return a; } -> (int)h_u8(300) == 300 (current K behavior)
    for (let r = 0; r < 6; r += 1) {
        let arg = 300 + r;
        if ((int)h_u8(arg) != 300 + r) { return 15; }
    }

    // Check 5: helper whose address is taken and called both directly & indirectly
    let fp = indir_add;
    for (let r = 0; r < 6; r += 1) {
        let d = indir_add(r * 10);
        let ind = (int)call_fn(fp, r * 10);
        if (d != r * 10 + 7) { return 16; }
        if (ind != r * 10 + 7) { return 17; }
    }

    // Check 6: recursive helpers
    for (let r = 0; r < 4; r += 1) {
        if (fact(6) != 720) { return 18; }
        if (fact(0) != 1) { return 19; }
        if (fib(10) != 55) { return 20; }
    }

    return 0;
}
