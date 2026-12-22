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

static int64_t fib(int64_t n) {
    if (n <= 1) {
        return n;
    }
    return fib(n - 1) + fib(n - 2);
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
    int64_t mem = k_rt_reserve(4096);
    uint8_t* out = (uint8_t*)(intptr_t)mem;
    volatile int64_t* vn = (volatile int64_t*)(intptr_t)(mem + 64);
    *vn = 38;

    uint64_t checksum = 0;
    int64_t r = 0;
    while (r < 2) {
        int64_t n = *vn + (int64_t)((checksum >> 63) & (uint64_t)1);
        int64_t v = fib(n);
        checksum = checksum ^ (uint64_t)v;
        checksum = (checksum << 5) ^ (checksum >> 3) ^ (uint64_t)r;
        r = r + 1;
    }

    print_hex(out, checksum);
    return 0;
}
