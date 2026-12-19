// expect-exit: 0

// Tests narrow locals (u8, char, u16, u32, i32, bool) in hot loops and params.
// Note: K has no i8 or i16 types (char is 1-byte unsigned).

int check_u8_wrap(int rounds) {
    let x = (u8)255;
    let y = (u8)0;
    let z = (u8)200;
    for (let i = 0; i < rounds; i += 1) {
        x = (u8)255;
        x = x + (u8)1;
        if ((int)x != 0) { return 1; }

        y = (u8)0;
        y = y - (u8)1;
        if ((int)y != 255) { return 2; }

        z = (u8)200;
        z = z + (u8)200;
        if ((int)z != 144) { return 3; }

        // Ensure high bits never leak when incrementing across 256
        let c = (u8)(250 + i);
        c = c + (u8)10;
        if ((int)c != ((260 + i) & 255)) { return 4; }

        // Literal + 1 / += 1 must still wrap (guards local-inc size==8 check)
        let d = (u8)255;
        d += 1;
        if ((int)d != 0) { return 5; }
    }
    return 0;
}

int check_char_unsigned(int rounds) {
    // In K, char is 1-byte unsigned (ty_is_signed(ty_char()) == false).
    let c = (char)255;
    for (let i = 0; i < rounds; i += 1) {
        c = (char)255;
        c = c + (char)1;
        if ((int)c != 0) { return 1; }
        c = (char)(200 + i);
        if ((int)c != 200 + i) { return 2; }
    }
    return 0;
}

int check_u16_wrap(int rounds) {
    let x = (u16)65535;
    let y = (u16)0;
    let z = (u16)40000;
    for (let i = 0; i < rounds; i += 1) {
        x = (u16)65535;
        x = x + (u16)1;
        if ((int)x != 0) { return 1; }

        y = (u16)0;
        y = y - (u16)1;
        if ((int)y != 65535) { return 2; }

        z = (u16)40000;
        z = z + (u16)30000;
        if ((int)z != 4464) { return 3; }

        let w = (u16)(65530 + i);
        w = w + (u16)12;
        if ((int)w != ((65542 + i) & 65535)) { return 4; }

        let inc16 = (u16)65535;
        inc16 += 1;
        if ((int)inc16 != 0) { return 5; }
    }
    return 0;
}

int check_u32_wrap(int rounds) {
    let x = (u32)4294967295;
    let y = (u32)0;
    let z = (u32)3000000000;
    for (let i = 0; i < rounds; i += 1) {
        x = (u32)4294967295;
        x = x + (u32)1;
        if ((u64)x != (u64)0) { return 1; }

        y = (u32)0;
        y = y - (u32)1;
        if ((u64)y != (u64)4294967295) { return 2; }

        z = (u32)3000000000;
        z = z + (u32)2000000000;
        if ((u64)z != (u64)705032704) { return 3; }

        let w = (u32)(4294967290 + i);
        w = w + (u32)10;
        if ((int)w != 4 + i) { return 4; }

        let inc32 = (u32)4294967295;
        inc32 += 1;
        if ((u64)inc32 != (u64)0) { return 5; }
    }
    return 0;
}

int check_i32_sign_and_overflow(int rounds) {
    let max32 = (i32)2147483647;
    let neg = (i32)(-5);
    for (let i = 0; i < rounds; i += 1) {
        max32 = (i32)2147483647;
        max32 = max32 + (i32)1;
        if (max32 >= (i32)0) { return 1; }
        if ((int)max32 != -2147483648) { return 2; }

        // Wrap back from INT32_MIN to INT32_MAX
        max32 = max32 - (i32)1;
        if ((int)max32 != 2147483647) { return 3; }

        // Negative i32 sign-extends to 64-bit int and stays negative
        neg = (i32)(-10 - i);
        if (neg >= (i32)0) { return 4; }
        if ((int)neg != -10 - i) { return 5; }
        if ((int)(neg / (i32)3) != (-10 - i) / 3) { return 6; }

        // Assigning unsigned bit-31 value into i32 sign-extends to negative
        let hi = (i32)(2147483648 + i);
        if (hi >= (i32)0) { return 7; }
        if ((int)hi != -2147483648 + i) { return 8; }

        // Literal += 1 must still overflow to INT32_MIN (guards local-inc size==8)
        let inc_s = (i32)2147483647;
        inc_s += 1;
        if (inc_s >= (i32)0) { return 9; }
        if ((int)inc_s != -2147483648) { return 10; }
    }
    return 0;
}

bool take_bool_param(bool b) {
    let acc = false;
    for (let i = 0; i < 4; i += 1) {
        acc = b;
    }
    return acc;
}

