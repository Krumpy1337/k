// expect-error: forward reference to constant
enum {
    A = B + 1,
    B = 2
}

int main() {
    return A;
}
