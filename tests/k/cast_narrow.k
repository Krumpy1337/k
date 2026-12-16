// expect-exit: 4
int main() {
    let wide = 260;
    let narrow = (u8)wide;
    return (int)narrow;
}
