// expect-exit: 0

int reload_after_store() {
    let x = 1;
    let p = &x;
    let a = *p;
    x = 5;
    let b = *p;
    return a * 10 + b;
}

int reload_after_ptr_store() {
    let x = 1;
    let p = &x;
    let a = x;
    *p = 7;
    return a * 10 + x;
}

int main() {
    if (reload_after_store() != 15) { return 1; }
    if (reload_after_ptr_store() != 17) { return 2; }
    return 0;
}
