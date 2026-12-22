// targets: kos,kos-arm64
// expect-exit: 0
// skip-asm: k_rt_target is a direct-backend builtin
// kos-win: 3
// kos-poll: -1
// expect-syscall: 210 * 4194368
// expect-syscall: 212 3
// expect-syscall: 213 3

import "lib/desktop/window.k";

extern int k_rt_reserve(int bytes);

int main() {
    let fb = (u32*)k_rt_reserve(64 * 64 * 4);
    if ((int)fb == 0) { return 1; }

    struct Window win;
    if (!window_open(&win, "err", 64, 64, fb)) { return 2; }
    if (win.backend != WIN_BACKEND_KOS || win.kos_win_id != 3) { return 3; }

    win.key = 99;
    win.buttons = 7;
    win.mx = 10;
    win.my = 20;

    if (window_poll(&win)) { return 4; }
    if (win.open != 0) { return 5; }
    if (win.key != 0 || win.buttons != 0 || win.mx != 0 || win.my != 0) { return 6; }

    struct KosEvent ev;
    ev.key = 11;
    ev.buttons = 22;
    ev.mx = 33;
    ev.my = 44;
    ev.closed = 0;
    if (kos_win_poll(3, &ev)) { return 7; }
    if (ev.closed != 1) { return 8; }
    if (ev.key != 0 || ev.buttons != 0 || ev.mx != 0 || ev.my != 0) { return 9; }

    window_close(&win);
    if (win.kos_win_id != 0) { return 10; }
    window_close(&win);
    return 0;
}
