// targets: linux
// expect-exit: 0
// expect-no-syscall: 1
// expect-fail: syscall 1 was made, want expect-no-syscall

int main() {
    print("x");
    return 0;
}
