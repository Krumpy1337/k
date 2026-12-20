extern int k_rt_syscall(int num, int a1, int a2, int a3, int a4, int a5);
extern int k_rt_dlopen(int name);
extern int k_rt_dlsym(int lib, int name);

const LINUX_SYS_READ = 0;
const LINUX_SYS_WRITE = 1;
const LINUX_SYS_CLOSE = 3;
const LINUX_SYS_MMAP = 9;
const LINUX_SYS_NANOSLEEP = 35;
const LINUX_SYS_SOCKET = 41;
const LINUX_SYS_CONNECT = 42;
const LINUX_SYS_SENDTO = 44;
const LINUX_SYS_RECVFROM = 45;
const LINUX_SYS_CLOCK_GETTIME = 228;
const LINUX_SYS_OPENAT = 257;

struct LinuxPair {
    u64 a;
    u64 b;
}

static u64 linux_x11_lib;

u64 linux_ticks_ms() {
    struct LinuxPair ts;
    ts.a = (u64)0;
    ts.b = (u64)0;
    let rc = k_rt_syscall(LINUX_SYS_CLOCK_GETTIME, 1, (int)&ts, 0, 0, 0);
    if (rc < 0) { return (u64)0; }
    return ts.a * (u64)1000 + ts.b / (u64)1000000;
}

void linux_sleep_ms(int ms) {
    assert(ms >= 0);
    struct LinuxPair req;
    req.a = (u64)(ms / 1000);
    req.b = (u64)((ms % 1000) * 1000000);
    let _rc = k_rt_syscall(LINUX_SYS_NANOSLEEP, (int)&req, 0, 0, 0, 0);
}

int linux_tcp_connect_ipv4(u32 ipv4_be, int port) {
    assert(port > 0 && port <= 65535);
    let fd = k_rt_syscall(LINUX_SYS_SOCKET, 2, 1, 6, 0, 0);
    if (fd < 0) { return -1; }
    struct LinuxPair sa_buf;
    sa_buf.a = (u64)0;
    sa_buf.b = (u64)0;
    let sa = (u8*)&sa_buf;
    sa[0] = (u8)2; sa[1] = (u8)0;
    sa[2] = (u8)((port >> 8) & 255);
    sa[3] = (u8)(port & 255);
    let p32 = (u32*)&sa_buf;
    p32[1] = ipv4_be;
    let rc = k_rt_syscall(LINUX_SYS_CONNECT, fd, (int)&sa_buf, 16, 0, 0);
    if (rc < 0) {
        let _cl = k_rt_syscall(LINUX_SYS_CLOSE, fd, 0, 0, 0, 0);
        return -1;
    }
    return fd;
}

int linux_tcp_send(int fd, u8* buf, int len) {
    assert(fd >= 0 && len >= 0);
    assert((int)buf != 0 || len == 0);
    return k_rt_syscall(LINUX_SYS_SENDTO, fd, (int)buf, len, 0, 0);
}

int linux_tcp_recv(int fd, u8* buf, int cap) {
    assert(fd >= 0 && cap > 0);
    assert((int)buf != 0);
    return k_rt_syscall(LINUX_SYS_RECVFROM, fd, (int)buf, cap, 0, 0);
}

void linux_tcp_close(int fd) {
    if (fd >= 0) { let _cl = k_rt_syscall(LINUX_SYS_CLOSE, fd, 0, 0, 0, 0); }
}

bool linux_x11_available() {
    if (linux_x11_lib == (u64)0) {
        linux_x11_lib = (u64)k_rt_dlopen((int)"libX11.so.6");
    }
    return linux_x11_lib != (u64)0;
}
