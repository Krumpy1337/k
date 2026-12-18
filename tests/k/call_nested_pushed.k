// expect-exit: 70
int ident(int value) {
    return value;
}

int sum8(int a, int b, int c, int d, int e, int f, int g, int h) {
    return a + b + c + d + e + f + g + h;
}

int sum7(int a, int b, int c, int d, int e, int f, int g) {
    return a + b + c + d + e + f + g;
}

int main() {
    let first = 1 + sum8(1, 1, 1, 1, 1, 1, ident(1), 2 + ident(1));
    let second = 1 + (2 + sum7(1, 1, 1, 1, 1, ident(1), ident(1)));
    let third = sum7(ident(1), 1, 1, 1, 1, 1, sum8(1, 1, 1, 1, 1, 1, 1, ident(1)));
    let fourth = 5 + ident(10) * (1 + ident(2));
    return first + second + third + fourth;
}
