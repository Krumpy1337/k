// expect-exit: 6
extern int k_test_movaps(int value);

int main() {
    let even = k_test_movaps(1);
    let odd = 1 + k_test_movaps(1);
    let deeper = 1 + (1 + k_test_movaps(1));
    return even + odd + deeper;
}
