// targets: linux,windows,kos
// expect-exit: 0
struct Outer {
    int head;
    struct Middle mid;
    int tail;
}

struct Middle {
    struct Inner a;
    struct Inner b;
}

struct Inner {
    int x;
    int y;
}

int main() {
    struct Outer first;
    struct Outer second;
    first.tail = 5;
    second.head = 1;
    second.mid.b.y = 9;
    second.tail = 3;
    if ((int)&first.tail - (int)&first.head != 40) { return 1; }
    if (first.tail != 5 || second.head != 1) { return 2; }
    if (second.mid.b.y != 9 || second.tail != 3) { return 3; }
    return 0;
}
