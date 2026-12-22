import "lib/desktop/gfx2d.k";
import "lib/sys/win32.k";
import "lib/sys/linux.k";
import "lib/sys/krumpyos.k";

extern int k_rt_target();

const WIN_BACKEND_HEADLESS = 0;
const WIN_BACKEND_WIN32 = 1;
const WIN_BACKEND_KOS = 2;

const WIN_TARGET_KOS_X64 = 8;
const WIN_TARGET_KOS_ARM64 = 9;
const WIN_KOS_MAX_DIM = 65535;
const WIN_KOS_MAX_STUCK_YIELDS = 262144;

struct Window {
    int backend;
    int kos_win_id;
    int w;
    int h;
    int open;
    int key;
    int mx;
    int my;
    int buttons;
    struct Canvas canvas;
    struct Win32Window w32;
}

bool window_is_kos_target() {
    let t = k_rt_target();
    return t == WIN_TARGET_KOS_X64 || t == WIN_TARGET_KOS_ARM64;
}

void window_bind_canvas(struct Window* win, int w, int h, u32* fb) {
    assert((int)win != 0 && (int)fb != 0 && w > 0 && h > 0);
    gfx_canvas_init(&win.canvas, fb, w, h, w);
    win.kos_win_id = 0;
    win.w = w;
    win.h = h;
    win.open = 1;
    win.key = 0;
    win.mx = 0;
    win.my = 0;
    win.buttons = 0;
}

bool window_open_headless(struct Window* win, int w, int h, u32* fb) {
    assert((int)win != 0 && (int)fb != 0 && w > 0 && h > 0);
    win.backend = WIN_BACKEND_HEADLESS;
    window_bind_canvas(win, w, h, fb);
    return true;
}

bool window_open(struct Window* win, char* title, int w, int h, u32* fb) {
    assert((int)win != 0 && (int)title != 0 && (int)fb != 0);
    assert(w > 0 && h > 0);
    window_bind_canvas(win, w, h, fb);
    if (window_is_kos_target()) {
        let id = kos_win_create(title, w, h);
        if (id > 0) {
            win.backend = WIN_BACKEND_KOS;
            win.kos_win_id = id;
            return true;
        }
        if (kos_fb_width() > 0) {
            win.backend = WIN_BACKEND_KOS;
            win.kos_win_id = 0;
            return true;
        }
        win.backend = WIN_BACKEND_HEADLESS;
        win.kos_win_id = 0;
        return true;
    }
    if (win32_available()) {
        if (win32_window_open(&win.w32, title, w, h)) {
            win.backend = WIN_BACKEND_WIN32;
            win.kos_win_id = 0;
            return true;
        }
    }
    win.backend = WIN_BACKEND_HEADLESS;
    win.kos_win_id = 0;
    return true;
}

bool window_poll_kos(struct Window* win) {
    assert((int)win != 0);
    struct KosEvent ev;
    if (win.kos_win_id > 0) {
        let alive = kos_win_poll(win.kos_win_id, &ev);
        win.key = ev.key;
        win.mx = ev.mx;
        win.my = ev.my;
        win.buttons = ev.buttons;
        if (!alive) { win.open = 0; }
        return alive;
    }
    kos_poll_event(&ev);
    win.key = ev.key;
    win.mx = ev.mx;
    win.my = ev.my;
    win.buttons = ev.buttons;
    return true;
}

bool window_poll(struct Window* win) {
    assert((int)win != 0);
    if (win.open == 0) { return false; }
    if (win.backend == WIN_BACKEND_WIN32) {
        let alive = win32_window_poll(&win.w32);
        win.key = win.w32.last_key;
        win.w32.last_key = 0;
        win.mx = win.w32.mouse_x;
        win.my = win.w32.mouse_y;
        win.buttons = win.w32.mouse_btns;
        if (!alive) { win.open = 0; }
        return alive;
    }
    if (win.backend == WIN_BACKEND_KOS && window_is_kos_target()) {
        return window_poll_kos(win);
    }
    return true;
}

void window_present_kos_fb_row(u32* px, int row_off, int y, int max_w) {
    assert((int)px != 0 && max_w > 0);
    let run_x = 0;
    let run_col = px[row_off];
    for (x in 1..max_w) {
        let col = px[row_off + x];
        if (col != run_col) {
            kos_fb_rect(run_x, y, x - run_x, 1, run_col);
            run_x = x;
            run_col = col;
        }
    }
    kos_fb_rect(run_x, y, max_w - run_x, 1, run_col);
}

void window_present_kos_fb(struct Window* win) {
    assert((int)win != 0 && (int)win.canvas.px != 0);
    let packed = kos_fb_packed_size();
    if (packed <= 0) { return; }
    let fb_w = (packed >> 16) & 65535;
    let fb_h = packed & 65535;
    let draw_w = win.canvas.w;
    if (fb_w < draw_w) { draw_w = fb_w; }
    let draw_h = win.canvas.h;
    if (fb_h < draw_h) { draw_h = fb_h; }
    if (draw_w <= 0 || draw_h <= 0) { return; }
    for (y in 0..WIN_KOS_MAX_DIM) {
        if (y >= draw_h) { return; }
        window_present_kos_fb_row(win.canvas.px, y * win.canvas.stride, y, draw_w);
    }
}

void window_present(struct Window* win) {
    assert((int)win != 0 && win.open != 0);
    if (win.backend == WIN_BACKEND_WIN32) {
        win32_window_present(&win.w32, win.canvas.px);
        return;
    }
    if (win.backend == WIN_BACKEND_KOS && window_is_kos_target()) {
        if (win.kos_win_id > 0) {
            kos_win_present(win.kos_win_id, win.canvas.px, win.w, win.h);
            return;
        }
        window_present_kos_fb(win);
    }
}

void window_close(struct Window* win) {
    assert((int)win != 0);
    if (win.backend == WIN_BACKEND_WIN32) {
        win32_window_close(&win.w32);
    }
    if (win.backend == WIN_BACKEND_KOS && window_is_kos_target()) {
        if (win.kos_win_id > 0) {
            kos_win_close(win.kos_win_id);
            win.kos_win_id = 0;
        }
    }
    win.open = 0;
}

u64 window_ticks_ms() {
    if (window_is_kos_target()) { return kos_ticks_ms(); }
    if (win32_available()) { return win32_ticks_ms(); }
    return linux_ticks_ms();
}

bool window_wait_kos_tick(int max_yields) {
    assert(max_yields > 0);
    let last = kos_ticks_ms();
    for (_ in 0..max_yields) {
        kos_yield();
        if (kos_ticks_ms() != last) { return true; }
    }
    return false;
}

void window_sleep_kos(int ms, int max_stuck_yields) {
    assert(ms >= 0);
    let start = kos_ticks_ms();
    for (_ in 0..ms) {
        if (!window_wait_kos_tick(max_stuck_yields)) { return; }
        if (kos_ticks_ms() - start >= (u64)ms) { return; }
    }
}

void window_sleep_ms(int ms) {
    assert(ms >= 0);
    if (window_is_kos_target()) {
        window_sleep_kos(ms, WIN_KOS_MAX_STUCK_YIELDS);
        return;
    }
    if (win32_available()) { win32_sleep_ms(ms); return; }
    linux_sleep_ms(ms);
}
