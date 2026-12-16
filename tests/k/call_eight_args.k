// expect-exit: 0
int check8(int a, int b, int c, int d, int e, int f, int g, int h) {
    if (a != 11) { return 1; }
    if (b != 22) { return 2; }
    if (c != 33) { return 3; }
    if (d != 44) { return 4; }
    if (e != 55) { return 5; }
    if (f != 66) { return 6; }
    if (g != 77) { return 7; }
    if (h != 88) { return 8; }
    return 0;
}

int main() {
    return check8(11, 22, 33, 44, 55, 66, 77, 88);
}
