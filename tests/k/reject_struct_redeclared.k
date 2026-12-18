// expect-error: duplicate struct `Pair`
// xfail: HEAD has no duplicate-struct check
struct Pair {
    int left;
    int right;
}

struct Pair {
    int left;
    u8 right;
}

int main() {
    return 0;
}
