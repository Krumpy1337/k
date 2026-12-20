import "lib/desktop/gfx2d.k";
import "lib/sys/win32.k";
import "lib/sys/linux.k";
import "lib/sys/krumpyos.k";

const WIN_BACKEND_HEADLESS = 0;
const WIN_BACKEND_WIN32 = 1;
const WIN_BACKEND_KOS = 2;

struct Window {
    int backend;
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

void window_bind_canvas(struct Window* win, int w, int h, u32* fb) {
    assert((int)win != 0 && (int)fb != 0 && w > 0 && h > 0);
    gfx_canvas_init(&win.canvas, fb, w, h, w);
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
    if (win32_available()) {
        if (win32_window_open(&win.w32, title, w, h)) {
            win.backend = WIN_BACKEND_WIN32;
            return true;
        }
    }
    if (!win32_available() && kos_fb_width() > 0) {
        win.backend = WIN_BACKEND_KOS;
        return true;
    }
    win.backend = WIN_BACKEND_HEADLESS;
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
    if (win.backend == WIN_BACKEND_KOS) {
        struct KosEvent ev;
        kos_poll_event(&ev);
        win.key = ev.key;
        win.mx = ev.mx;
        win.my = ev.my;
        win.buttons = ev.buttons;
        return true;
    }
    return true;
}

void window_present(struct Window* win) {
    assert((int)win != 0 && win.open != 0);
    if (win.backend == WIN_BACKEND_WIN32) {
        win32_window_present(&win.w32, win.canvas.px);
        return;
    }
    if (win.backend == WIN_BACKEND_KOS) {
        kos_fb_rect(0, 0, 1, 1, win.canvas.px[0]);
    }
}

void window_close(struct Window* win) {
    assert((int)win != 0);
    if (win.backend == WIN_BACKEND_WIN32) {
        win32_window_close(&win.w32);
    }
    win.open = 0;
}

u64 window_ticks_ms() {
    if (win32_available()) { return win32_ticks_ms(); }
    return linux_ticks_ms();
}

void window_sleep_ms(int ms) {
    assert(ms >= 0);
    if (win32_available()) { win32_sleep_ms(ms); return; }
    linux_sleep_ms(ms);
}
