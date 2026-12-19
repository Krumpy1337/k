// targets: linux,windows
// expect-exit: 0
// expect-stdout: ok
// expect-fn-max-bytes: mix3 196
// skip-asm: asm backend lowers assert to k_rt_exit, which the test start stub does not define
int mix3(int a, int b, int c) {
    let s = 0;
    let t = 1;
    let u = 2;
    let i = 0;
    while (i < c) {
        s = s + a;
        t = t + b;
        u = u + s - t;
        i = i + 1;
    }
    return s * 100 + t * 10 + u;
}

int many(int n) {
    let v0 = 1;
    let v1 = 2;
    let v2 = 3;
    let v3 = 4;
    let v4 = 5;
    let v5 = 6;
    let v6 = 7;
    let v7 = 8;
    let v8 = 9;
    let v9 = 10;
    let v10 = 11;
    let i = 0;
    while (i < n) {
        v0 = v0 + v1;
        v1 = v1 + v2;
        v2 = v2 + v3;
        v3 = v3 + v4;
        v4 = v4 + v5;
        v5 = v5 + v6;
        v6 = v6 + v7;
        v7 = v7 + v8;
        v8 = v8 + v9;
        v9 = v9 + v10;
        v10 = v10 + 1;
        i = i + 1;
    }
    return v0 + v1 + v2 + v3 + v4 + v5 + v6 + v7 + v8 + v9 + v10;
}

int checked(int a, int b) {
    let s = 0;
    let i = 0;
    while (i < b) {
        s = s + a;
        assert(s > 0);
        i = i + 1;
    }
    return s;
}

int caller(int x, int y) {
    let p = x + 1;
    let q = y + 2;
    let r = 0;
    let i = 0;
    while (i < 3) {
        r = r + mix3(p, q, i);
        i = i + 1;
    }
    if (p != x + 1 || q != y + 2) { return -1; }
    return r;
}

int printer(int a, int b) {
    let s = a;
    let t = b;
    let i = 0;
    while (i < 4) {
        s = s + i;
        t = t + s;
        i = i + 1;
    }
    print("ok\n");
    if (s != 9 || t != 27) { return -1; }
    return s + t;
}

int main() {
    if (mix3(2, 3, 4) != 918) { return 1; }
    if (many(3) != 517) { return 2; }
    if (checked(5, 4) != 20) { return 3; }
    if (caller(1, 2) != 745) { return 4; }
    if (printer(3, 5) != 36) { return 5; }
    return 0;
}
