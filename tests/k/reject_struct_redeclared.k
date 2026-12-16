// expect-error: duplicate struct `Pair`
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
