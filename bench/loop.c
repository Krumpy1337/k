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

static int64_t add_step(int64_t a, int64_t b) {
    return a + b;
}

static void fill_u8(uint8_t* buf, int64_t n, int64_t seed) {
    int64_t i = 0;
    int64_t v = seed;
    while (i < n) {
        v = add_step(v, i);
        buf[i] = (uint8_t)(v & 255);
        i = i + 1;
    }
}

static int64_t sum_u8(uint8_t* buf, int64_t n) {
    int64_t i = 0;
    int64_t acc = 0;
    while (i < n) {
        acc = add_step(acc, (int64_t)buf[i]);
        i = i + 1;
    }
    return acc;
}

static void fill_u32(uint32_t* buf, int64_t n, int64_t seed) {
    int64_t i = 0;
    int64_t v = seed;
    while (i < n) {
        v = add_step(v, i * 3 + 1);
        buf[i] = (uint32_t)(v & 65535);
        i = i + 1;
    }
}

static int64_t sum_u32(uint32_t* buf, int64_t n) {
    int64_t i = 0;
    int64_t acc = 0;
    while (i < n) {
        acc = add_step(acc, (int64_t)buf[i]);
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
    int64_t n = 4096;
    int64_t rounds = 10000;
    int64_t mem = k_rt_reserve(65536);
    uint8_t* b8 = (uint8_t*)(intptr_t)mem;
    uint32_t* b32 = (uint32_t*)(intptr_t)(mem + 8192);
    uint8_t* out = (uint8_t*)(intptr_t)(mem + 32768);

    uint64_t checksum = 0;
    int64_t r = 0;
    while (r < rounds) {
        fill_u8(b8, n, r + 1);
        int64_t s8 = sum_u8(b8, n);
        fill_u32(b32, n, r + (s8 & 255));
        int64_t s32 = sum_u32(b32, n);
        checksum = checksum ^ ((uint64_t)s8 + ((uint64_t)s32 * (uint64_t)131));
        checksum = (checksum << 5) ^ (checksum >> 3) ^ (uint64_t)r;
        r = r + 1;
    }

    print_hex(out, checksum);
    return 0;
}
