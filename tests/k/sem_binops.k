// expect-exit: 0

static u32 g_u32_buf[8];

// All 16 binary ops with signed 8-byte rhs (both register-hot and stack-spilled),
// narrow rhs (u8, u16, u32, i32), and constant rhs (including power-of-2 & non-pow2).
int check_signed_binops(int rounds) {
    // 10 live locals so some rhs locals live in regs and some spill to stack.
    let s0 = 5;
    let s1 = 3;
    let s2 = -7;
    let s3 = 2;
    let s4 = 4;
    let s5 = 6;
    let s6 = 13;
    let s7 = -3;
    let s8 = 9;
    let s9 = 11;

    let nu8 = (u8)5;
    let nu16 = (u16)300;
    let nu32 = (u32)7;
    let ni32_pos = (i32)5;
    let ni32_neg = (i32)(-7);

    for (let i = 0; i < rounds; i += 1) {
        let a = -17 - i * 0;
        let p = 29;
        let q = -16;

        // --- Register/stack 8-byte local rhs (all 16 ops) ---
        if (a + s0 != -12) { return 1; }
        if (a + s7 != -20) { return 2; }
        if (a - s2 != -10) { return 3; }
        if (a - s9 != -28) { return 4; }
        if (a * s1 != -51) { return 5; }
        if (a * s8 != -153) { return 6; }
        if (a / s0 != -3) { return 7; }
        if (a / s7 != 5) { return 8; }
        if (a % s0 != -2) { return 9; }
        if (p % s6 != 3) { return 10; }
        if ((p & s6) != 13) { return 11; }
        if ((p | s5) != 31) { return 12; }
        if ((p ^ s8) != 20) { return 13; }
        if ((s1 << s3) != 12) { return 14; }
        if ((q >> s3) != -4) { return 15; }
        if ((s0 == s0) == false) { return 16; }
        if ((s0 == s1) == true) { return 17; }
        if ((s0 != s1) == false) { return 18; }
        if ((s2 < s0) == false) { return 19; }
        if ((s0 < s2) == true) { return 20; }
        if ((s2 <= s2) == false) { return 21; }
        if ((s0 <= s2) == true) { return 22; }
        if ((s0 > s2) == false) { return 23; }
        if ((s2 > s0) == true) { return 24; }
        if ((s2 >= s2) == false) { return 25; }
        if ((s2 >= s0) == true) { return 26; }

        // Keep all 10 locals live across the loop
        if (s4 + s5 + s6 + s7 + s8 + s9 != 40) { return 27; }

        // --- Narrow local rhs (u8, u16, u32, i32 positive & negative) ---
        if (a + (int)nu8 != -12) { return 28; }
        if (p + nu8 != 34) { return 29; }
        if (p - nu16 != -271) { return 30; }
        if (a * ni32_neg != 119) { return 31; }
        if (a / ni32_pos != -3) { return 32; }
        if (a % ni32_pos != -2) { return 33; }
        if ((p & nu32) != 5) { return 34; }
        if ((p | nu8) != 29) { return 35; }
        if ((p ^ nu8) != 24) { return 36; }
        if ((s1 << nu8) != 96) { return 37; }
        if ((q >> nu8) != -1) { return 38; }
        if ((a == ni32_neg) == true) { return 39; }
        if ((a != ni32_neg) == false) { return 40; }
        if ((a < ni32_neg) == false) { return 41; }
        if ((ni32_neg <= a) == true) { return 42; }
        if ((a > ni32_neg) == true) { return 43; }
        if ((ni32_neg >= a) == false) { return 44; }
        // Ensure zero-extension of u8 with bit 7 set (200) and u16 with bit 15 set (40000)
        let hi8 = (u8)200;
        let hi16 = (u16)40000;
        if (10 + hi8 != 210) { return 45; }
        if (10 + hi16 != 40010) { return 46; }

        // --- Constant rhs (all 16 ops, incl. pow2 & non-pow2) ---
        if (a + 5 != -12) { return 47; }
        if (a - 5 != -22) { return 48; }
        if (a * 8 != -136) { return 49; }
        if (a * 7 != -119) { return 50; }
        if (a / 5 != -3) { return 51; }
        if (a / 4 != -4) { return 52; }
        if (a % 5 != -2) { return 53; }
        if (a % 4 != -1) { return 54; }
        if ((p & 13) != 13) { return 55; }
        if ((p | 6) != 31) { return 56; }
        if ((p ^ 9) != 20) { return 57; }
        if ((s1 << 2) != 12) { return 58; }
        if ((s1 << 0) != 3) { return 59; }
        if ((q >> 2) != -4) { return 60; }
        if ((q >> 0) != -16) { return 61; }
        if ((a == -17) == false) { return 62; }
        if ((a != -17) == true) { return 63; }
        if ((a < -10) == false) { return 64; }
        if ((a <= -17) == false) { return 65; }
        if ((a > -20) == false) { return 66; }
        // Address-taken local as rhs must read live value from memory
        let addr_rhs = 7;
        let addr_p = &addr_rhs;
        *addr_p = 5 + (i & 1);
        if (a + addr_rhs != -17 + 5 + (i & 1)) { return 68; }
        if (p - addr_rhs != 29 - (5 + (i & 1))) { return 69; }
        if ((p > addr_rhs) == false) { return 70; }
    }
    return 0;
}

