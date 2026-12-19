// expect-exit: 0
// expect-stdout: tick
// expect-stdout: tick
// expect-stdout: tick
// expect-stdout: tick

// Stub so the asm backend can link assert() under scripts/test-k.sh (which
// links only start.o without the runtime). The x64 direct backend lowers
// assert() to its built-in runtime stub and DCEs this function.
void k_rt_exit(int code) {
    let p = (int*)0;
    *p = code;
}

// Leaf function with 4 params and 12 live locals all active in a loop,
// forcing caller-saved pool, callee-saved regs, and stack spills.
int leaf_many(int a, int b, int c, int n) {
    let v0 = a + 1;
    let v1 = b + 2;
    let v2 = c + 3;
    let v3 = a + b;
    let v4 = b + c;
    let v5 = c + a;
    let v6 = a * 2 + 1;
    let v7 = b * 2 + 2;
    let v8 = c * 2 + 3;
    let v9 = a - b;
    let v10 = b - c;
    let v11 = c - a;
    for (let i = 0; i < n; i += 1) {
        let t = v0 + i;
        v0 = v1 + 1;
        v1 = v2 + 1;
        v2 = v3 + 1;
        v3 = v4 + 1;
        v4 = v5 + 1;
        v5 = v6 + 1;
        v6 = v7 + 1;
        v7 = v8 + 1;
        v8 = v9 + 1;
        v9 = v10 + 1;
        v10 = v11 + 1;
        v11 = t + 1;
    }
    return v0 + v1 * 2 + v2 * 3 + v3 * 4 + v4 * 5 + v5 * 6
         + v6 * 7 + v7 * 8 + v8 * 9 + v9 * 10 + v10 * 11 + v11 * 12;
}

// Small leaf with 3 params and 3 hot locals (fits in caller-saved pool).
int leaf_small(int a, int b, int c) {
    let x = a;
    let y = b;
    let z = c;
    for (let i = 0; i < 6; i += 1) {
        let nx = x + y + i;
        let ny = y ^ (z + 1);
        let nz = z + x - 2;
        x = nx;
        y = ny;
        z = nz;
    }
    return x + y * 3 + z * 5;
}

// Leaf with 6 params (all 6 Linux arg regs occupied) + hot locals in a loop.
int leaf_six(int p0, int p1, int p2, int p3, int p4, int p5) {
    let s0 = p0 + p1;
    let s1 = p2 + p3;
    let s2 = p4 + p5;
    for (let i = 0; i < 5; i += 1) {
        s0 += p0 + i;
        s1 += p2 + p4;
        s2 += p1 + p3 + p5;
    }
    return s0 + s1 * 2 + s2 * 3;
}

