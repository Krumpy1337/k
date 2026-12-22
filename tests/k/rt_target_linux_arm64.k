// targets: linux-arm64
// expect-exit: 45
// skip-asm: asm backend emits a call to k_rt_target, which has no symbol
extern int k_rt_target();

int main() {
    return 40 + k_rt_target();
}
