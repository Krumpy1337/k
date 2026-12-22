// targets: linux,windows,linux-arm64,macos,kos,kos-arm64
// expect-exit: 7
// expect-stdout: hello
// expect-insn: linux syscall
// expect-insn: windows call
// expect-insn: linux-arm64 svc
// expect-insn: macos svc
// expect-insn: kos syscall
// expect-insn: kos-arm64 svc

int main() {
    print("hello\n");
    return 7;
}
