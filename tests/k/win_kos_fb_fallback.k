// targets: kos,kos-arm64
// expect-exit: 0
// skip-asm: k_rt_target is a direct-backend builtin
// kos-win: -1
// kos-fb: 262146
// kos-poll: 42950984545
// expect-syscall: 210 * 393219
// expect-syscall: 200
// expect-syscall: 201 0 131073 1122867
// expect-syscall: 201 131072 131073 4478310
// expect-syscall: 201 1 262145 7833753
// expect-syscall: 203
// expect-no-syscall: 211
// expect-no-syscall: 212
// expect-no-syscall: 213

import "lib/desktop/window.k";

static u32 fb[18];

int main() {
    struct Window win;
    if (!window_open(&win, "fb", 6, 3, fb)) { return 1; }
    if (win.backend != WIN_BACKEND_KOS) { return 2; }
    if (win.kos_win_id != 0) { return 3; }
    if (win.open != 1) { return 4; }

    let c1 = (u32)1122867;
    let c2 = (u32)4478310;
    let c3 = (u32)7833753;
    let c_clip = (u32)10066329;

    fb[0] = c1; fb[1] = c1; fb[2] = c2; fb[3] = c2; fb[4] = c_clip; fb[5] = c_clip;
    fb[6] = c3; fb[7] = c3; fb[8] = c3; fb[9] = c3; fb[10] = c_clip; fb[11] = c_clip;
    fb[12] = c_clip; fb[13] = c_clip; fb[14] = c_clip; fb[15] = c_clip; fb[16] = c_clip; fb[17] = c_clip;

    window_present(&win);

    if (!window_poll(&win)) { return 5; }
    if (win.open != 1) { return 6; }
    if (win.key != 97) { return 7; }
    if (win.buttons != 3) { return 8; }
    if (win.mx != 20) { return 9; }
    if (win.my != 10) { return 10; }

    window_close(&win);
    if (win.open != 0 || win.kos_win_id != 0) { return 11; }
    return 0;
}
