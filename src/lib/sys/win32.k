extern int k_rt_dlopen(int name);
extern int k_rt_dlsym(int lib, int name);

struct Win32Window {
    u64 hwnd;
    u64 hdc;
    int w;
    int h;
    int closed;
    int last_key;
    int mouse_x;
    int mouse_y;
    int mouse_btns;
}

static u64 w32_k32;
static u64 w32_u32;
static u64 w32_g32;
static u64 w32_ws2;
static u64 w32_def_proc;
static struct Win32Window* w32_active_win;
static int w32_wsa_ready;
static u8 w32_wc[80];
static u32 w32_rect[4];
static u8 w32_msg[48];
static u32 w32_bmi[11];
static u8 w32_wsa[512];
static u8 w32_sa[16];

u64 win32_sym(u64 mod, char* name) {
    assert((int)name != 0);
    if (mod == (u64)0) { return (u64)0; }
    return (u64)k_rt_dlsym((int)mod, (int)name);
}

bool win32_available() {
    if (w32_k32 == (u64)0) { w32_k32 = (u64)k_rt_dlopen((int)"kernel32.dll"); }
    return w32_k32 != (u64)0;
}

bool win32_load_gui() {
    if (!win32_available()) { return false; }
    if (w32_u32 == (u64)0) { w32_u32 = (u64)k_rt_dlopen((int)"user32.dll"); }
    if (w32_g32 == (u64)0) { w32_g32 = (u64)k_rt_dlopen((int)"gdi32.dll"); }
    return w32_u32 != (u64)0 && w32_g32 != (u64)0;
}

u64 win32_ticks_ms() {
    if (!win32_available()) { return (u64)0; }
    let fn = win32_sym(w32_k32, "GetTickCount64");
    if (fn == (u64)0) { return (u64)0; }
    return (u64)call_fn(fn);
}

void win32_sleep_ms(int ms) {
    assert(ms >= 0);
    if (!win32_available()) { return; }
    let fn = win32_sym(w32_k32, "Sleep");
    if (fn != (u64)0) { let _r = call_fn(fn, (u64)ms); }
}

u64 win32_wndproc(u64 hwnd, u64 msg, u64 wp, u64 lp) {
    let w = w32_active_win;
    if ((int)w != 0 && hwnd == w.hwnd) {
        if ((int)msg == 16 || (int)msg == 2) { w.closed = 1; }
        if ((int)msg == 256) { w.last_key = (int)wp; }
        if ((int)msg == 512) {
            w.mouse_x = (int)(lp & (u64)65535);
            w.mouse_y = (int)((lp >> (u64)16) & (u64)65535);
        }
        if ((int)msg == 513) { w.mouse_btns = w.mouse_btns | 1; }
        if ((int)msg == 514) { w.mouse_btns = w.mouse_btns & (~1); }
    }
    if (w32_def_proc != (u64)0) {
        return (u64)call_fn(w32_def_proc, hwnd, msg, wp, lp);
    }
    return (u64)0;
}

void win32_fill_wc(u8* wc, u64 hinst, u64 hcur) {
    assert((int)wc != 0);
    for (i in 0..80) { wc[i] = (u8)0; }
    let p32 = (u32*)wc;
    let p64 = (u64*)wc;
    p32[0] = (u32)80;
    p32[1] = (u32)35;
    p64[1] = (u64)win32_wndproc;
    p64[3] = hinst;
    p64[5] = hcur;
    p64[6] = (u64)6;
    p64[8] = (u64)"KWindow";
}

bool win32_window_open(struct Win32Window* w, char* title, int width, int height) {
    assert((int)w != 0 && width > 0 && height > 0);
    if (!win32_load_gui()) { return false; }
    w32_def_proc = win32_sym(w32_u32, "DefWindowProcA");
    let fn_gmh = win32_sym(w32_k32, "GetModuleHandleA");
    let fn_lc = win32_sym(w32_u32, "LoadCursorA");
    let fn_rc = win32_sym(w32_u32, "RegisterClassExA");
    let fn_cw = win32_sym(w32_u32, "CreateWindowExA");
    let fn_awr = win32_sym(w32_u32, "AdjustWindowRect");
    let fn_gdc = win32_sym(w32_u32, "GetDC");
    if (fn_rc == (u64)0 || fn_cw == (u64)0 || fn_gdc == (u64)0) { return false; }
    let hinst = (u64)call_fn(fn_gmh, (u64)0);
    let hcur = (u64)call_fn(fn_lc, (u64)0, (u64)32512);
    win32_fill_wc(w32_wc, hinst, hcur);
    let _rc = call_fn(fn_rc, (u64)w32_wc);
    w32_rect[0] = (u32)0; w32_rect[1] = (u32)0; w32_rect[2] = (u32)width; w32_rect[3] = (u32)height;
    if (fn_awr != (u64)0) { let _ar = call_fn(fn_awr, (u64)w32_rect, (u64)13565952, (u64)0); }
    let ow = (int)w32_rect[2] - (int)w32_rect[0];
    let oh = (int)w32_rect[3] - (int)w32_rect[1];
    w.w = width; w.h = height; w.closed = 0; w.last_key = 0; w.mouse_btns = 0;
    w32_active_win = w;
    w.hwnd = (u64)call_fn(fn_cw, (u64)0, (u64)"KWindow", (u64)title, (u64)282001408, (u64)100, (u64)100, (u64)ow, (u64)oh, (u64)0, (u64)0, hinst, (u64)0);
    if (w.hwnd == (u64)0) { return false; }
    w.hdc = (u64)call_fn(fn_gdc, w.hwnd);
    return w.hdc != (u64)0;
}

