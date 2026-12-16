struct Vec2 {
    int x;
    int y;
}

int clamp(int v, int lo, int hi) {
    assert(lo <= hi);
    if (v < lo) {
        return lo;
    }
    if (v > hi) {
        return hi;
    }
    return v;
}

int scale(struct Vec2* p, int factor) {
    assert(factor > 0);
    let sx = p.x * factor;
    let sy = p.y * factor;
    return clamp(sx + sy, 0, 100);
}

int compute(int a, int b) {
    struct Vec2 v;
    v.x = a;
    v.y = b;
    let res = scale(&v, 2);
    assert(res == 42);
    return res;
}

int main() {
    let ans = compute(10, 11);
    assert(ans == 42);
    print("trace_calls ok\n");
    return ans;
}
