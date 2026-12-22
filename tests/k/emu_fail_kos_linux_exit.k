// targets: kos
// expect-exit: 0
// expect-fail: unknown syscall 93

extern int k_rt_syscall(int num, int a1, int a2, int a3, int a4, int a5);

int main() {
    return k_rt_syscall(93, 0, 0, 0, 0, 0);
}
