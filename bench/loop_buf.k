extern int k_rt_reserve(int bytes);
extern int k_rt_write(int fd, int buf, int len);

void fill_seq_u8(u8* buf, int n) {
    let i = 0;
    while (i < n) {
        buf[i] = (u8)(i & 255);
        i = i + 1;
    }
}

int sum_u8(u8* buf, int n) {
    let i = 0;
    let acc = 0;
    while (i < n) {
        acc = acc + (int)buf[i];
        i = i + 1;
    }
    return acc;
}

void init_u32(u32* buf, int n) {
    let i = 0;
    while (i < n) {
        buf[i] = (u32)((i * 7 + 3) & 65535);
        i = i + 1;
    }
}

int sum_u32(u32* buf, int n) {
    let i = 0;
    let acc = 0;
    while (i < n) {
        acc = acc + (int)buf[i];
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
    let n8 = 16384;
    let n32 = 4096;
    let rounds = 40000;
    let mem = k_rt_reserve(65536);
    let b8 = (u8*)mem;
    let b32 = (u32*)(mem + 16384);
    let out = (u8*)(mem + 49152);
    let vseed = (volatile u64*)(mem + 57344);
    *vseed = (u64)1;

    init_u32(b32, n32);

    let checksum = *vseed;
    let r = 0;
    while (r < rounds) {
        let cur_n8 = n8 - (int)(checksum & (u64)31);
        fill_seq_u8(b8, cur_n8);
        let idx8 = (int)((checksum >> (u64)5) & (u64)4095);
        b8[idx8] = (u8)(((int)b8[idx8] + (int)(checksum & (u64)255) + r) & 255);
        let s8 = sum_u8(b8, cur_n8);

        let cur_n32 = n32 - (int)((checksum >> (u64)8) & (u64)15);
        let idx32 = (int)((checksum ^ (u64)s8) & (u64)1023);
        b32[idx32] = (u32)(((int)b32[idx32] + (s8 & 65535) + r) & 65535);
        let s32 = sum_u32(b32, cur_n32);

        checksum = checksum ^ ((u64)s8 + ((u64)s32 * (u64)131));
        checksum = (checksum << (u64)5) ^ (checksum >> (u64)3) ^ (u64)r;
        r = r + 1;
    }

    print_hex(out, checksum);
    return 0;
}
