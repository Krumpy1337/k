// expect-exit: 42
struct Scratch {
    u64 a;
    u64 b;
    u64 c;
    u64 d;
}

u64* column_at(u8* base, int offset) {
    return (u64*)((int)base + offset);
}

int main() {
    struct Scratch scratch;
    let base = (u8*)&scratch;
    let words = column_at(base, 8);
    words[0] = (u64)40;
    words[2] = (u64)2;
    base[0] = (u8)7;
    base[1] = (u8)200;
    if ((int)base[8] != 40) {
        return 1;
    }
    if ((int)base[0] != 7) {
        return 2;
    }
    if ((int)base[1] != 200) {
        return 3;
    }
    let after = (u64*)((int)words + 16);
    if ((int)after[0] != 2) {
        return 4;
    }
    if ((int)scratch.b != 40) {
        return 5;
    }
    return (int)words[0] + (int)words[2];
}
