import "lib/desktop/window.k";
import "lib/desktop/net.k";
import "lib/core/fmt.k";

extern int k_rt_reserve(int bytes);
extern int k_rt_write(int fd, int buf, int len);

void draw_demo_frame(struct Canvas* c, int tick) {
    gfx_clear(c, gfx_rgb(84, 108, 138));
    gfx_bevel_panel(c, 24, 24, 352, 192, gfx_rgb(192, 192, 192), false);
    gfx_fill_rect(c, 26, 26, 348, 22, gfx_rgb(0, 0, 0));
    gfx_draw_text(c, 34, 30, "K DESKTOP API", gfx_rgb(255, 255, 255), 2);
    gfx_bevel_panel(c, 40, 62, 320, 136, gfx_rgb(212, 212, 212), true);
    gfx_draw_text(c, 52, 76, "GFX2D + WINDOW OK", gfx_rgb(16, 16, 16), 2);
    let bx = 56 + ((tick * 12) % 240);
    gfx_fill_circle(c, bx, 146, 18, gfx_rgb(72, 148, 212));
    gfx_stroke_rect(c, 50, 114, 300, 64, gfx_rgb(80, 80, 80));
}

static u8 ddemo_msg[128];

int main() {
    let ip = (u32)0;
    struct ByteSlice ip_s;
    slice_from_cstr(&ip_s, "127.0.0.1");
    assert(net_parse_ipv4(&ip_s, &ip));
    assert(ip == net_ipv4(127, 0, 0, 1));

    let fb = (u32*)k_rt_reserve(400 * 240 * 4);
    assert((int)fb != 0);
    struct Window win;
    assert(window_open(&win, "K Desktop Demo", 400, 240, fb));
    for (frame in 0..8) {
        if (!window_poll(&win)) { break; }
        draw_demo_frame(&win.canvas, frame);
        window_present(&win);
        window_sleep_ms(16);
    }
    assert(gfx_get_pixel(&win.canvas, 1, 1) == gfx_rgb(84, 108, 138));
    window_close(&win);

    struct Fmt f;
    fmt_init(&f, ddemo_msg, 128);
    fmt_str(&f, "desktop_demo OK: ");
    fmt_i64(&f, win.w);
    fmt_str(&f, "x");
    fmt_i64(&f, win.h);
    fmt_str(&f, " backend=");
    fmt_i64(&f, win.backend);
    fmt_byte(&f, (u8)10);
    let _w = k_rt_write(1, (int)f.buf, f.len);
    return 0;
}
