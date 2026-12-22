// targets: linux-arm64
// expect-exit: 0
// expect-syscall: 56 -100 * 577
// expect-syscall: 56 -100 * 0

extern int k_rt_read_file(int path, int path_len, int buf, int cap);
extern int k_rt_write_file(int path, int path_len, int buf, int len);

static u8 buf[16];

int main() {
    let path = (int)"out.txt";
    if (k_rt_write_file(path, 7, (int)"first text", 10) != 0) { return 1; }
    if (k_rt_write_file(path, 7, (int)"short", 5) != 0) { return 2; }
    let got = k_rt_read_file(path, 7, (int)&buf[0], 16);
    if (got != 5) { return 100 + got; }
    if ((int)buf[4] != 116) { return 3; }
    if (k_rt_read_file((int)"none.txt", 8, (int)&buf[0], 16) >= 0) { return 4; }
    if (k_rt_read_file((int)"../out.txt", 10, (int)&buf[0], 16) >= 0) { return 5; }
    return 0;
}
