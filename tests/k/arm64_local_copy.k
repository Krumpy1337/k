// targets: linux,linux-arm64,kos-arm64
// expect-exit: 0
void bump(int* p) {
    *p = *p + 1;
}

int copy_from_memory(int v) {
    let cell = v;
    bump(&cell);
    let copy = cell;
    bump(&cell);
    let i = 0;
    while (i < 3) {
        copy += cell;
        i += 1;
    }
    return copy;
}

f64 copy_f64_from_memory(f64 v) {
    let cell = v;
    let p = &cell;
    *p = *p + (f64)1;
    let copy = cell;
    *p = *p + (f64)1;
    return copy + cell * copy;
}

int caller(int x) {
    let keep = x * 11;
    let keep2 = x * 13;
    let r = copy_from_memory(x);
    let q = (int)copy_f64_from_memory((f64)x);
    return keep * 1000 + keep2 + r + q;
}

int main() {
    if (caller(3) != 33000 + 39 + 19 + 24) { return 1; }
    return 0;
}
