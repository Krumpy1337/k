// targets: linux,windows,linux-arm64,macos
// skip-asm: asm backend has no codegen for range for (statement kind 14), so the loop is dropped and break jumps to label -1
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
