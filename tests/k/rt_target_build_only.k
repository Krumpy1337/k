// targets: windows,krumpyos,macos
// expect-fn-max-bytes: tag 24
// skip-asm: asm backend emits a call to k_rt_target, which has no symbol
extern int k_rt_target();

int tag() {
    return 40 + k_rt_target();
}

int main() {
    let f = tag;
    return (int)call_fn(f);
}
