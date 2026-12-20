struct FrameArena {
    u8* base;
    int cap;
    int used;
}

const POOL_MAX_INIT = 65536;

void farena_init(struct FrameArena* a, u8* buf, int cap) {
    assert((int)buf != 0);
    assert(cap > 0);
    a.base = buf;
    a.cap = cap;
    a.used = 0;
}

void farena_reset(struct FrameArena* a) {
    assert(a.cap > 0);
    assert(a.used >= 0);
    a.used = 0;
}

int farena_mark(struct FrameArena* a) {
    assert(a.used >= 0 && a.used <= a.cap);
    return a.used;
}

void farena_rewind(struct FrameArena* a, int mark) {
    assert(mark >= 0 && mark <= a.used);
    assert(a.cap > 0);
    a.used = mark;
}

int farena_remaining(struct FrameArena* a) {
    assert(a.cap >= a.used);
    assert(a.used >= 0);
    return a.cap - a.used;
}

u8* farena_alloc_aligned(struct FrameArena* a, int bytes, int align) {
    assert(bytes >= 0);
    assert(align >= 1 && (align & (align - 1)) == 0);
    let mask = align - 1;
    let off = (a.used + mask) & (~mask);
    if (off + bytes > a.cap) { return (u8*)0; }
    a.used = off + bytes;
    return (u8*)((int)a.base + off);
}

u8* farena_alloc(struct FrameArena* a, int bytes) {
    assert(bytes >= 0);
    assert(a.cap > 0);
    return farena_alloc_aligned(a, bytes, 8);
}

u8* farena_zero_alloc(struct FrameArena* a, int bytes) {
    assert(bytes >= 0 && bytes <= 1048576);
    let p = farena_alloc_aligned(a, bytes, 8);
    if ((int)p == 0) { return p; }
    for (i in 0..1048576) {
        if (i >= bytes) { break; }
        p[i] = (u8)0;
    }
    return p;
}

struct GenPool {
    u8* slots;
    u32* gens;
    u32* free_idx;
    int slot_bytes;
    int cap;
    int free_top;
    int live_count;
}

int gpool_align8(int n) {
    assert(n >= 0);
    return (n + 7) & (~7);
}

int gpool_buffer_bytes(int slot_bytes, int cap) {
    assert(slot_bytes > 0);
    assert(cap > 0 && cap <= POOL_MAX_INIT);
    let sbytes = gpool_align8(slot_bytes) * cap;
    return sbytes + cap * 8;
}

void gpool_init(struct GenPool* p, u8* backing, int backing_bytes, int slot_bytes, int cap) {
    assert((int)backing != 0);
    assert(cap > 0 && cap <= POOL_MAX_INIT);
    let sstride = gpool_align8(slot_bytes);
    assert(backing_bytes >= sstride * cap + cap * 8);
    p.slots = backing;
    p.gens = (u32*)((int)backing + sstride * cap);
    p.free_idx = (u32*)((int)backing + sstride * cap + cap * 4);
    p.slot_bytes = sstride;
    p.cap = cap;
    p.free_top = cap;
    p.live_count = 0;
    for (i in 0..POOL_MAX_INIT) {
        if (i >= cap) { return; }
        p.gens[i] = (u32)1;
        p.free_idx[i] = (u32)(cap - 1 - i);
    }
}

u64 gpool_alloc(struct GenPool* p) {
    assert(p.cap > 0);
    assert(p.free_top >= 0 && p.free_top <= p.cap);
    if (p.free_top == 0) { return (u64)0; }
    p.free_top -= 1;
    let idx = (int)p.free_idx[p.free_top];
    let gen = (int)p.gens[idx];
    p.live_count += 1;
    return ((u64)gen << (u64)32) | (u64)(idx + 1);
}

bool gpool_is_valid(struct GenPool* p, u64 handle) {
    assert(p.cap > 0);
    if (handle == (u64)0) { return false; }
    let idx = (int)(handle & (u64)4294967295) - 1;
    let gen = (int)(handle >> (u64)32);
    if (idx < 0 || idx >= p.cap) { return false; }
    return (int)p.gens[idx] == gen;
}

u8* gpool_get(struct GenPool* p, u64 handle) {
    assert(p.slot_bytes > 0);
    if (!gpool_is_valid(p, handle)) { return (u8*)0; }
    let idx = (int)(handle & (u64)4294967295) - 1;
    return (u8*)((int)p.slots + idx * p.slot_bytes);
}

bool gpool_free(struct GenPool* p, u64 handle) {
    assert(p.cap > 0);
    if (!gpool_is_valid(p, handle)) { return false; }
    let idx = (int)(handle & (u64)4294967295) - 1;
    let next_gen = (int)p.gens[idx] + 1;
    if (next_gen <= 0 || next_gen >= 2147483647) { next_gen = 1; }
    p.gens[idx] = (u32)next_gen;
    p.free_idx[p.free_top] = (u32)idx;
    p.free_top += 1;
    p.live_count -= 1;
    return true;
}
