import "std/limits.k";

void mem_copy(u8* dst, u8* src, int n) {
    let i = 0;
    let steps = 0;
    while (steps < limit_std_mem()) {
        steps += 1;
        if (i >= n) { return; }
        dst[i] = src[i];
        i += 1;
    }
    assert(false);
}

void mem_zero(u8* dst, int n) {
    let i = 0;
    let steps = 0;
    while (steps < limit_std_mem()) {
        steps += 1;
        if (i >= n) { return; }
        dst[i] = (u8)0;
        i += 1;
    }
    assert(false);
}

bool mem_eq(u8* a, u8* b, int n) {
    let i = 0;
    let steps = 0;
    while (steps < limit_std_mem()) {
        steps += 1;
        if (i >= n) { return true; }
        if ((int)a[i] != (int)b[i]) { return false; }
        i += 1;
    }
    assert(false);
    return false;
}
