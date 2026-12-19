// targets: x86_64-unknown-linux-gnu x86_64-windows aarch64-apple-darwin aarch64-unknown-linux-gnu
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
