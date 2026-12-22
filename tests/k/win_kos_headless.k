// targets: kos,kos-arm64
// expect-exit: 0
// skip-asm: k_rt_target is a direct-backend builtin
// kos-win: -1
// kos-fb: -1
// expect-syscall: 210 * 524296
// expect-syscall: 200
// expect-no-syscall: 201
// expect-no-syscall: 203
// expect-no-syscall: 211
// expect-no-syscall: 212
// expect-no-syscall: 213

import "lib/desktop/window.k";

static u32 fb[64];

int main() {
    if (kos_fb_width() != 0) { return 1; }
    if (kos_fb_height() != 0) { return 2; }

    struct Window win;
    if (!window_open(&win, "headless", 8, 8, fb)) { return 3; }
    if (win.backend != WIN_BACKEND_HEADLESS) { return 4; }
    if (win.kos_win_id != 0) { return 5; }
    if (win.open != 1) { return 6; }

    if (!window_poll(&win)) { return 7; }
    window_present(&win);
    window_close(&win);
    if (win.open != 0 || win.kos_win_id != 0) { return 8; }
    return 0;
}