int check_bool_low_byte(int rounds) {
    // Current K semantics: storing an int into a bool local or bool param
    // keeps only the low byte (1-byte store + movzx load), so 256 (bit 8 set,
    // low byte 0) becomes false, while 257 (low byte 1) is truthy.
    // An explicit (bool)256 cast emits cmp+setne and produces true.
    let b = true;
    let c = false;
    for (let i = 0; i < rounds; i += 1) {
        let v256 = 256 * (i + 1);
        b = v256;
        if (b) { return 1; }
        if ((int)b != 0) { return 2; }

        let v257 = 256 * (i + 1) + 1;
        b = v257;
        if (!b) { return 3; }
        if ((int)b != 1) { return 4; }

        // Explicit cast normalizes any non-zero value to 1 (true)
        c = (bool)v256;
        if (!c) { return 5; }
        if ((int)c != 1) { return 6; }

        // Same low-byte behavior for bool param
        if (take_bool_param(v256)) { return 7; }
        if (!take_bool_param(v257)) { return 8; }
    }
    return 0;
}

// Narrow params in registers (first 5) and mutated in a hot loop.
int narrow_reg_params(u8 a, u16 b, u32 c, i32 d, bool f) {
    let sum = 0;
    for (let i = 0; i < 5; i += 1) {
        a = a + (u8)1;
        b = b + (u16)1;
        c = c + (u32)1;
        d = d + (i32)1;
        if (f) {
            sum += (int)a + (int)b + (int)c + (int)d;
        } else {
            sum -= (int)a + (int)b + (int)c + (int)d;
        }
    }
    return sum;
}

// 8 narrow params so params 7 & 8 arrive on the stack on Linux x86-64.
int narrow_stack_params(u8 p0, u16 p1, u32 p2, i32 p3, bool p4, u8 p5, u16 p6, i32 p7) {
    let acc = 0;
    for (let i = 0; i < 4; i += 1) {
        p0 = p0 + (u8)1;
        p1 = p1 + (u16)1;
        p2 = p2 + (u32)1;
        p3 = p3 + (i32)1;
        p5 = p5 + (u8)1;
        p6 = p6 + (u16)1;
        p7 = p7 + (i32)1;
        if (p4) {
            acc += (int)p0 + (int)p1 + (int)p2 + (int)p3 + (int)p5 + (int)p6 + (int)p7;
        }
    }
    return acc;
}

int main() {
    if (check_u8_wrap(6) != 0) { return 1; }
    if (check_char_unsigned(6) != 0) { return 2; }
    if (check_u16_wrap(6) != 0) { return 3; }
    if (check_u32_wrap(6) != 0) { return 4; }
    if (check_i32_sign_and_overflow(6) != 0) { return 5; }
    if (check_bool_low_byte(6) != 0) { return 6; }

    // Check 7: narrow register params wrapping across boundaries
    for (let r = 0; r < 4; r += 1) {
        // a starts at 254 -> 255, 0, 1, 2, 3 (sum=261)
        // b starts at 65534 -> 65535, 0, 1, 2, 3 (sum=65541)
        // c starts at 4294967294 -> 4294967295, 0, 1, 2, 3 (sum=4294967301)
        // d starts at 2147483646 -> 2147483647, -2147483648, -2147483647, -2147483646, -2147483645
        //   sum(d) = 2147483647 - 2147483648 - 2147483647 - 2147483646 - 2147483645 = -6442450939
        // Total = 261 + 65541 + 4294967301 - 6442450939 = -2147417836
        let got_t = narrow_reg_params((u8)254, (u16)65534, (u32)4294967294, (i32)2147483646, true);
        if (got_t != -2147417836) { return 7; }
        let got_f = narrow_reg_params((u8)254, (u16)65534, (u32)4294967294, (i32)2147483646, false);
        if (got_f != 2147417836) { return 8; }
        // Passing 256 to bool param -> low byte 0 -> false branch
        let got_256 = narrow_reg_params((u8)254, (u16)65534, (u32)4294967294, (i32)2147483646, 256);
        if (got_256 != 2147417836) { return 9; }
    }

    // Check 8: narrow stack params (p6=u16, p7=i32 on stack)
    for (let r = 0; r < 4; r += 1) {
        // p0: 255 -> 0,1,2,3 (sum 6)
        // p1: 65535 -> 0,1,2,3 (sum 6)
        // p2: 4294967295 -> 0,1,2,3 (sum 6)
        // p3: -2 -> -1,0,1,2 (sum 2)
        // p5: 254 -> 255,0,1,2 (sum 258)
        // p6: 65534 -> 65535,0,1,2 (sum 65538)
        // p7: 2147483647 -> -2147483648,-2147483647,-2147483646,-2147483645 (sum -8589934586)
        // total = 6+6+6+2+258+65538 - 8589934586 = -8589868770
        let got = narrow_stack_params(
            (u8)255, (u16)65535, (u32)4294967295, (i32)(-2), true,
            (u8)254, (u16)65534, (i32)2147483647
        );
        if (got != -8589868770) { return 10; }
        // Out-of-range int arguments passed to narrow reg & stack params must
        // normalize to the parameter width/sign on entry.
        let got_wide = narrow_stack_params(
            511, 131071, 4294967295 + 4294967296, -2, 257,
            510, 131070, 2147483647
        );
        if (got_wide != -8589868770) { return 11; }
    }

    return 0;
}
