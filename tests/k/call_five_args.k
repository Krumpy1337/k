// expect-exit: 0
int check5(int a, int b, int c, int d, int e) {
    if (a != 11) { return 1; }
    if (b != 22) { return 2; }
    if (c != 33) { return 3; }
    if (d != 44) { return 4; }
    if (e != 55) { return 5; }
    return 0;
}

int main() {
    return check5(11, 22, 33, 44, 55);
}
