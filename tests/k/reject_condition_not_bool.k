// expect-error: condition
// xfail: HEAD accepts an int condition
int main() {
    let x = 1;
    if (x) {
        return 1;
    }
    return 0;
}
