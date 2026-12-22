#include <stdint.h>
#include <sys/mman.h>
#include <unistd.h>

static int64_t k_rt_reserve(int64_t bytes) {
    void* p = mmap(NULL, (size_t)bytes, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON, -1, 0);
    return (int64_t)(intptr_t)p;
}

static int64_t k_rt_write(int64_t fd, int64_t buf, int64_t len) {
    return (int64_t)write((int)fd, (const void*)(intptr_t)buf, (size_t)len);
}

static void fill_seq_u8(uint8_t* buf, int64_t n) {
    int64_t i = 0;
    while (i < n) {
        buf[i] = (uint8_t)(i & 255);
        i = i + 1;
    }
}

static int64_t sum_u8(uint8_t* buf, int64_t n) {
    int64_t i = 0;
    int64_t acc = 0;
    while (i < n) {
        acc = acc + (int64_t)buf[i];
        i = i + 1;
    }
    return acc;
}

static void init_u32(uint32_t* buf, int64_t n) {
    int64_t i = 0;
    while (i < n) {
        buf[i] = (uint32_t)((i * 7 + 3) & 65535);
        i = i + 1;
    }
}

static int64_t sum_u32(uint32_t* buf, int64_t n) {
    int64_t i = 0;
    int64_t acc = 0;
    while (i < n) {
        acc = acc + (int64_t)buf[i];
        i = i + 1;
    }
    return acc;
}

static void print_hex(uint8_t* out, uint64_t val) {
    const char* hex = "0123456789abcdef";
    int64_t i = 0;
    while (i < 16) {
        int64_t shift = (15 - i) * 4;
        int64_t nib = (int64_t)((val >> (uint64_t)shift) & (uint64_t)15);
        out[i] = (uint8_t)hex[nib];
        i = i + 1;
    }
    out[16] = (uint8_t)10;
    int64_t n = k_rt_write(1, (int64_t)(intptr_t)out, 17);
    if (n != 17) {
        return;
    }
}

int main(void) {
    int64_t n8 = 16384;
    int64_t n32 = 4096;
    int64_t rounds = 40000;
    int64_t mem = k_rt_reserve(65536);
    uint8_t* b8 = (uint8_t*)(intptr_t)mem;
    uint32_t* b32 = (uint32_t*)(intptr_t)(mem + 16384);
    uint8_t* out = (uint8_t*)(intptr_t)(mem + 49152);
    volatile uint64_t* vseed = (volatile uint64_t*)(intptr_t)(mem + 57344);
    *vseed = (uint64_t)1;

    init_u32(b32, n32);

    uint64_t checksum = *vseed;
    int64_t r = 0;
    while (r < rounds) {
        int64_t cur_n8 = n8 - (int64_t)(checksum & (uint64_t)31);
        fill_seq_u8(b8, cur_n8);
        int64_t idx8 = (int64_t)((checksum >> 5) & (uint64_t)4095);
        b8[idx8] = (uint8_t)(((int64_t)b8[idx8] + (int64_t)(checksum & (uint64_t)255) + r) & 255);
        int64_t s8 = sum_u8(b8, cur_n8);

        int64_t cur_n32 = n32 - (int64_t)((checksum >> 8) & (uint64_t)15);
        int64_t idx32 = (int64_t)((checksum ^ (uint64_t)s8) & (uint64_t)1023);
        b32[idx32] = (uint32_t)(((int64_t)b32[idx32] + (s8 & 65535) + r) & 65535);
        int64_t s32 = sum_u32(b32, cur_n32);

        checksum = checksum ^ ((uint64_t)s8 + ((uint64_t)s32 * (uint64_t)131));
        checksum = (checksum << 5) ^ (checksum >> 3) ^ (uint64_t)r;
        r = r + 1;
    }

    print_hex(out, checksum);
    return 0;
}
