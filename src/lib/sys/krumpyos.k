extern int k_rt_syscall(int num, int a1, int a2, int a3, int a4, int a5);

const KOS_SYS_READ = 0;
const KOS_SYS_WRITE = 1;
const KOS_SYS_OPEN = 2;
const KOS_SYS_CLOSE = 3;
const KOS_SYS_LSEEK = 8;
const KOS_SYS_MMAP = 9;
const KOS_SYS_BRK = 12;
const KOS_SYS_YIELD = 24;
const KOS_SYS_GETPID = 39;
const KOS_SYS_EXIT = 60;
const KOS_SYS_TICKS = 100;
const KOS_SYS_FB_SIZE = 200;
const KOS_SYS_FB_RECT = 201;
const KOS_SYS_FB_TEXT = 202;
const KOS_SYS_POLL_EVENT = 203;
const KOS_SYS_WIN_CREATE = 210;
const KOS_SYS_WIN_PRESENT = 211;
const KOS_SYS_WIN_POLL = 212;
const KOS_SYS_WIN_CLOSE = 213;

const KOS_O_RDONLY = 0;
const KOS_O_WRONLY = 1;
const KOS_O_CREAT = 64;
const KOS_O_TRUNC = 512;

struct KosEvent {
    int key;
    int buttons;
    int mx;
    int my;
    int closed;
}

int kos_read(int fd, u8* buf, int count) {
    assert(fd >= 0 && count >= 0);
    assert((int)buf != 0 || count == 0);
    return k_rt_syscall(KOS_SYS_READ, fd, (int)buf, count, 0, 0);
}

int kos_write(int fd, u8* buf, int count) {
    assert(fd >= 0 && count >= 0);
    assert((int)buf != 0 || count == 0);
    return k_rt_syscall(KOS_SYS_WRITE, fd, (int)buf, count, 0, 0);
}

int kos_puts(char* s) {
    assert((int)s != 0);
    let p = (u8*)s;
    let n = 0;
    for (i in 0..65536) {
        if ((int)p[i] == 0) { break; }
        n = i + 1;
    }
    return kos_write(1, p, n);
}

int kos_open(char* path, int flags) {
    assert((int)path != 0);
    return k_rt_syscall(KOS_SYS_OPEN, (int)path, flags, 0, 0, 0);
}

int kos_close(int fd) {
    assert(fd >= 0);
    return k_rt_syscall(KOS_SYS_CLOSE, fd, 0, 0, 0, 0);
}

int kos_lseek(int fd, int off, int whence) {
    assert(fd >= 0);
    return k_rt_syscall(KOS_SYS_LSEEK, fd, off, whence, 0, 0);
}

u8* kos_mmap(int bytes) {
    assert(bytes > 0);
    return (u8*)k_rt_syscall(KOS_SYS_MMAP, 0, bytes, 3, 34, -1);
}

int kos_brk(int addr) {
    return k_rt_syscall(KOS_SYS_BRK, addr, 0, 0, 0, 0);
}

void kos_yield() {
    let _rc = k_rt_syscall(KOS_SYS_YIELD, 0, 0, 0, 0, 0);
}

int kos_getpid() {
    return k_rt_syscall(KOS_SYS_GETPID, 0, 0, 0, 0, 0);
}

void kos_exit(int code) {
    let _rc = k_rt_syscall(KOS_SYS_EXIT, code, 0, 0, 0, 0);
}

int kos_ticks_100hz() {
    return k_rt_syscall(KOS_SYS_TICKS, 0, 0, 0, 0, 0);
}

u64 kos_ticks_ms() {
    return (u64)kos_ticks_100hz() * (u64)10;
}

int kos_fb_packed_size() {
    return k_rt_syscall(KOS_SYS_FB_SIZE, 0, 0, 0, 0, 0);
}

int kos_fb_width() {
    let packed = kos_fb_packed_size();
    if (packed < 0) { return 0; }
    return (packed >> 16) & 65535;
}

int kos_fb_height() {
    let packed = kos_fb_packed_size();
    if (packed < 0) { return 0; }
    return packed & 65535;
}

void kos_fb_rect(int x, int y, int w, int h, u32 rgb) {
    assert(w >= 0 && h >= 0);
    let xy = ((x & 65535) << 16) | (y & 65535);
    let wh = ((w & 65535) << 16) | (h & 65535);
    let _rc = k_rt_syscall(KOS_SYS_FB_RECT, xy, wh, (int)rgb, 0, 0);
}

void kos_fb_text(int x, int y, char* s, u32 rgb) {
    assert((int)s != 0);
    let xy = ((x & 65535) << 16) | (y & 65535);
    let _rc = k_rt_syscall(KOS_SYS_FB_TEXT, xy, (int)s, (int)rgb, 0, 0);
}

void kos_poll_event(struct KosEvent* ev) {
    assert((int)ev != 0);
    let rc = k_rt_syscall(KOS_SYS_POLL_EVENT, 0, 0, 0, 0, 0);
    if (rc < 0) {
        ev.key = 0;
        ev.buttons = 0;
        ev.mx = 0;
        ev.my = 0;
        ev.closed = 0;
        return;
    }
    let raw = (u64)rc;
    ev.key = (int)(raw & (u64)255);
    ev.buttons = (int)((raw >> (u64)8) & (u64)255);
    ev.mx = (int)((raw >> (u64)16) & (u64)65535);
    ev.my = (int)((raw >> (u64)32) & (u64)65535);
    ev.closed = 0;
}

int kos_win_create(char* title, int w, int h) {
    assert((int)title != 0);
    assert(w > 0 && w <= 65535 && h > 0 && h <= 65535);
    let wh = (w << 16) | h;
    return k_rt_syscall(KOS_SYS_WIN_CREATE, (int)title, wh, 0, 0, 0);
}

void kos_win_present(int id, u32* pixels, int w, int h) {
    assert(id > 0 && (int)pixels != 0);
    assert(w > 0 && w <= 65535 && h > 0 && h <= 65535);
    let wh = (w << 16) | h;
    let _rc = k_rt_syscall(KOS_SYS_WIN_PRESENT, id, (int)pixels, wh, 0, 0);
}

bool kos_win_poll(int id, struct KosEvent* ev) {
    assert(id > 0 && (int)ev != 0);
    let rc = k_rt_syscall(KOS_SYS_WIN_POLL, id, 0, 0, 0, 0);
    if (rc < 0) {
        ev.key = 0;
        ev.buttons = 0;
        ev.mx = 0;
        ev.my = 0;
        ev.closed = 1;
        return false;
    }
    let raw = (u64)rc;
    ev.key = (int)(raw & (u64)255);
    ev.buttons = (int)((raw >> (u64)8) & (u64)127);
    ev.closed = (int)((raw >> (u64)15) & (u64)1);
    ev.mx = (int)((raw >> (u64)16) & (u64)65535);
    ev.my = (int)((raw >> (u64)32) & (u64)65535);
    return ev.closed == 0;
}

void kos_win_close(int id) {
    assert(id > 0);
    let _rc = k_rt_syscall(KOS_SYS_WIN_CLOSE, id, 0, 0, 0, 0);
}
