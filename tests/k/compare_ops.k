// expect-exit: 63
int bit(bool flag, int value) {
    if (flag) {
        return value;
    }
    return 0;
}

int main() {
    let a = 3;
    let b = 5;
    return bit(a < b, 1) + bit(a <= 3, 2) + bit(b > a, 4) + bit(b >= 5, 8)
        + bit(a == 3, 16) + bit(a != b, 32) + bit(a > b, 64);
}
