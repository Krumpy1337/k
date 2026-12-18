// expect-error: only available on the freestanding krumpyos target
// xfail: HEAD accepts outb on hosted targets
// targets: linux,windows
int main() {
    outb((u16)1016, (u8)65);
    return 0;
}
