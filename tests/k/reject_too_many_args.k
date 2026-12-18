// expect-error: expected 2 arguments, found 3
// xfail: HEAD has no call arity check
int add(int a, int b) {
    return a + b;
}

int main() {
    return add(1, 2, 3);
}
