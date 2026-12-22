// targets: kos,kos-arm64
// expect-exit: 0
// kos-ticks: 42
// kos-tick-step: 0

extern int k_rt_syscall(int num, int a1, int a2, int a3, int a4, int a5);

int main() {
    for (i in 0..5) {
        if (k_rt_syscall(24, 0, 0, 0, 0, 0) != 0) { return 1; }
        if (k_rt_syscall(100, 0, 0, 0, 0, 0) != 42) { return 2; }
    }
    return 0;
}
