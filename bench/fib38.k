extern int k_rt_reserve(int bytes);
extern int k_rt_write(int fd, int buf, int len);

int fib(int n) {
    if (n <= 1) {
        return n;
    }
    return fib(n - 1) + fib(n - 2);
}

void print_hex(u8* out, u64 val) {
    let hex = "0123456789abcdef";
    let i = 0;
    while (i < 16) {
        let shift = (15 - i) * 4;
        let nib = (int)((val >> (u64)shift) & (u64)15);
        out[i] = (u8)hex[nib];
        i = i + 1;
    }
    out[16] = (u8)10;
    let n = k_rt_write(1, (int)out, 17);
    if (n != 17) {
        return;
    }
}

int main() {
    let mem = k_rt_reserve(4096);
    let out = (u8*)mem;
    let vn = (volatile int*)(mem + 64);
    *vn = 38;

    let checksum = (u64)0;
    let r = 0;
    while (r < 2) {
        let n = *vn + (int)((checksum >> (u64)63) & (u64)1);
        let v = fib(n);
        checksum = checksum ^ (u64)v;
        checksum = (checksum << (u64)5) ^ (checksum >> (u64)3) ^ (u64)r;
        r = r + 1;
    }

    print_hex(out, checksum);
    return 0;
}
