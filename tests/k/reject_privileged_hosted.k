// expect-error: only available on the freestanding krumpyos target
// targets: linux,windows
int main() {
    outb((u16)1016, (u8)65);
    return 0;
}
