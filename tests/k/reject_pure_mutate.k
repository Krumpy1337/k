// expect-error: pure function cannot mutate

static int g;

pure int bad(int x) {
    g = x;
    return g;
}

int main() {
    return bad(1);
}
