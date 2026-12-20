struct Canvas {
    u32* px;
    int w;
    int h;
    int stride;
}

const GFX_MAX_SPAN = 16384;

void gfx_canvas_init(struct Canvas* c, u32* px, int w, int h, int stride) {
    assert((int)c != 0 && (int)px != 0);
    assert(w > 0 && h > 0 && stride >= w);
    c.px = px;
    c.w = w;
    c.h = h;
    c.stride = stride;
}

u32 gfx_rgb(int r, int g, int b) {
    return (u32)(((r & 255) << 16) | ((g & 255) << 8) | (b & 255));
}

u32 gfx_argb(int a, int r, int g, int b) {
    return (u32)(((a & 255) << 24) | ((r & 255) << 16) | ((g & 255) << 8) | (b & 255));
}

void gfx_put_pixel(struct Canvas* c, int x, int y, u32 col) {
    assert((int)c != 0 && (int)c.px != 0);
    if (x < 0 || y < 0 || x >= c.w || y >= c.h) { return; }
    c.px[y * c.stride + x] = col;
}

u32 gfx_get_pixel(struct Canvas* c, int x, int y) {
    assert((int)c != 0 && (int)c.px != 0);
    if (x < 0 || y < 0 || x >= c.w || y >= c.h) { return (u32)0; }
    return c.px[y * c.stride + x];
}

void gfx_clear(struct Canvas* c, u32 col) {
    assert((int)c != 0 && (int)c.px != 0);
    assert(c.w > 0 && c.h > 0);
    for (y in 0..GFX_MAX_SPAN) {
        if (y >= c.h) { return; }
        let row = y * c.stride;
        for (x in 0..GFX_MAX_SPAN) {
            if (x >= c.w) { break; }
            c.px[row + x] = col;
        }
    }
}

void gfx_hline(struct Canvas* c, int x, int y, int len, u32 col) {
    assert((int)c != 0 && (int)c.px != 0);
    if (y < 0 || y >= c.h || len <= 0) { return; }
    let x0 = x;
    let x1 = x + len;
    if (x0 < 0) { x0 = 0; }
    if (x1 > c.w) { x1 = c.w; }
    let row = y * c.stride;
    for (i in 0..GFX_MAX_SPAN) {
        if (x0 + i >= x1) { return; }
        c.px[row + x0 + i] = col;
    }
}

void gfx_vline(struct Canvas* c, int x, int y, int len, u32 col) {
    assert((int)c != 0 && (int)c.px != 0);
    if (x < 0 || x >= c.w || len <= 0) { return; }
    let y0 = y;
    let y1 = y + len;
    if (y0 < 0) { y0 = 0; }
    if (y1 > c.h) { y1 = c.h; }
    for (i in 0..GFX_MAX_SPAN) {
        if (y0 + i >= y1) { return; }
        c.px[(y0 + i) * c.stride + x] = col;
    }
}

void gfx_fill_rect(struct Canvas* c, int x, int y, int w, int h, u32 col) {
    assert((int)c != 0 && (int)c.px != 0);
    if (w <= 0 || h <= 0) { return; }
    let y0 = y;
    let y1 = y + h;
    if (y0 < 0) { y0 = 0; }
    if (y1 > c.h) { y1 = c.h; }
    for (i in 0..GFX_MAX_SPAN) {
        if (y0 + i >= y1) { return; }
        gfx_hline(c, x, y0 + i, w, col);
    }
}

void gfx_stroke_rect(struct Canvas* c, int x, int y, int w, int h, u32 col) {
    assert((int)c != 0 && (int)c.px != 0);
    if (w <= 0 || h <= 0) { return; }
    gfx_hline(c, x, y, w, col);
    gfx_hline(c, x, y + h - 1, w, col);
    gfx_vline(c, x, y, h, col);
    gfx_vline(c, x + w - 1, y, h, col);
}

void gfx_bevel_panel(struct Canvas* c, int x, int y, int w, int h, u32 bg, bool sunken) {
    assert((int)c != 0 && w >= 2 && h >= 2);
    let hi = gfx_rgb(240, 240, 240);
    let lo = gfx_rgb(64, 64, 64);
    if (sunken) { let t = hi; hi = lo; lo = t; }
    gfx_fill_rect(c, x, y, w, h, bg);
    gfx_hline(c, x, y, w, hi);
    gfx_vline(c, x, y, h, hi);
    gfx_hline(c, x, y + h - 1, w, lo);
    gfx_vline(c, x + w - 1, y, h, lo);
}

int gfx_iabs(int v) {
    if (v < 0) { return 0 - v; }
    return v;
}

void gfx_line(struct Canvas* c, int x0, int y0, int x1, int y1, u32 col) {
    assert((int)c != 0 && (int)c.px != 0);
    let dx = gfx_iabs(x1 - x0);
    let dy = 0 - gfx_iabs(y1 - y0);
    let sx = -1;
    if (x0 < x1) { sx = 1; }
    let sy = -1;
    if (y0 < y1) { sy = 1; }
    let err = dx + dy;
    let cx = x0;
    let cy = y0;
    for (_ in 0..GFX_MAX_SPAN) {
        gfx_put_pixel(c, cx, cy, col);
        if (cx == x1 && cy == y1) { return; }
        let e2 = err * 2;
        if (e2 >= dy) { err += dy; cx += sx; }
        if (e2 <= dx) { err += dx; cy += sy; }
    }
}

