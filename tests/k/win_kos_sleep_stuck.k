// targets: kos,kos-arm64
// expect-exit: 0
// skip-asm: k_rt_target is a direct-backend builtin
// kos-ticks: 50
// kos-tick-step: 0
// expect-syscall: 100
// expect-syscall: 24

import "lib/desktop/window.k";

int main() {
    let t0 = window_ticks_ms();
    if (t0 != (u64)500) { return 1; }

    window_sleep_ms(0);
    window_sleep_ms(16);

    let t1 = window_ticks_ms();
    if (t1 != (u64)500) { return 2; }
    return 0;
}
