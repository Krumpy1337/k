// targets: linux,linux-arm64,macos,kos,kos-arm64
// expect-exit: 0
// expect-insn: linux cpuid
// expect-insn: linux-arm64 wfi
// expect-insn: macos wfi
// expect-insn: kos cpuid
// expect-insn: kos-arm64 wfi
// expect-fail: instruction in the

int main() {
    print("x");
    return 0;
}
