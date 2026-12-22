// targets: kos,kos-arm64,linux-arm64
// expect-exit: 0
// expect-fail: unknown syscall 999

extern int k_rt_syscall(int num, int a1, int a2, int a3, int a4, int a5);

int main() {
    return k_rt_syscall(999, 1, 2, 3, 4, 5);
}
