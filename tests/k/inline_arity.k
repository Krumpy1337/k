// expect-exit: 0
int add2(int a, int b) {
    return a * 10 + b;
}

int pick(int a, int b) {
    return a;
}

int main() {
    let x = 7;
    if (add2(1, 2, 3) + x != 19) { return 1; }
    if (x + pick(5) != 12) { return 2; }
    if (add2(3, 4) != 34) { return 3; }
    return 0;
}
