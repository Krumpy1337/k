// expect-exit: 0

static int calls;

int bump(int v) {
    calls = calls + 1;
    if (v > 1000) { return bump(v - 1); }
    return v + calls;
}

int guarded_load(int* p) {
    let v = 9;
    if ((int)p != 0) { v = p[0]; } else { v = 3; }
    return v;
}

int guarded_load_if_only(int* p) {
    let v = 9;
    if ((int)p != 0) { v = v + p[0]; }
    return v;
}

int guarded_div(int a, int b) {
    let v = 0;
    if (b != 0) { v = a / b; } else { v = -1; }
    return v;
}

int guarded_mod(int a, int b) {
    let v = 0;
    if (b != 0) { v = a % b; } else { v = -1; }
    return v;
}

int guarded_call(int a) {
    let v = 0;
    if (a > 5) { v = bump(a); } else { v = a; }
    return v;
}

int guarded_store(int a, int* p) {
    let v = 0;
    if (a > 5) { *p = a; v = 1; } else { v = 2; }
    return v;
}

int main() {
    let x = 77;
    if (guarded_load(&x) != 77) { return 1; }
    if (guarded_load((int*)0) != 3) { return 2; }
    if (guarded_load_if_only(&x) != 86) { return 3; }
    if (guarded_load_if_only((int*)0) != 9) { return 4; }
    if (guarded_div(42, 6) != 7) { return 5; }
    if (guarded_div(42, 0) != -1) { return 6; }
    if (guarded_mod(44, 6) != 2) { return 7; }
    if (guarded_mod(44, 0) != -1) { return 8; }
    if (guarded_call(3) != 3 || calls != 0) { return 9; }
    if (guarded_call(6) != 7 || calls != 1) { return 10; }
    if (guarded_store(3, &x) != 2 || x != 77) { return 11; }
    if (guarded_store(8, &x) != 1 || x != 8) { return 12; }
    return 0;
}
