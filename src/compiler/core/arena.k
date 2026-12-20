struct Arena {
    u8* base;
    int used;
    int cap;
}

void arena_init(struct Arena* arena, int base, int cap) {
    arena.base = (u8*)base;
    arena.used = 0;
    arena.cap = cap;
}

u8* arena_bytes(struct Arena* arena, int count) {
    let size = (count + 15) / 16 * 16;
    if (size > arena.cap - arena.used) {
        fail_capacity("arena bytes", arena.cap);
    }
    let block = (u8*)((int)arena.base + arena.used);
    arena.used = arena.used + size;
    return block;
}

u64* arena_words(struct Arena* arena, int count) {
    return (u64*)arena_bytes(arena, count * 8);
}

u32* arena_u32s(struct Arena* arena, int count) {
    return (u32*)arena_bytes(arena, count * 4);
}
