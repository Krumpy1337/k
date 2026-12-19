// expect-exit: 0

static int g_arr[16];

// Pointer and bound each used once inside the hot loop, competing with
// many cold locals used repeatedly outside the loop.
int sum_with_cold_locals(int* p, int n, int seed) {
    let c0 = seed + 1;
    let c1 = seed + 2;
    let c2 = seed + 3;
    let c3 = seed + 4;
    let c4 = seed + 5;
    let c5 = seed + 6;
    c0 = c0 + c1; c1 = c1 + c2; c2 = c2 + c3;
    c3 = c3 + c4; c4 = c4 + c5; c5 = c5 + c0;
    c0 = c0 ^ c2; c1 = c1 ^ c3; c2 = c2 ^ c4;
    c3 = c3 ^ c5; c4 = c4 ^ c0; c5 = c5 ^ c1;

    let i = 0;
    let acc = 0;
    while (i < n) {
        acc = acc + p[i];
        i = i + 1;
    }

    let cold = (c0 + c1 + c2 + c3 + c4 + c5) - (c0 + c1 + c2 + c3 + c4 + c5);
    return acc + cold;
}

// Hot locals first used after the body's first statement, across siblings,
// if/else arms, nested blocks, and switch cases inside a loop.
int late_body_locals(int n, int seed) {
    let c0 = seed * 3 + 1;
    let c1 = seed * 5 + 2;
    let c2 = seed * 7 + 3;
    let c3 = seed * 11 + 4;
    let c4 = seed * 13 + 5;
    c0 += c1; c1 += c2; c2 += c3; c3 += c4; c4 += c0;
    c0 -= c2; c1 -= c3; c2 -= c4; c3 -= c0; c4 -= c1;

    let i = 0;
    let first_acc = 0;
    let late_a = seed + 10;
    let late_b = seed + 20;
    let late_c = 0;
    let late_d = 1;
    while (i < n) {
        first_acc += i;
        if ((i & 1) == 0) {
            late_a += i * 2;
        } else {
            late_b += i * 3;
        }
        {
            late_c += late_a - late_b;
        }
        switch (i % 3) {
            case 0:
                late_d += 2;
                break;
            case 1:
                late_d += 5;
                break;
            default:
                late_d += 7;
        }
        i += 1;
    }
    let cold = (c0 + c1 + c2 + c3 + c4) - (c0 + c1 + c2 + c3 + c4);
    return first_acc + late_a + late_b + late_c + late_d + cold;
}

// Local used ONLY in a for-loop step clause, plus outer-depth init local.
int for_step_only(int start, int limit, int stride, int bump) {
    let c0 = start + 1;
    let c1 = start + 2;
    let c2 = start + 3;
    let c3 = start + 4;
    let c4 = start + 5;
    c0 += c1; c1 += c2; c2 += c3; c3 += c4; c4 += c0;

    let acc = 0;
    let count = 0;
    for (let i = start; i < limit; i += stride) {
        acc += i;
        count += 1;
    }
    let step_acc = 0;
    for (let j = 0; j < count; j += 1) {
        if (j == 2) {
            continue;
        }
        step_acc += j;
    }
    // Another loop where a local is mutated and read only inside the step.
    let k = 0;
    for (k = 0; k < limit; k += bump) {
        acc += 1;
    }
    let cold = (c0 + c1 + c2 + c3 + c4) - (c0 + c1 + c2 + c3 + c4);
    return acc + step_acc + cold;
}

// 3-deep nested loop with hot locals at every depth level.
int nest3(int na, int nb, int nc) {
    let c0 = na + nb + nc;
    let c1 = c0 * 2;
    let c2 = c1 + 3;
    let c3 = c2 * 4;
    let c4 = c3 + 5;
    c0 += c1 + c2; c3 += c4 + c0;

    let total = 0;
    let outer_bias = 3;
    for (let a = 0; a < na; a += 1) {
        let mid_bias = a * 2 + outer_bias;
        for (let b = 0; b < nb; b += 1) {
            let inner_bias = b + mid_bias;
            let inner_sum = 0;
            for (let c = 0; c < nc; c += 1) {
                inner_sum += inner_bias + c;
            }
            total += inner_sum;
        }
    }
    let cold = (c0 + c1 + c2 + c3 + c4) - (c0 + c1 + c2 + c3 + c4);
    return total + cold;
}

