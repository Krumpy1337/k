// expect-exit: 55
int main() {
    let i = 0;
    let sum = 0;
    while (i < 10) {
        i = i + 1;
        sum = sum + i;
    }
    return sum;
}
