// expect-exit: 33
void store(int* slot, int value) {
    *slot = value;
}

int main() {
    let x = 0;
    store(&x, 33);
    return x;
}
