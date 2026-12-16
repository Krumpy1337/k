int is_even(int n) {
    if (n == 0) {
        return 1;
    }
    let odd = is_odd(n - 1);
    return odd;
}

int is_odd(int n) {
    if (n == 0) {
        return 0;
    }
    let even = is_even(n - 1);
    return even;
}

int countdown(int n) {
    if (n == 0) {
        return 0;
    }
    let rest = countdown(n - 1);
    return rest;
}

int main() {
    let even = is_even(4);
    let zero = countdown(3);
    return even + zero;
}
