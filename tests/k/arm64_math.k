// targets: linux,linux-arm64,kos-arm64
// expect-exit: 0
// expect-stdout: 1414213
// expect-stdout: 5000000
// expect-stdout: 0
// expect-stdout: 2500000
// expect-stdout: 2500000
// expect-stdout: 1000000
// expect-stdout: 3000000
// expect-stdout: 111803398
// skip-asm: asm backend has no f64 arithmetic
import "std/math.k";

extern int k_rt_write(int fd, int buf, int len);

static u8 text[24];

void show(f64 v) {
    let rest = (int)(v * (f64)1000000);
    let at = 23;
    text[at] = (u8)10;
    for (_ in 0..20) {
        at -= 1;
        text[at] = (u8)(48 + rest % 10);
        rest = rest / 10;
        if (rest == 0) { break; }
    }
    let _n = k_rt_write(1, (int)text + at, 24 - at);
}

int main() {
    show(f64_sqrt((f64)2));
    show(f64_sqrt((f64)25));
    show(f64_sqrt((f64)-4));
    show(f64_abs((f64)-5 / (f64)2));
    show(f64_abs((f64)5 / (f64)2));
    show(f64_min((f64)3, (f64)1));
    show(f64_max((f64)3, (f64)1));
    show(f64_sqrt((f64)12500));
    return 0;
}
