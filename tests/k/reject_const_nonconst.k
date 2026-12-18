// expect-error: constant initializer is not a constant expression
int f() {
    return 3;
}

enum {
    A = f() + 1
}

int main() {
    return A;
}