// 4-deep nested loop (tests depth >= 4 saturation and register pressure).
int nest4(int n0, int n1, int n2, int n3) {
    let total = 0;
    let w0 = 1;
    let w1 = 2;
    let w2 = 3;
    let w3 = 5;
    for (let a = 0; a < n0; a += 1) {
        for (let b = 0; b < n1; b += 1) {
            for (let c = 0; c < n2; c += 1) {
                let d = 0;
                while (d < n3) {
                    total += a * w0 + b * w1 + c * w2 + d * w3;
                    d += 1;
                }
            }
        }
    }
    return total;
}

int main() {
    for (let i = 0; i < 16; i += 1) {
        g_arr[i] = (i + 1) * 3;
    }

    // Check 1: pointer & bound used once in loop body
    for (let r = 0; r < 6; r += 1) {
        let n = 8 + r;
        // sum_{i=0..n-1} 3*(i+1) = 3 * n * (n + 1) / 2
        let want = (3 * n * (n + 1)) / 2;
        if (sum_with_cold_locals(g_arr, n, r) != want) {
            return 1;
        }
    }

    // Check 2: locals first used after body's first statement
    for (let r = 0; r < 6; r += 1) {
        // Compute reference directly with simple accumulation
        let n = 6 + r;
        let fa = 0;
        let la = r + 10;
        let lb = r + 20;
        let lc = 0;
        let ld = 1;
        let i = 0;
        while (i < n) {
            fa += i;
            if ((i & 1) == 0) { la += i * 2; } else { lb += i * 3; }
            lc += la - lb;
            if (i % 3 == 0) { ld += 2; } else if (i % 3 == 1) { ld += 5; } else { ld += 7; }
            i += 1;
        }
        let want = fa + la + lb + lc + ld;
        if (late_body_locals(n, r) != want) {
            return 2;
        }
    }

    // Check 3: local used only in a for step
    for (let r = 0; r < 5; r += 1) {
        // start = r, limit = r + 15, stride = 3 -> 5 iterations: r, r+3, r+6, r+9, r+12
        // acc from first loop = 5*r + 30
        // step_acc for count=5 skipping j==2: 0 + 1 + 3 + 4 = 8
        // second loop k = 0..r+14 step bump=4: ceil((r+15)/4) iterations
        let lim = r + 15;
        let k_iters = (lim + 3) / 4;
        let want = (5 * r + 30) + 8 + k_iters;
        if (for_step_only(r, lim, 3, 4) != want) {
            return 3;
        }
    }

    // Check 4: 3-deep nested loop
    for (let r = 1; r <= 4; r += 1) {
        // na = r+1, nb = 3, nc = 4
        // sum_{a=0..na-1} sum_{b=0..2} sum_{c=0..3} (2a + b + c + 3)
        let na = r + 1;
        // For fixed a,b: sum_{c=0..3} (2a+b+3+c) = 4*(2a+b+3) + 6 = 8a + 4b + 18
        // Sum over b=0..2: 24a + 12 + 54 = 24a + 66
        // Sum over a=0..na-1: 24 * na*(na-1)/2 + 66*na = 12*na*(na-1) + 66*na
        let want = 12 * na * (na - 1) + 66 * na;
        if (nest3(na, 3, 4) != want) {
            return 4;
        }
    }

    // Check 5: 4-deep nested loop
    for (let r = 1; r <= 4; r += 1) {
        // n0=2, n1=3, n2=2, n3=r+1
        // count = 2*3*2*(r+1) = 12*(r+1)
        // avg(a)=0.5*w0=0.5, avg(b)=1*w1=2, avg(c)=0.5*w2=1.5, avg(d)=r/2*w3=2.5*r
        // sum = 6*(r+1) * (2*0.5 + 2*2 + 2*1.5 + 5*r) = 6*(r+1)*(8 + 5*r)
        let want = 6 * (r + 1) * (8 + 5 * r);
        if (nest4(2, 3, 2, r + 1) != want) {
            return 5;
        }
    }

    return 0;
}
