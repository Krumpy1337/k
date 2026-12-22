// targets: linux-arm64
// expect-exit: 0
// expect-syscall: 64 1 * 2
// expect-fail: no syscall '64 1 * 2' in the log

int main() {
    print("x");
    return 0;
}
