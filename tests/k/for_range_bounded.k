// targets: x86_64-unknown-linux-gnu x86_64-windows aarch64-apple-darwin aarch64-unknown-linux-gnu
// expect-exit: 19

int sum_range(int n) {
    let acc = 0;
    for (i in 0..n) {
        if (i == 2) { continue; }
        acc += i;
    }
    return acc;
}

int find_or_exhaust(int bound) {
    let hit = 0;
    for (i in 0..bound) {
        if (i == 4) {
            hit = 100;
            break;
        }
    } else {
        hit = 11;
    }
    return hit;
}

int main() {
    let s = sum_range(5);
    let ex = find_or_exhaust(3);
    return s + ex;
}