// All 16 binary ops in unsigned (u64) versions with high-bit values where
// unsigned differs from signed (/, %, >>, <, <=, >, >=).
int check_unsigned_binops(int rounds) {
    let u_two = (u64)2;
    let u_ten = (u64)10;
    let u_one = (u64)1;
    let u_mask = (u64)255;
    let u_hi = (u64)0 - (u64)1;
    let u_hi16 = (u64)0 - (u64)16;
    let nu8 = (u8)2;
    let nu16 = (u16)10;
    let nu32 = (u32)4;

    for (let i = 0; i < rounds; i += 1) {
        let a = u_hi;
        let b = u_hi16;

        // --- Local rhs (all 16 ops, unsigned) ---
        if (a + u_one != (u64)0) { return 1; }
        if (b - u_ten != (u64)0 - (u64)26) { return 2; }
        if (u_ten * u_two != (u64)20) { return 3; }
        // (2^64 - 1) / 2 = 2^63 - 1 = 9223372036854775807
        if (a / u_two != (u64)9223372036854775807) { return 4; }
        // (2^64 - 1) % 10 = 18446744073709551615 % 10 = 5
        if (a % u_ten != (u64)5) { return 5; }
        if ((a & u_mask) != (u64)255) { return 6; }
        if ((u_ten | u_one) != (u64)11) { return 7; }
        if ((u_ten ^ u_two) != (u64)8) { return 8; }
        if ((u_one << u_two) != (u64)4) { return 9; }
        // Logical shift right of 0xfffffffffffffff0 >> 2 = 0x3ffffffffffffffc
        if ((b >> u_two) != (u64)4611686018427387900) { return 10; }
        if ((a == u_hi) == false) { return 11; }
        if ((a != u_one) == false) { return 12; }
        if ((a < u_one) == true) { return 13; }
        if ((u_one < a) == false) { return 14; }
        if ((a <= u_one) == true) { return 15; }
        if ((a > u_one) == false) { return 16; }
        if ((u_one >= a) == true) { return 17; }

        // --- Narrow local rhs (unsigned lhs) ---
        if (a + nu8 != (u64)1) { return 18; }
        if (u_ten - nu8 != (u64)8) { return 19; }
        if (u_ten * nu32 != (u64)40) { return 20; }
        if (a / nu8 != (u64)9223372036854775807) { return 21; }
        if (a % nu16 != (u64)5) { return 22; }
        if ((a & nu8) != (u64)2) { return 23; }
        if ((u_one | nu8) != (u64)3) { return 24; }
        if ((u_ten ^ nu8) != (u64)8) { return 25; }
        if ((u_one << nu32) != (u64)16) { return 26; }
        if ((b >> nu8) != (u64)4611686018427387900) { return 27; }
        if ((u_ten == nu16) == false) { return 28; }
        if ((a != nu8) == false) { return 29; }
        if ((a < nu8) == true) { return 30; }
        if ((a <= nu8) == true) { return 31; }
        if ((a > nu8) == false) { return 32; }
        if ((a >= nu8) == false) { return 33; }

        // --- Constant rhs (unsigned lhs, incl. pow2 & non-pow2) ---
        if (a + 1 != (u64)0) { return 34; }
        if (b - 4 != (u64)0 - (u64)20) { return 35; }
        if (u_ten * 8 != (u64)80) { return 36; }
        if (u_ten * 7 != (u64)70) { return 37; }
        if (a / 2 != (u64)9223372036854775807) { return 38; }
        if (a / 10 != (u64)1844674407370955161) { return 39; }
        if (a % 8 != (u64)7) { return 40; }
        if (a % 10 != (u64)5) { return 41; }
        if ((a & 255) != (u64)255) { return 42; }
        if ((u_ten | 5) != (u64)15) { return 43; }
        if ((u_ten ^ 3) != (u64)9) { return 44; }
        if ((u_one << 3) != (u64)8) { return 45; }
        if ((b >> 2) != (u64)4611686018427387900) { return 46; }
        if ((u_ten == 10) == false) { return 47; }
        if ((a != 1) == false) { return 48; }
        if ((a < 1) == true) { return 49; }
        if ((a <= 1) == true) { return 50; }
        if ((a > 1) == false) { return 51; }
        if ((a >= 1) == false) { return 52; }
    }
    return 0;
}

int check_u32_ptr_arith(int rounds) {
    // Current K compiler behavior: pointer + and - are NOT scaled by element
    // size (unlike C); only indexing p[i] scales by sizeof(*p).
    // Thus for u32* p = &g_u32_buf[0], q = &g_u32_buf[3]:
    //   q - p == 12 (3 * 4 bytes, not 3 elements)
    //   p + 4 == &g_u32_buf[1] (byte offset +4)
    for (let i = 0; i < 8; i += 1) {
        g_u32_buf[i] = (u32)(100 + i * 11);
    }
    let p = &g_u32_buf[0];
    let q = &g_u32_buf[3];
    for (let i = 0; i < rounds; i += 1) {
        let diff = (int)(q - p);
        if (diff != 12) { return 1; }
        let step = 4;
        let p_plus_local = p + step;
        if (p_plus_local != &g_u32_buf[1]) { return 2; }
        if ((int)p_plus_local[0] != 111) { return 3; }

        let p_plus_const = p + 8;
        if (p_plus_const != &g_u32_buf[2]) { return 4; }
        if ((int)p_plus_const[0] != 122) { return 5; }

        let nstep = (u8)12;
        let p_plus_narrow = p + nstep;
        if (p_plus_narrow != q) { return 6; }
        if ((int)p_plus_narrow[0] != 133) { return 7; }
    }
    return 0;
}

int main() {
    if (check_signed_binops(6) != 0) { return 1; }
    if (check_unsigned_binops(6) != 0) { return 2; }
    if (check_u32_ptr_arith(6) != 0) { return 3; }
    return 0;
}
