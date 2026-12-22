// targets: linux
// expect-exit: 0
// skip-asm: k_rt_target is a direct-backend builtin
// expect-no-syscall: 200
// expect-no-syscall: 201
// expect-no-syscall: 202
// expect-no-syscall: 203
// expect-no-syscall: 210
// expect-no-syscall: 211
// expect-no-syscall: 212
// expect-no-syscall: 213

import "lib/desktop/window.k";

static u32 fb[16];

int main() {
    struct Window win;
    if (!window_open(&win, "linux", 4, 4, fb)) { return 1; }
    if (win.backend != WIN_BACKEND_HEADLESS) { return 2; }
    if (win.kos_win_id != 0) { return 3; }
    if (win.open != 1) { return 4; }
    if (win.w != 4 || win.h != 4) { return 5; }
    if (!window_poll(&win)) { return 6; }
    gfx_put_pixel(&win.canvas, 1, 1, gfx_rgb(10, 20, 30));
    window_present(&win);
    window_close(&win);
    if (win.open != 0 || win.kos_win_id != 0) { return 7; }

    struct Window win2;
    if (!window_open_headless(&win2, 4, 4, fb)) { return 8; }
    if (win2.backend != WIN_BACKEND_HEADLESS) { return 9; }
    if (win2.kos_win_id != 0 || win2.open != 1) { return 10; }
    window_close(&win2);
    return 0;
}
