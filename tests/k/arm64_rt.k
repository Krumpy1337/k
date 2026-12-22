// targets: kos-arm64
// expect-exit: 0
// expect-stdout: file ok
// expect-syscall: 2 * 577
// expect-syscall: 2 * 0
// expect-syscall: 3
// expect-syscall: 9 0 8192 3 34 -1 0
// expect-syscall: 39 1 2 3 4 5 0
// expect-syscall: 60 0
// skip-asm: the runtime calls have no symbols in asm output
extern int k_rt_reserve(int bytes);
extern int k_rt_argc();
extern int k_rt_argv(int index, int out, int cap);
extern int k_rt_read_file(int path, int path_len, int out, int cap);
extern int k_rt_write_file(int path, int path_len, int data, int len);
extern int k_rt_write(int fd, int buf, int len);
extern int k_rt_syscall(int num, int a1, int a2, int a3, int a4, int a5);

static u8 name[64];

int main() {
    if (k_rt_argc() != 1) { return 1; }
    let n = k_rt_argv(0, (int)name, 64);
    if (n <= 0 || k_rt_argv(1, (int)name, 64) != -1) { return 2; }
    let mem = k_rt_reserve(8192);
    if (mem == 0) { return 3; }
    let path = "out.txt";
    let text = "file ok\n";
    if (k_rt_write_file((int)path, 7, (int)text, 8) != 0) { return 4; }
    if (k_rt_write_file((int)path, 7, (int)text, 8) != 0) { return 5; }
    if (k_rt_read_file((int)path, 7, mem, 8192) != 8) { return 6; }
    if (k_rt_read_file((int)"missing", 7, mem + 100, 10) != -1) { return 7; }
    if (k_rt_write(1, mem, 8) != 8) { return 8; }
    if (k_rt_syscall(39, 1, 2, 3, 4, 5) != 1) { return 9; }
    return 0;
}
