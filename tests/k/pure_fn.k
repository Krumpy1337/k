// targets: x86_64-unknown-linux-gnu x86_64-windows
// expect-exit: 42

pure int add_scaled(int a, int b) {
    let x = a + 0;
    let y = b * 1;
    let z = x + y;
    let dup = x + y;
    let dead = z * 7;
    return z + (dup - z);
}

int main() {
    return add_scaled(19, 23);
}