bool win32_window_poll(struct Win32Window* w) {
    assert((int)w != 0);
    if (w.closed != 0 || !win32_load_gui()) { return false; }
    let fn_pm = win32_sym(w32_u32, "PeekMessageA");
    let fn_tm = win32_sym(w32_u32, "TranslateMessage");
    let fn_dm = win32_sym(w32_u32, "DispatchMessageA");
    if (fn_pm == (u64)0) { return w.closed == 0; }
    for (_ in 0..64) {
        let got = (int)call_fn(fn_pm, (u64)w32_msg, w.hwnd, (u64)0, (u64)0, (u64)1);
        if (got == 0) { break; }
        let _t = call_fn(fn_tm, (u64)w32_msg);
        let _d = call_fn(fn_dm, (u64)w32_msg);
    }
    return w.closed == 0;
}

void win32_window_present(struct Win32Window* w, u32* pixels) {
    assert((int)w != 0 && (int)pixels != 0);
    if (w.hdc == (u64)0 || !win32_load_gui()) { return; }
    let fn_sd = win32_sym(w32_g32, "StretchDIBits");
    if (fn_sd == (u64)0) { return; }
    for (i in 0..11) { w32_bmi[i] = (u32)0; }
    w32_bmi[0] = (u32)40;
    w32_bmi[1] = (u32)w.w;
    w32_bmi[2] = (u32)(0 - w.h);
    w32_bmi[3] = (u32)((32 << 16) | 1);
    let _sd = call_fn(fn_sd, w.hdc, (u64)0, (u64)0, (u64)w.w, (u64)w.h, (u64)0, (u64)0, (u64)w.w, (u64)w.h, (u64)pixels, (u64)w32_bmi, (u64)0, (u64)13369376);
}

void win32_window_close(struct Win32Window* w) {
    assert((int)w != 0);
    if (!win32_load_gui()) { return; }
    if (w.hdc != (u64)0 && w.hwnd != (u64)0) {
        let fn_rdc = win32_sym(w32_u32, "ReleaseDC");
        if (fn_rdc != (u64)0) { let _rr = call_fn(fn_rdc, w.hwnd, w.hdc); }
        w.hdc = (u64)0;
    }
    if (w.hwnd != (u64)0) {
        let fn_dw = win32_sym(w32_u32, "DestroyWindow");
        if (fn_dw != (u64)0) { let _dw = call_fn(fn_dw, w.hwnd); }
        w.hwnd = (u64)0;
    }
    w.closed = 1;
}

bool win32_wsa_init() {
    if (!win32_available()) { return false; }
    if (w32_ws2 == (u64)0) { w32_ws2 = (u64)k_rt_dlopen((int)"ws2_32.dll"); }
    if (w32_ws2 == (u64)0) { return false; }
    if (w32_wsa_ready != 0) { return true; }
    let fn = win32_sym(w32_ws2, "WSAStartup");
    if (fn == (u64)0) { return false; }
    if ((int)call_fn(fn, (u64)514, (u64)w32_wsa) == 0) {
        w32_wsa_ready = 1;
        return true;
    }
    return false;
}

u64 win32_tcp_connect_ipv4(u32 ipv4_be, int port) {
    assert(port > 0 && port <= 65535);
    if (!win32_wsa_init()) { return (u64)0 - (u64)1; }
    let fn_sock = win32_sym(w32_ws2, "socket");
    let fn_conn = win32_sym(w32_ws2, "connect");
    let fn_close = win32_sym(w32_ws2, "closesocket");
    if (fn_sock == (u64)0 || fn_conn == (u64)0) { return (u64)0 - (u64)1; }
    let s = (u64)call_fn(fn_sock, (u64)2, (u64)1, (u64)6);
    if (s == (u64)0 - (u64)1) { return s; }
    for (i in 0..16) { w32_sa[i] = (u8)0; }
    w32_sa[0] = (u8)2; w32_sa[1] = (u8)0;
    w32_sa[2] = (u8)((port >> 8) & 255);
    w32_sa[3] = (u8)(port & 255);
    let p32 = (u32*)w32_sa;
    p32[1] = ipv4_be;
    if ((int)call_fn(fn_conn, s, (u64)w32_sa, (u64)16) != 0) {
        if (fn_close != (u64)0) { let _cl = call_fn(fn_close, s); }
        return (u64)0 - (u64)1;
    }
    return s;
}

int win32_tcp_send(u64 sock, u8* buf, int len) {
    assert((int)buf != 0 && len >= 0);
    if (w32_ws2 == (u64)0) { return -1; }
    let fn = win32_sym(w32_ws2, "send");
    if (fn == (u64)0) { return -1; }
    return (int)call_fn(fn, sock, (u64)buf, (u64)len, (u64)0);
}

int win32_tcp_recv(u64 sock, u8* buf, int cap) {
    assert((int)buf != 0 && cap > 0);
    if (w32_ws2 == (u64)0) { return -1; }
    let fn = win32_sym(w32_ws2, "recv");
    if (fn == (u64)0) { return -1; }
    return (int)call_fn(fn, sock, (u64)buf, (u64)cap, (u64)0);
}

void win32_tcp_close(u64 sock) {
    if (w32_ws2 == (u64)0 || sock == (u64)0 - (u64)1) { return; }
    let fn = win32_sym(w32_ws2, "closesocket");
    if (fn != (u64)0) { let _cl = call_fn(fn, sock); }
}