// Caller that keeps 8 live locals across calls to leaf functions in a loop.
int check_caller_preservation(int rounds) {
    let k0 = 11;
    let k1 = 22;
    let k2 = 33;
    let k3 = 44;
    let k4 = 55;
    let k5 = 66;
    let k6 = 77;
    let k7 = 88;

    let acc = 0;
    for (let r = 0; r < rounds; r += 1) {
        let m = leaf_many(1 + r, 2 + r, 3 + r, 12);
        let s = leaf_small(3 + r, 5 + r, 7 + r);
        let x = leaf_six(1, 2, 3, 4, 5, 6 + r);
        acc += m + s + x;

        // Every caller local must survive all three calls untouched.
        if (k0 != 11 + r) { return 1; }
        if (k1 != 22 + r * 2) { return 2; }
        if (k2 != 33 + r * 3) { return 3; }
        if (k3 != 44 + r * 4) { return 4; }
        if (k4 != 55 + r * 5) { return 5; }
        if (k5 != 66 + r * 6) { return 6; }
        if (k6 != 77 + r * 7) { return 7; }
        if (k7 != 88 + r * 8) { return 8; }

        k0 += 1;
        k1 += 2;
        k2 += 3;
        k3 += 4;
        k4 += 5;
        k5 += 6;
        k6 += 7;
        k7 += 8;
    }

    // Verify leaf_many(1, 2, 3, 12) directly: after 12 full rotations,
    // every slot has returned to its original slot plus 12 + its shift.
    // Let's check exact deterministic values for a single call too.
    let single_many = leaf_many(1, 2, 3, 12);
    // Initial v0..v11 for (1,2,3):
    // v0=2, v1=4, v2=6, v3=3, v4=5, v5=4, v6=3, v7=6, v8=9, v9=-1, v10=-1, v11=2
    // After 12 steps: each v_k gets +12 from increments and v_{k} receives i=k when
    // it passes through v0 -> v11:
    // Actually v0 at i=0 goes to v11 (adds i=0), v1 at i=0 shifts to v0 at i=1 (adds i=1), ...
    // So final v_k = init_v_k + 12 + k!
    // Check:
    // v0=2+12+0=14, v1=4+12+1=17, v2=6+12+2=20, v3=3+12+3=18, v4=5+12+4=21, v5=4+12+5=21,
    // v6=3+12+6=21, v7=6+12+7=25, v8=9+12+8=29, v9=-1+12+9=20, v10=-1+12+10=21, v11=2+12+11=25
    let want_many = 14*1 + 17*2 + 20*3 + 18*4 + 21*5 + 21*6
                  + 21*7 + 25*8 + 29*9 + 20*10 + 21*11 + 25*12;
    if (single_many != want_many) { return 9; }

    // leaf_six(1,2,3,4,5,6):
    // s0 = 3 + 5*1 + (0+1+2+3+4) = 18
    // s1 = 7 + 5*(3+5) = 47
    // s2 = 11 + 5*(2+4+6) = 71
    // ret = 18 + 94 + 213 = 325
    if (leaf_six(1, 2, 3, 4, 5, 6) != 325) { return 10; }

    if (acc == 0) { return 11; }
    return 0;
}

// Leaf function with assert(...) inside a loop, keeping locals live across it.
int leaf_assert_loop(int n, int seed) {
    let a = seed + 10;
    let b = seed + 20;
    let c = seed + 30;
    let d = seed + 40;
    let acc = 0;
    for (let i = 0; i < n; i += 1) {
        assert(a + 10 == b);
        assert(b + 10 == c);
        assert(c + 10 == d);
        assert(i >= 0);
        assert(i < n);
        acc += a + b + c + d + i;
        a += 1;
        b += 1;
        c += 1;
        d += 1;
    }
    return acc;
}

// Non-leaf function keeping locals live across print(...) (syscall clobbers
// rsi, rcx, r11; print uses rax, rdi, rsi, rdx).
int check_locals_across_print(int rounds) {
    let a0 = 100;
    let a1 = 200;
    let a2 = 300;
    let a3 = 400;
    let a4 = 500;
    let a5 = 600;
    let a6 = 700;
    let a7 = 800;

    for (let i = 0; i < rounds; i += 1) {
        print("tick\n");
        if (a0 != 100 + i) { return 1; }
        if (a1 != 200 + i * 2) { return 2; }
        if (a2 != 300 + i * 3) { return 3; }
        if (a3 != 400 + i * 4) { return 4; }
        if (a4 != 500 + i * 5) { return 5; }
        if (a5 != 600 + i * 6) { return 6; }
        if (a6 != 700 + i * 7) { return 7; }
        if (a7 != 800 + i * 8) { return 8; }
        a0 += 1;
        a1 += 2;
        a2 += 3;
        a3 += 4;
        a4 += 5;
        a5 += 6;
        a6 += 7;
        a7 += 8;
    }
    return 0;
}

int main() {
    if (check_caller_preservation(5) != 0) { return 1; }

    // Check 2: leaf_assert_loop
    for (let r = 0; r < 4; r += 1) {
        // For i=0..5: a+b+c+d+i = (4*r + 100) + 5*i
        // Sum over i=0..5: 6*(4*r + 100) + 5*15 = 24*r + 675
        let want = 24 * r + 675;
        if (leaf_assert_loop(6, r) != want) { return 2; }
    }

    // Check 3: locals live across print (prints 4 "tick" lines)
    if (check_locals_across_print(4) != 0) { return 3; }

    return 0;
}
