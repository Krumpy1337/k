// targets: linux,windows,linux-arm64
// skip-asm: asm backend treats f64 as an integer (integer cmp and div), so f64_sqrt gives a wrong result
// expect-exit: 5

import "std/math.k";

int main() {
    let a = (f64)9;
    let b = (f64)16;
    let hyp = f64_sqrt(a + b);
    let half = (f64)1 / (f64)2;
    if (half > (f64)0 && half < (f64)1) {
        return (int)hyp;
    }
    return 0;
}
