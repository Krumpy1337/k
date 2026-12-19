import "std/limits.k";

pure f64 f64_abs(f64 x) {
    let zero = (f64)0;
    if (x < zero) { return zero - x; }
    return x;
}

pure f64 f64_min(f64 a, f64 b) {
    if (a < b) { return a; }
    return b;
}

pure f64 f64_max(f64 a, f64 b) {
    if (a > b) { return a; }
    return b;
}

pure f64 f64_sqrt(f64 x) {
    let zero = (f64)0;
    if (x <= zero) { return zero; }
    let g = x;
    let two = (f64)2;
    let i = 0;
    let steps = 0;
    while (steps < limit_std_digits()) {
        steps += 1;
        if (i >= 16) { return g; }
        g = (g + x / g) / two;
        i += 1;
    }
    assert(false);
    return g;
}
