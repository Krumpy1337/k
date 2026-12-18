// expect-error: case label is not a constant expression
int f() {
    return 2;
}

int main() {
    let x = 2;
    switch (x) {
        case f():
            return 1;
    }
    return 0;
}
