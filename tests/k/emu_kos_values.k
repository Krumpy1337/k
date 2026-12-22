// targets: kos,kos-arm64
// expect-exit: 0
// kos-fb: 0x05000320
// kos-win: 3
// kos-poll: 65,-9,32768
// kos-ticks: 500
// kos-tick-step: 10
// expect-syscall: 201 * 0x00100010 255
// expect-syscall: 213 3
// expect-no-syscall: 202

extern int k_rt_syscall(int num, int a1, int a2, int a3, int a4, int a5);

int main() {
    if (k_rt_syscall(200, 0, 0, 0, 0, 0) != 83886880) { return 1; }
    if (k_rt_syscall(210, 320, 200, 0, 0, 0) != 3) { return 2; }
    if (k_rt_syscall(203, 0, 0, 0, 0, 0) != 65) { return 3; }
    if (k_rt_syscall(212, 3, 0, 0, 0, 0) != -9) { return 4; }
    if (k_rt_syscall(212, 3, 0, 0, 0, 0) != 32768) { return 5; }
    if (k_rt_syscall(203, 0, 0, 0, 0, 0) != 32768) { return 6; }
    if (k_rt_syscall(100, 0, 0, 0, 0, 0) != 500) { return 7; }
    if (k_rt_syscall(24, 0, 0, 0, 0, 0) != 0) { return 8; }
    if (k_rt_syscall(100, 0, 0, 0, 0, 0) != 510) { return 9; }
    if (k_rt_syscall(201, 7, 1048592, 255, 0, 0) != 0) { return 10; }
    return k_rt_syscall(213, 3, 0, 0, 0, 0);
}
