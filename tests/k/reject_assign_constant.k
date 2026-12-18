// expect-error: assignment target is not assignable
enum {
    A
}

int main() {
    A += 1;
    return 0;
}
