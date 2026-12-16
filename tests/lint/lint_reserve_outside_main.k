extern i64 k_rt_reserve(i64 bytes);

i64 make_arena() {
    let base = k_rt_reserve((i64)4096);
    return base;
}

int main() {
    let base = make_arena();
    return 0;
}
