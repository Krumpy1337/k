// expect-exit: 24
int main() {
    let i = 0;
    let count = 0;
    while (i < 4) {
        let j = 0;
        while (j < 6) {
            count = count + 1;
            j = j + 1;
        }
        i = i + 1;
    }
    return count;
}
