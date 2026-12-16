// expect-exit: 3
// expect-stdout: one
// expect-stdout: two
// targets: windows
extern int k_test_movaps(int value);

struct Byte {
    u8 value;
}

int speak() {
    struct Byte odd;
    print("two\n");
    return k_test_movaps(1);
}

int main() {
    print("one\n");
    return 2 + speak();
}
