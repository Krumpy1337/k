// expect-exit: 24
static int g;
static u64 tbl[4];

int main() {
    g = 4;
    g += 3;
    tbl[2] = (u64)5;
    tbl[2] *= (u64)3;
    return g + (int)tbl[2] + 2;
}
