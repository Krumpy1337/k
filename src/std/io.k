import "std/str.k";

extern int k_rt_write(int fd, int buf, int len);

void io_write(char* s) {
    let n = str_len(s);
    let w = k_rt_write(1, (int)s, n);
    assert(w >= -1);
}

void io_println(char* s) {
    io_write(s);
    let nl = "\n";
    let w = k_rt_write(1, (int)nl, 1);
    assert(w >= -1);
}
