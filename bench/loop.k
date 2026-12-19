extern int k_rt_reserve(int bytes);
extern int k_rt_write(int fd, int buf, int len);

int add_step(int a, int b) {
    return a + b;
}

void fill_u8(u8* buf, int n, int seed) {
    let i = 0;
    let v = seed;
    while (i < n) {
        v = add_step(v, i);
        buf[i] = (u8)(v & 255);
        i = i + 1;
    }
}

int sum_u8(u8* buf, int n) {
    let i = 0;
    let acc = 0;
    while (i < n) {
        acc = add_step(acc, (int)buf[i]);
        i = i + 1;
    }
    return acc;
}

void fill_u32(u32* buf, int n, int seed) {
    let i = 0;
    let v = seed;
    while (i < n) {
        v = add_step(v, i * 3 + 1);
        buf[i] = (u32)(v & 65535);
        i = i + 1;
    }
}

int sum_u32(u32* buf, int n) {
    let i = 0;
    let acc = 0;
    while (i < n) {
        acc = add_step(acc, (int)buf[i]);
        i = i + 1;
    }
    return acc;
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
    let n = 4096;
    let rounds = 10000;
    let mem = k_rt_reserve(65536);
    let b8 = (u8*)mem;
    let b32 = (u32*)(mem + 8192);
    let out = (u8*)(mem + 32768);

    let checksum = (u64)0;
    let r = 0;
    while (r < rounds) {
        fill_u8(b8, n, r + 1);
        let s8 = sum_u8(b8, n);
        fill_u32(b32, n, r + (s8 & 255));
        let s32 = sum_u32(b32, n);
        checksum = checksum ^ ((u64)s8 + ((u64)s32 * (u64)131));
        checksum = (checksum << (u64)5) ^ (checksum >> (u64)3) ^ (u64)r;
        r = r + 1;
    }

    print_hex(out, checksum);
    return 0;
}
