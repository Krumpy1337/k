// expect-exit: 86
// expect-fn-max-bytes: hot_loop 510
static u8 data[64];

struct Pad {
    int a;
    int b;
    int c;
    int d;
    int e;
    int f;
    int g;
    int h;
    int i;
    int j;
    int k;
    int l;
    int m;
    int n;
    int o;
    int p;
}

int hot_loop(u8* src, int len, int seed) {
    let c1 = seed + 1;
    let c2 = c1 + seed;
    let c3 = c2 + c1;
    let c4 = c3 + c2;
    let c5 = c4 + c3;
    let cold = c1 + c2 + c3 + c4 + c5;
    cold = cold + c1 + c2 + c3 + c4 + c5;
    struct Pad pad;
    pad.a = cold;
    let p = src;
    let n = len;
    let stride = 2;
    let acc = 0;
    let i = 0;
    while (i < n) {
        let lo = 0;
        acc = acc + (int)p[i] + lo;
        i = i + 1;
    }
    for (let j = 0; j < n; j = j + stride) {
        acc = acc + 1;
    }
    return acc + pad.a - cold;
}

int main() {
    let i = 0;
    while (i < 8) {
        data[i] = (u8)(i + 7);
        i = i + 1;
    }
    return hot_loop(&data[0], 8, 3) - 2;
}
