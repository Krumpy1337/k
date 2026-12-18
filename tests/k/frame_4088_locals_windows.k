// expect-error: stack frame of 4096 bytes
// xfail: HEAD has no 4096-byte frame limit on Windows
// targets: windows
struct Line {
    u64 a;
    u64 b;
    u64 c;
    u64 d;
    u64 e;
    u64 f;
    u64 g;
    u64 h;
}

struct Page {
    struct Line a;
    struct Line b;
    struct Line c;
    struct Line d;
    struct Line e;
    struct Line f;
    struct Line g;
    struct Line h;
}

int main() {
    struct Page p1;
    struct Page p2;
    struct Page p3;
    struct Page p4;
    struct Page p5;
    struct Page p6;
    struct Page p7;
    struct Line l1;
    struct Line l2;
    struct Line l3;
    struct Line l4;
    struct Line l5;
    struct Line l6;
    struct Line l7;
    let i1 = 1;
    let i2 = 2;
    let i3 = 3;
    let i4 = 4;
    let i5 = 5;
    let i6 = 6;
    let i7 = 7;
    return i1 + i2 + i3 + i4 + i5 + i6 + i7;
}
