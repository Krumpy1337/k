// expect-exit: 42
struct Pair {
    int left;
    int right;
}

int main() {
    struct Pair pair;
    pair.left = 40;
    pair.right = 2;
    return pair.left + pair.right;
}
