// expect-exit: 73
enum Color {
    RED,
    GREEN,
    BLUE
}

enum {
    LOW = -3,
    NEXT,
    HEX = 0x10,
    NEG_HEX = -0x20
}

enum Flags {
    A = 1,
    B = 1 << 3,
    C,
    AB = A | B,
    D = C + 1
}

const LIMIT = 4 * 5 - 2;

int pick(int c) {
    switch (c) {
        case RED: return 11;
        case GREEN: return 22;
        case BLUE: return 33;
        default: return 0;
    }
    return 0;
}

int main() {
    if (RED != 0) { return 1; }
    if (BLUE != 2) { return 2; }
    if (LOW != -3) { return 3; }
    if (NEXT != -2) { return 4; }
    if (HEX != 16) { return 5; }
    if (NEG_HEX != -32) { return 6; }
    if (B != 8) { return 7; }
    if (C != 9) { return 8; }
    if (AB != 9) { return 9; }
    if (D != 10) { return 10; }
    if (LIMIT != 18) { return 11; }
    if (pick(GREEN) != 22) { return 12; }
    return pick(BLUE) + GREEN * 4 + LIMIT * 2 + HEX - 16;
}
