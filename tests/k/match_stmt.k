// targets: x86_64-unknown-linux-gnu x86_64-windows
// expect-exit: 30

pure int score_kind(int k) {
    match (k) {
        case 1: return 10;
        case 2: return 20;
        _: return 0;
    }
    return 0;
}

int main() {
    return score_kind(1) + score_kind(2) + score_kind(99);
}
