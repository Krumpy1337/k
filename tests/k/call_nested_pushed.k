// expect-exit: 70
extern int k_test_movaps(int value);

int sum8(int a, int b, int c, int d, int e, int f, int g, int h) {
    return a + b + c + d + e + f + g + h;
}

int sum7(int a, int b, int c, int d, int e, int f, int g) {
    return a + b + c + d + e + f + g;
}

int main() {
    let first = 1 + sum8(1, 1, 1, 1, 1, 1, k_test_movaps(1), 2 + k_test_movaps(1));
    let second = 1 + (2 + sum7(1, 1, 1, 1, 1, k_test_movaps(1), k_test_movaps(1)));
    let third = sum7(k_test_movaps(1), 1, 1, 1, 1, 1, sum8(1, 1, 1, 1, 1, 1, 1, k_test_movaps(1)));
    let fourth = 5 + k_test_movaps(10) * (1 + k_test_movaps(2));
    return first + second + third + fourth;
}
