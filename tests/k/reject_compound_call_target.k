// expect-error: compound assignment target must not contain calls
int g() {
    return 0;
}

int main() {
    let x = 1;
    let p = &x;
    p[g()] += 5;
    return x;
}
