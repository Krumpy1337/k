// targets: kos,kos-arm64
// expect-exit: 0
// skip-asm: k_rt_target is a direct-backend builtin
// kos-win: 5
// kos-ticks: 100
// kos-tick-step: 1
// expect-syscall: 100
// expect-syscall: 24
// expect-syscall: 210 * 1048592
// expect-syscall: 213 5

import "lib/desktop/window.k";

static u32 fb[256];

int main() {
    let t0 = window_ticks_ms();
    if (t0 != (u64)1000) { return 1; }

    window_sleep_ms(0);
    let t1 = window_ticks_ms();
    if (t1 != (u64)1000) { return 2; }

    window_sleep_ms(1);
    let t2 = window_ticks_ms();
    if (t2 != (u64)1010) { return 3; }

    window_sleep_ms(16);
    let t3 = window_ticks_ms();
    if (t3 != (u64)1030) { return 4; }

    struct Window win;
    if (!window_open(&win, "timer", 16, 16, fb)) { return 5; }
    if (win.backend != WIN_BACKEND_KOS || win.kos_win_id != 5) { return 6; }

    let t4 = window_ticks_ms();
    if (t4 != (u64)1030) { return 7; }

    window_sleep_ms(16);
    let t5 = window_ticks_ms();
    if (t5 != (u64)1050) { return 8; }

    window_close(&win);
    return 0;
}
