// expect-exit: 0

// Tests all six comparisons (== != < <= > >=) as if, while, and for conditions
// with RHS as an 8-byte local, a narrow local (u8/u16/u32/i32), and a constant,
// in both signed and unsigned versions, including negative & high-bit values.

int check_if_signed(int rounds) {
    let l_neg = -5;
    let l_zero = 0;
    let l_pos = 7;
    // Extra locals to pressure register allocation so some rhs locals spill
    let pad0 = 1;
    let pad1 = 2;
    let pad2 = 3;
    let pad3 = 4;
    let pad4 = 5;
    let l_spill = -10;

    let nu8 = (u8)7;
    let nu16 = (u16)7;
    let nu32 = (u32)7;
    let ni32_neg = (i32)(-5);
    let addr_v = -5;
    let ap = &addr_v;
    *ap = -5;

    for (let i = 0; i < rounds; i += 1) {
        let x = -5;
        let y = 7;

        // --- 8-byte local rhs (both hot and spilled, plus addr-taken) ---
        if (x == l_neg) { } else { return 1; }
        if (x == l_pos) { return 2; }
        if (x != l_pos) { } else { return 3; }
        if (x != l_neg) { return 4; }
        if (x < l_zero) { } else { return 5; }
        if (l_zero < x) { return 6; }
        if (l_spill < x) { } else { return 7; }
        if (x <= l_neg) { } else { return 8; }
        if (l_pos <= l_neg) { return 9; }
        if (l_zero > x) { } else { return 10; }
        if (x > l_zero) { return 11; }
        if (x >= l_neg) { } else { return 12; }
        if (l_spill >= x) { return 13; }
        if (x == addr_v) { } else { return 14; }
        if (x < addr_v) { return 15; }

        // --- narrow local rhs ---
        if (y == nu8) { } else { return 16; }
        if (x == nu8) { return 17; }
        if (x != nu16) { } else { return 18; }
        if (y != nu32) { return 19; }
        if (x < nu8) { } else { return 20; }
        if (y < ni32_neg) { return 21; }
        if (x <= ni32_neg) { } else { return 22; }
        if (y <= ni32_neg) { return 23; }
        if (y > ni32_neg) { } else { return 24; }
        if (x > nu16) { return 25; }
        if (x >= ni32_neg) { } else { return 26; }
        if (ni32_neg >= nu8) { return 27; }

        // --- constant rhs (negative, zero, positive) ---
        if (x == -5) { } else { return 28; }
        if (x == 5) { return 29; }
        if (x != 0) { } else { return 30; }
        if (x != -5) { return 31; }
        if (x < 0) { } else { return 32; }
        if (x < -10) { return 33; }
        if (x <= -5) { } else { return 34; }
        if (x <= -6) { return 35; }
        if (x > -10) { } else { return 36; }
        if (x > 0) { return 37; }
        if (x >= -5) { } else { return 38; }
        if (x >= -4) { return 39; }

        if (pad0 + pad1 + pad2 + pad3 + pad4 != 15) { return 40; }
    }
    return 0;
}

int check_if_unsigned(int rounds) {
    let u_hi = (u64)0 - (u64)1;
    let u_mid = (u64)0 - (u64)10;
    let u_one = (u64)1;
    let nu8 = (u8)1;
    let nu16 = (u16)10;
    let nu32 = (u32)3000000000;

    for (let i = 0; i < rounds; i += 1) {
        let x = u_hi;
        let w = (u32)3000000000;

        // Local rhs: u_hi (0xffffffffffffffff) is greater than 1 in unsigned
        if (x == u_hi) { } else { return 1; }
        if (x == u_one) { return 2; }
        if (x != u_one) { } else { return 3; }
        if (x != u_hi) { return 4; }
        if (u_one < x) { } else { return 5; }
        if (x < u_one) { return 6; }
        if (u_mid <= x) { } else { return 7; }
        if (x <= u_one) { return 8; }
        if (x > u_one) { } else { return 9; }
        if (u_one > x) { return 10; }
        if (x >= u_hi) { } else { return 11; }
        if (u_one >= x) { return 12; }

        // Narrow local rhs (u64 vs u8/u16, u32 vs u8/u32)
        if (u_one == nu8) { } else { return 13; }
        if (x == nu8) { return 14; }
        if (x != nu16) { } else { return 15; }
        if (w != nu32) { return 16; }
        if (x < nu8) { return 17; }
        if (w < nu8) { return 18; }
        if (x <= nu16) { return 19; }
        if (w <= nu32) { } else { return 20; }
        if (x > nu8) { } else { return 21; }
        if (w > nu8) { } else { return 22; }
        if (x >= nu16) { } else { return 23; }
        if (w >= nu32) { } else { return 24; }

        // Constant rhs
        if (x == -1) { } else { return 25; }
        if (x == 1) { return 26; }
        if (x != 1) { } else { return 27; }
        if (x < 1) { return 28; }
        if (x <= 1) { return 29; }
        if (x > 1) { } else { return 30; }
        if (x >= 1) { } else { return 31; }
        if (w > 1) { } else { return 32; }
        if (w < 1) { return 33; }
    }
    return 0;
}

