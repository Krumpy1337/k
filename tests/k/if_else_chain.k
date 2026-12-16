// expect-exit: 2
int classify(int value) {
    if (value < 10) {
        return 1;
    } else {
        if (value < 100) {
            return 2;
        } else {
            return 3;
        }
    }
}

int main() {
    return classify(42);
}
