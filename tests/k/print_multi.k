// expect-exit: 3
// expect-stdout: one
// expect-stdout: two
// targets: linux,windows
int main() {
    let i = 0;
    print("one\n");
    print("two\n");
    while (i < 3) {
        i = i + 1;
    }
    return i;
}