int check_while_signed(int rounds) {
    for (let r = 0; r < rounds; r += 1) {
        let lim = 3;
        let neg_lim = -3;
        let nu8 = (u8)4;
        let ni32 = (i32)(-3);

        // < with local, narrow, const (starting negative)
        let i = -2;
        let c = 0;
        while (i < lim) { c += 1; i += 1; }
        if (c != 5) { return 1; }

        i = -1; c = 0;
        while (i < nu8) { c += 1; i += 1; }
        if (c != 5) { return 2; }

        i = -3; c = 0;
        while (i < 2) { c += 1; i += 1; }
        if (c != 5) { return 3; }

        // <= with local, narrow, const
        i = -2; c = 0;
        while (i <= lim) { c += 1; i += 1; }
        if (c != 6) { return 4; }

        i = 0; c = 0;
        while (i <= nu8) { c += 1; i += 1; }
        if (c != 5) { return 5; }

        i = -3; c = 0;
        while (i <= 0) { c += 1; i += 1; }
        if (c != 4) { return 6; }

        // > with local, narrow, const (crossing 0 into negatives)
        i = 2; c = 0;
        while (i > neg_lim) { c += 1; i -= 1; }
        if (c != 5) { return 7; }

        i = 2; c = 0;
        while (i > ni32) { c += 1; i -= 1; }
        if (c != 5) { return 8; }

        i = 1; c = 0;
        while (i > -3) { c += 1; i -= 1; }
        if (c != 4) { return 9; }

        // >= with local, narrow, const
        i = 1; c = 0;
        while (i >= neg_lim) { c += 1; i -= 1; }
        if (c != 5) { return 10; }

        i = 1; c = 0;
        while (i >= ni32) { c += 1; i -= 1; }
        if (c != 5) { return 11; }

        i = 1; c = 0;
        while (i >= -2) { c += 1; i -= 1; }
        if (c != 4) { return 12; }

        // != with local, narrow, const
        i = -2; c = 0;
        while (i != lim) { c += 1; i += 1; }
        if (c != 5) { return 13; }

        i = 0; c = 0;
        while (i != nu8) { c += 1; i += 1; }
        if (c != 4) { return 14; }

        i = -2; c = 0;
        while (i != 2) { c += 1; i += 1; }
        if (c != 4) { return 15; }

        // == with local, narrow, const
        i = -3; c = 0;
        while (i == neg_lim) { c += 1; i += 1; }
        if (c != 1) { return 16; }

        i = -3; c = 0;
        while (i == ni32) { c += 1; i += 1; }
        if (c != 1) { return 17; }

        i = -3; c = 0;
        while (i == -3) { c += 1; i += 1; }
        if (c != 1) { return 18; }
    }
    return 0;
}

int check_while_unsigned(int rounds) {
    let u_hi = (u64)0 - (u64)1;
    let u_lo = (u64)0 - (u64)5;
    let nu8 = (u8)4;
    let nu16 = (u16)5;

    for (let r = 0; r < rounds; r += 1) {
        // < and <= near 2^64-1 (signed would view both as negative, still test unsigned)
        let x = u_lo;
        let c = 0;
        while (x < u_hi) { c += 1; x += (u64)1; }
        if (c != 4) { return 1; }

        x = (u64)0; c = 0;
        while (x < nu8) { c += 1; x += (u64)1; }
        if (c != 4) { return 2; }

        x = (u64)0; c = 0;
        while (x <= nu16) { c += 1; x += (u64)1; }
        if (c != 6) { return 3; }

        // > and >= with high-bit u64 vs small local/narrow/const (differs from signed!)
        x = u_hi; c = 0;
        let stop = u_lo;
        while (x > stop) { c += 1; x -= (u64)1; }
        if (c != 4) { return 4; }

        // u32 high-bit value > small narrow u8 and > const 1
        let w = (u32)3000000003;
        let lim32 = (u32)3000000000;
        c = 0;
        while (w > lim32) { c += 1; w -= (u32)1; }
        if (c != 3) { return 5; }

        // Ensure high-bit u64 > nu8 (4) enters loop, and terminates via break
        x = u_hi; c = 0;
        while (x > nu8) {
            c += 1;
            if (c == 3) { x = (u64)2; } else { x -= (u64)1; }
        }
        if (c != 3) { return 6; }

        x = u_hi; c = 0;
        while (x >= 1) {
            c += 1;
            if (c == 3) { x = (u64)0; } else { x -= (u64)1; }
        }
        if (c != 3) { return 7; }

        // != and ==
        x = u_lo; c = 0;
        while (x != u_hi) { c += 1; x += (u64)1; }
        if (c != 4) { return 8; }

        x = u_hi; c = 0;
        while (x == u_hi) { c += 1; x -= (u64)1; }
        if (c != 1) { return 9; }

        x = (u64)4; c = 0;
        while (x == nu8) { c += 1; x += (u64)1; }
        if (c != 1) { return 10; }

        x = (u64)4; c = 0;
        while (x == 4) { c += 1; x += (u64)1; }
        if (c != 1) { return 11; }
    }
    return 0;
}

