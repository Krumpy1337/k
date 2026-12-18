// expect-error: missing return statement in non-void function `pick`
// xfail: HEAD has no missing-return check
int pick(int value) {
    if (value < 0) {
        return 1;
    }
}

int main() {
    return pick(1);
}
