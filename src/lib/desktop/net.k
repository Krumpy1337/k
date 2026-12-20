import "lib/core/slice.k";
import "lib/core/fmt.k";
import "lib/sys/win32.k";
import "lib/sys/linux.k";

struct TcpConn {
    u64 handle;
    int backend;
    int open;
}

struct HttpResponse {
    int status;
    struct ByteSlice headers;
    struct ByteSlice body;
}

u32 net_ipv4(int a, int b, int c, int d) {
    assert(a >= 0 && a <= 255 && b >= 0 && b <= 255);
    assert(c >= 0 && c <= 255 && d >= 0 && d <= 255);
    return (u32)(a | (b << 8) | (c << 16) | (d << 24));
}

bool net_parse_ipv4(struct ByteSlice* s, u32* out_be) {
    assert((int)s != 0 && (int)out_be != 0);
    let octs = 0;
    let cur = 0;
    let digits = 0;
    let acc = 0;
    for (i in 0..32) {
        if (i >= s.len) { break; }
        let ch = (int)s.ptr[i];
        if (ch == 46) {
            if (digits == 0 || octs >= 3) { return false; }
            acc = acc | (cur << (octs * 8));
            octs += 1; cur = 0; digits = 0;
        }
        if (ch != 46) {
            if (ch < 48 || ch > 57) { return false; }
            cur = cur * 10 + (ch - 48);
            if (cur > 255) { return false; }
            digits += 1;
        }
    }
    if (digits == 0 || octs != 3) { return false; }
    *out_be = (u32)(acc | (cur << 24));
    return true;
}

bool net_tcp_connect_ipv4(struct TcpConn* c, u32 ipv4_be, int port) {
    assert((int)c != 0 && port > 0 && port <= 65535);
    c.open = 0;
    if (win32_available()) {
        let s = win32_tcp_connect_ipv4(ipv4_be, port);
        if (s == (u64)0 - (u64)1) { return false; }
        c.handle = s; c.backend = 1; c.open = 1;
        return true;
    }
    let fd = linux_tcp_connect_ipv4(ipv4_be, port);
    if (fd < 0) { return false; }
    c.handle = (u64)fd; c.backend = 2; c.open = 1;
    return true;
}

int net_tcp_send(struct TcpConn* c, u8* buf, int len) {
    assert((int)c != 0 && c.open != 0);
    if (c.backend == 1) { return win32_tcp_send(c.handle, buf, len); }
    return linux_tcp_send((int)c.handle, buf, len);
}

int net_tcp_recv(struct TcpConn* c, u8* buf, int cap) {
    assert((int)c != 0 && c.open != 0);
    if (c.backend == 1) { return win32_tcp_recv(c.handle, buf, cap); }
    return linux_tcp_recv((int)c.handle, buf, cap);
}

void net_tcp_close(struct TcpConn* c) {
    assert((int)c != 0);
    if (c.open == 0) { return; }
    if (c.backend == 1) { win32_tcp_close(c.handle); }
    else { linux_tcp_close((int)c.handle); }
    c.open = 0;
}

int net_find_hdr_end(u8* raw, int len) {
    assert((int)raw != 0 && len >= 0);
    for (i in 0..65536) {
        if (i + 3 >= len) { return -1; }
        if (raw[i] == (u8)13 && raw[i + 1] == (u8)10 && raw[i + 2] == (u8)13 && raw[i + 3] == (u8)10) {
            return i + 4;
        }
    }
    return -1;
}

int net_parse_http_status(struct ByteSlice* hdrs) {
    let sp = slice_find_byte(hdrs, 0, (u8)32);
    if (sp < 0 || sp + 3 >= hdrs.len) { return 0; }
    let code = 0;
    for (i in 0..3) {
        let ch = (int)hdrs.ptr[sp + 1 + i];
        if (ch < 48 || ch > 57) { return 0; }
        code = code * 10 + (ch - 48);
    }
    return code;
}

bool net_http_parse_response(u8* raw, int raw_len, struct HttpResponse* out) {
    assert((int)raw != 0 && (int)out != 0);
    assert(raw_len >= 0);
    let split = net_find_hdr_end(raw, raw_len);
    if (split < 0) { return false; }
    slice_from_raw(&out.headers, raw, split, split);
    slice_from_raw(&out.body, (u8*)((int)raw + split), raw_len - split, raw_len - split);
    out.status = net_parse_http_status(&out.headers);
    return out.status > 0;
}

static u8 net_req_buf[512];

bool net_http_get_ipv4(u32 ipv4_be, char* host, int port, char* path, u8* out_buf, int out_cap, struct HttpResponse* resp) {
    assert((int)host != 0 && (int)path != 0 && out_cap > 64);
    struct TcpConn conn;
    if (!net_tcp_connect_ipv4(&conn, ipv4_be, port)) { return false; }
    struct Fmt f;
    fmt_init(&f, net_req_buf, 512);
    fmt_str(&f, "GET "); fmt_str(&f, path);
    fmt_str(&f, " HTTP/1.1\r\nHost: "); fmt_str(&f, host);
    fmt_str(&f, "\r\nConnection: close\r\n\r\n");
    let sent = net_tcp_send(&conn, net_req_buf, f.len);
    if (sent != f.len) { net_tcp_close(&conn); return false; }
    let total = 0;
    for (_ in 0..1024) {
        if (total >= out_cap) { break; }
        let n = net_tcp_recv(&conn, (u8*)((int)out_buf + total), out_cap - total);
        if (n <= 0) { break; }
        total += n;
    }
    net_tcp_close(&conn);
    return net_http_parse_response(out_buf, total, resp);
}
