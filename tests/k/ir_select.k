// expect-exit: 0

int step_if(int a, int b) {
    let r = 10;
    if (a < b) { r = r + 5; }
    if (a > b) { r = r - 3; }
    return r;
}

int pick(int a, int b) {
    let r = 0;
    if (a < b) { r = b; } else { r = a; }
    return r;
}

int pick_ops(int a, int b) {
    let r = 0;
    if (a == b) { r = a * 3 + b; } else { r = (a ^ b) << 2; }
    return r;
}

int pick_unsigned(u64 a, u64 b) {
    let r = 0;
    if (a < b) { r = 1; } else { r = 2; }
    return r;
}

int pick_self(int a, int n) {
    let r = a;
    let i = 0;
    while (i < n) {
        if ((r & 1) == 0) { r = r >> 1; } else { r = r * 3 + 1; }
        i += 1;
    }
    return r;
}

int pick_hoisted(int a, int n) {
    let neg = a * 1;
    let v = a;
    let i = 0;
    let sum = 0;
    while (i < n) {
        if (v == 0) { v = a; } else { v = 5 - neg; }
        sum = sum * 10 + v;
        i += 1;
    }
    return sum;
}

int main() {
    if (step_if(1, 2) != 15 || step_if(2, 1) != 7 || step_if(2, 2) != 10) { return 1; }
    if (pick(-4, 9) != 9 || pick(9, -4) != 9 || pick(3, 3) != 3) { return 2; }
    if (pick_ops(5, 5) != 20 || pick_ops(5, 6) != 12) { return 3; }
    if (pick_unsigned((u64)1, (u64)-1) != 1 || pick_unsigned((u64)-1, (u64)1) != 2) { return 4; }
    if (pick_self(7, 5) != 52) { return 5; }
    if (pick_hoisted(3, 3) != 222) { return 6; }
    return 0;
}