const GFX_MAX_DIAM = 1024;

void gfx_fill_circle(struct Canvas* c, int cx, int cy, int r, u32 col) {
    assert((int)c != 0 && r >= 0);
    let r2 = r * r;
    let diam = r * 2 + 1;
    for (dy in 0..GFX_MAX_DIAM) {
        if (dy >= diam) { return; }
        let oy = dy - r;
        for (dx in 0..GFX_MAX_DIAM) {
            if (dx >= diam) { break; }
            let ox = dx - r;
            if (ox * ox + oy * oy <= r2) { gfx_put_pixel(c, cx + ox, cy + oy, col); }
        }
    }
}

u64 gfx_glyph_bits_digit(int ch) {
    if (ch == 48) { return (u64)15221646; }
    if (ch == 49) { return (u64)4478240; }
    if (ch == 50) { return (u64)15216670; }
    if (ch == 51) { return (u64)15216686; }
    if (ch == 52) { return (u64)20172336; }
    if (ch == 53) { return (u64)32534574; }
    if (ch == 54) { return (u64)15233678; }
    if (ch == 55) { return (u64)32540740; }
    if (ch == 56) { return (u64)15220366; }
    if (ch == 57) { return (u64)15220238; }
    return (u64)0;
}

u64 gfx_glyph_bits_alpha1(int ch) {
    if (ch == 65) { return (u64)15236913; }
    if (ch == 66) { return (u64)31997486; }
    if (ch == 67) { return (u64)15221806; }
    if (ch == 68) { return (u64)30983726; }
    if (ch == 69) { return (u64)32534623; }
    if (ch == 70) { return (u64)32534560; }
    if (ch == 71) { return (u64)15222318; }
    if (ch == 72) { return (u64)18414641; }
    if (ch == 73) { return (u64)14815374; }
    if (ch == 74) { return (u64)7407758; }
    if (ch == 75) { return (u64)18505873; }
    if (ch == 76) { return (u64)17318431; }
    if (ch == 77) { return (u64)18716721; }
    return (u64)0;
}

u64 gfx_glyph_bits_alpha2(int ch) {
    if (ch == 78) { return (u64)18445937; }
    if (ch == 79) { return (u64)15221294; }
    if (ch == 80) { return (u64)31997472; }
    if (ch == 81) { return (u64)15221327; }
    if (ch == 82) { return (u64)31997521; }
    if (ch == 83) { return (u64)15219758; }
    if (ch == 84) { return (u64)32641088; }
    if (ch == 85) { return (u64)18400814; }
    if (ch == 86) { return (u64)18400576; }
    if (ch == 87) { return (u64)18405194; }
    if (ch == 88) { return (u64)18171953; }
    if (ch == 89) { return (u64)18170948; }
    if (ch == 90) { return (u64)32572447; }
    return (u64)0;
}

u64 gfx_glyph_bits_sym(int ch) {
    if (ch == 33) { return (u64)4329476; }
    if (ch == 45) { return (u64)917504; }
    if (ch == 46) { return (u64)131072; }
    if (ch == 47) { return (u64)1082376; }
    if (ch == 58) { return (u64)4259840; }
    if (ch == 61) { return (u64)458752; }
    if (ch == 95) { return (u64)31; }
    return (u64)0;
}

u64 gfx_glyph_bits(int ch) {
    let c = ch;
    if (c >= 97 && c <= 122) { c -= 32; }
    if (c >= 48 && c <= 57) { return gfx_glyph_bits_digit(c); }
    if (c >= 65 && c <= 77) { return gfx_glyph_bits_alpha1(c); }
    if (c >= 78 && c <= 90) { return gfx_glyph_bits_alpha2(c); }
    return gfx_glyph_bits_sym(c);
}

void gfx_draw_char(struct Canvas* c, int x, int y, int ch, u32 col, int scale) {
    assert((int)c != 0 && scale >= 1);
    let bits = gfx_glyph_bits(ch);
    if (bits == (u64)0) { return; }
    for (row in 0..7) {
        let shift = (6 - row) * 5;
        let rmask = (int)((bits >> (u64)shift) & (u64)31);
        for (col_i in 0..5) {
            if (((rmask >> (4 - col_i)) & 1) != 0) {
                gfx_fill_rect(c, x + col_i * scale, y + row * scale, scale, scale, col);
            }
        }
    }
}

void gfx_draw_text(struct Canvas* c, int x, int y, char* text, u32 col, int scale) {
    assert((int)c != 0 && (int)text != 0);
    assert(scale >= 1);
    let p = (u8*)text;
    let cx = x;
    let cy = y;
    for (i in 0..4096) {
        let ch = (int)p[i];
        if (ch == 0) { return; }
        if (ch == 10) {
            cx = x;
            cy += 9 * scale;
        } else {
            gfx_draw_char(c, cx, cy, ch, col, scale);
            cx += 6 * scale;
        }
    }
}
