// expect-exit: 55
struct Pair {
    u8 low;
    u16 mid;
    u32 wide;
    u64 big;
    i32 small;
    i64 large;
    char tag;
    bool flag;
}

extern int k_rt_unused(int value);

int mix(int a, int b) {
    let bits = (a & b) | (a ^ b);
    let shifted = (bits << 2) >> 1;
    return shifted + ~0 + 1 - a * b / 1;
}

int main() {
    struct Pair pair;
    pair.tag = '\'';
    pair.flag = true;
    let text = "tab\t quote\" back\\ cr\r nl\n";
    let marks = "{}[]().,;";
    let escaped = '\\';
    let newline = '\n';
    let total = 0;
    if (pair.flag == false) {
        return 1;
    } else {
        total = mix(6, 3);
    }
    while (total <= 40) {
        total = total + (int)text[0];
    }
    if (total != 112) {
        return 2;
    }
    if (total >= 117) {
        return 3;
    }
    if ((int)escaped < (int)newline) {
        return 4;
    }
    if ((int)pair.tag > (int)marks[8]) {
        return 5;
    }
    return total / 2 - 1;
}