int check_for_all_ops(int rounds) {
    let lim_pos = 3;
    let lim_neg = -2;
    let nu8 = (u8)3;
    let ni32 = (i32)(-2);
    let u_hi = (u64)0 - (u64)1;
    let u_lo = (u64)0 - (u64)4;

    for (let r = 0; r < rounds; r += 1) {
        let c = 0;
        // Signed for: <, <=, >, >=, !=, == across local, narrow, const
        for (let i = -2; i < lim_pos; i += 1) { c += 1; }
        if (c != 5) { return 1; }
        c = 0;
        for (let i = -1; i < nu8; i += 1) { c += 1; }
        if (c != 4) { return 2; }
        c = 0;
        for (let i = -2; i < 2; i += 1) { c += 1; }
        if (c != 4) { return 3; }

        c = 0;
        for (let i = -1; i <= lim_pos; i += 1) { c += 1; }
        if (c != 5) { return 4; }
        c = 0;
        for (let i = 0; i <= nu8; i += 1) { c += 1; }
        if (c != 4) { return 5; }
        c = 0;
        for (let i = -3; i <= -1; i += 1) { c += 1; }
        if (c != 3) { return 6; }

        c = 0;
        for (let i = 2; i > lim_neg; i -= 1) { c += 1; }
        if (c != 4) { return 7; }
        c = 0;
        for (let i = 2; i > ni32; i -= 1) { c += 1; }
        if (c != 4) { return 8; }
        c = 0;
        for (let i = 1; i > -2; i -= 1) { c += 1; }
        if (c != 3) { return 9; }

        c = 0;
        for (let i = 1; i >= lim_neg; i -= 1) { c += 1; }
        if (c != 4) { return 10; }
        c = 0;
        for (let i = 1; i >= ni32; i -= 1) { c += 1; }
        if (c != 4) { return 11; }
        c = 0;
        for (let i = 1; i >= -1; i -= 1) { c += 1; }
        if (c != 3) { return 12; }

        c = 0;
        for (let i = -1; i != lim_pos; i += 1) { c += 1; }
        if (c != 4) { return 13; }
        c = 0;
        for (let i = 0; i != nu8; i += 1) { c += 1; }
        if (c != 3) { return 14; }
        c = 0;
        for (let i = -2; i != 1; i += 1) { c += 1; }
        if (c != 3) { return 15; }

        c = 0;
        for (let i = -2; i == lim_neg; i += 1) { c += 1; }
        if (c != 1) { return 16; }
        c = 0;
        for (let i = -2; i == ni32; i += 1) { c += 1; }
        if (c != 1) { return 17; }
        c = 0;
        for (let i = -2; i == -2; i += 1) { c += 1; }
        if (c != 1) { return 18; }

        // Unsigned for: <, <=, >, >=, !=, == with high-bit u64
        c = 0;
        for (let u = u_lo; u < u_hi; u += (u64)1) { c += 1; }
        if (c != 3) { return 19; }
        c = 0;
        for (let u = (u64)0; u <= nu8; u += (u64)1) { c += 1; }
        if (c != 4) { return 20; }
        c = 0;
        for (let u = u_hi; u > u_lo; u -= (u64)1) { c += 1; }
        if (c != 3) { return 21; }
        c = 0;
        for (let u = u_hi; u >= u_lo; u -= (u64)1) { c += 1; }
        if (c != 4) { return 22; }
        c = 0;
        for (let u = u_lo; u != u_hi; u += (u64)1) { c += 1; }
        if (c != 3) { return 23; }
        c = 0;
        for (let u = u_hi; u == u_hi; u -= (u64)1) { c += 1; }
        if (c != 1) { return 24; }
        // Unsigned high-bit > const 1 in for condition
        c = 0;
        for (let u = u_hi; u > 1; u -= (u64)1) {
            c += 1;
            if (c == 3) { break; }
        }
        if (c != 3) { return 25; }
    }
    return 0;
}

int main() {
    if (check_if_signed(6) != 0) { return 1; }
    if (check_if_unsigned(6) != 0) { return 2; }
    if (check_while_signed(5) != 0) { return 3; }
    if (check_while_unsigned(5) != 0) { return 4; }
    if (check_for_all_ops(5) != 0) { return 5; }
    return 0;
}
