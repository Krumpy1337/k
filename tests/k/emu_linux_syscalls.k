// targets: linux
// skip-asm: the test start stub does not define k_rt_write
// expect-exit: 4
// expect-stdout: ping
// expect-syscall: 1 1 * 4
// expect-no-syscall: 200
// expect-no-syscall: 210

extern int k_rt_write(int fd, int buf, int len);

int main() {
    return k_rt_write(1, (int)"ping", 4);
}
