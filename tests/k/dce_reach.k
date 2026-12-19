// expect-exit: 22
// expect-no-fn: never_called
// expect-no-fn: dead_even
// expect-no-fn: dead_odd
// expect-fn-max-bytes: live_even 68
int never_called(int n) {
    return n + 1000;
}

int dead_even(int n) {
    if (n == 0) {
        return 1;
    }
    return dead_odd(n - 1);
}

int dead_odd(int n) {
    if (n == 0) {
        return 0;
    }
    return dead_even(n - 1);
}

int live_even(int n) {
    if (n == 0) {
        return 1;
    }
    return live_odd(n - 1);
}

int live_odd(int n) {
    if (n == 0) {
        return 0;
    }
    return live_even(n - 1);
}

int main() {
    return 20 + live_even(6) + live_odd(3);
}
