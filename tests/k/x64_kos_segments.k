// targets: kos
// expect-exit: 0
// expect-stdout: segments ok
// skip-asm: reads the ELF header that only the direct backend maps
static int table[600];

int word(int at) {
    let p = (u64*)at;
    return (int)p[0];
}

int page_up(int v) {
    return (v + 4095) & (0 - 4096);
}

int check_segment(int ph) {
    let off = word(ph + 8);
    let addr = word(ph + 16);
    if ((off & 4095) != (addr & 4095)) { return 1; }
    return 0;
}

int main() {
    let base = 1073741824;
    let ph = base + 64;
    if (check_segment(ph) != 0) { return 1; }
    if (check_segment(ph + 56) != 0) { return 2; }
    if (check_segment(ph + 112) != 0) { return 3; }
    let code_end = word(ph + 16) + word(ph + 40);
    let ro = word(ph + 56 + 16);
    let ro_end = ro + word(ph + 56 + 40);
    let data = word(ph + 112 + 16);
    if (word(ph + 16) != base) { return 4; }
    if (ro != page_up(code_end)) { return 5; }
    if (data != page_up(ro_end)) { return 6; }
    table[599] = 7;
    if (table[599] != 7 || (int)&table[599] >= data + word(ph + 112 + 40)) { return 7; }
    print("segments ok");
    return 0;
}
