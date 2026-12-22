// targets: kos,kos-arm64
// expect-exit: 0
// expect-syscall: 200
// expect-syscall: 210 320 200
// expect-syscall: 24 0 0 0 0 0

extern int k_rt_syscall(int num, int a1, int a2, int a3, int a4, int a5);

int main() {
    if (k_rt_syscall(200, 0, 0, 0, 0, 0) != 0) { return 1; }
    if (k_rt_syscall(210, 320, 200, 0, 0, 0) != -1) { return 2; }
    if (k_rt_syscall(203, 0, 0, 0, 0, 0) != 0) { return 3; }
    if (k_rt_syscall(100, 0, 0, 0, 0, 0) != 0) { return 4; }
    if (k_rt_syscall(24, 0, 0, 0, 0, 0) != 0) { return 5; }
    if (k_rt_syscall(100, 0, 0, 0, 0, 0) != 1) { return 6; }
    return 0;
}
