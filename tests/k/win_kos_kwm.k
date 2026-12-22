// targets: kos,kos-arm64
// expect-exit: 0
// skip-asm: k_rt_target is a direct-backend builtin
// kos-win: 7
// kos-fb: 0
// kos-poll: 24386905210689,17592238507291
// expect-syscall: 210 * 20971760
// expect-syscall: 211 7 * 20971760
// expect-syscall: 212 7
// expect-syscall: 213 7
// expect-no-syscall: 200
// expect-no-syscall: 201
// expect-no-syscall: 203

import "lib/desktop/window.k";

extern int k_rt_reserve(int bytes);

int main() {
    let fb = (u32*)k_rt_reserve(320 * 240 * 4);
    if ((int)fb == 0) { return 1; }

    struct Window win;
    if (!window_open(&win, "kwm", 320, 240, fb)) { return 2; }
    if (win.backend != WIN_BACKEND_KOS) { return 3; }
    if (win.kos_win_id != 7) { return 4; }
    if (win.open != 1) { return 5; }
    if (win.w != 320 || win.h != 240) { return 6; }

    window_present(&win);

    if (!window_poll(&win)) { return 7; }
    if (win.open != 1) { return 8; }
    if (win.key != 65) { return 9; }
    if (win.buttons != 127) { return 10; }
    if (win.mx != 1234) { return 11; }
    if (win.my != 5678) { return 12; }

    if (window_poll(&win)) { return 13; }
    if (win.open != 0) { return 14; }
    if (win.key != 27) { return 15; }
    if (win.buttons != 5) { return 16; }
    if (win.mx != 800) { return 17; }
    if (win.my != 4096) { return 18; }

    if (window_poll(&win)) { return 19; }

    window_close(&win);
    if (win.kos_win_id != 0 || win.open != 0) { return 20; }
    window_close(&win);
    if (win.kos_win_id != 0 || win.open != 0) { return 21; }
    return 0;
}
