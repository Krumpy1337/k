// expect-exit: 30
int add(int a, int b) {
    return a + b;
}

int twice(int value) {
    return add(value, value);
}

int main() {
    return add(twice(add(2, 3)), twice(twice(5)));
}
