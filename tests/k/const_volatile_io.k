// targets: linux,windows,linux-arm64,macos
// expect-exit: 42

pure int read_const(const int* p) {
    return *p + 1;
}

int main() {
    let x = 41;
    let y = read_const((const int*)&x);
    let z = 0;
    if (y == 42 && x == 41) {
        z = y;
    }
    return z;
}
