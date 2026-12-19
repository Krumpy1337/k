// expect-exit: 0
// skip-asm: asm backend has no codegen for && or || (ops 52 and 53 omitted in codegen_expr.k)

static int g_sc;

int bump_sc(int v) {
    g_sc += 1;
    return v;
}

int check_norm_and_sc(int rounds) {
    let local_two = 2;
    let local_zero = 0;
    let narrow_two = (u8)2;
    for (let i = 0; i < rounds; i += 1) {
        // Check 1: a && b where b == 2 (local, narrow local, constant) -> result 1
        let a = 1 + i;
        if ((int)(a && local_two) != 1) { return 1; }
        if ((int)(a && narrow_two) != 1) { return 2; }
        if ((int)(a && 2) != 1) { return 3; }
        if ((int)(local_zero && local_two) != 0) { return 4; }
        if ((int)(a && local_zero) != 0) { return 5; }

        // Check 2: || normalization with non-1 truthy operands
        if ((int)(local_zero || local_two) != 1) { return 6; }
        if ((int)(local_zero || narrow_two) != 1) { return 7; }
        if ((int)(3 || local_zero) != 1) { return 8; }
        if ((int)(local_zero || local_zero) != 0) { return 9; }

        // Check 3: short-circuit side effects in &&
        g_sc = 0;
        let sc1 = (i < 0) && (bump_sc(1) != 0);
        if (sc1) { return 10; }
        if (g_sc != 0) { return 11; }

        let sc2 = (i >= 0) && (bump_sc(2) != 0);
        if ((int)sc2 != 1) { return 12; }
        if (g_sc != 1) { return 13; }

        let sc3 = (i >= 0) && (bump_sc(0) != 0);
        if ((int)sc3 != 0) { return 14; }
        if (g_sc != 2) { return 15; }

        // Check 4: short-circuit side effects in ||
        g_sc = 0;
        let sc4 = (i >= 0) || (bump_sc(1) != 0);
        if ((int)sc4 != 1) { return 16; }
        if (g_sc != 0) { return 17; }

        let sc5 = (i < 0) || (bump_sc(2) != 0);
        if ((int)sc5 != 1) { return 18; }
        if (g_sc != 1) { return 19; }

        let sc6 = (i < 0) || (bump_sc(0) != 0);
        if ((int)sc6 != 0) { return 20; }
        if (g_sc != 2) { return 21; }
    }
    return 0;
}

int main() {
    return check_norm_and_sc(6);
}
