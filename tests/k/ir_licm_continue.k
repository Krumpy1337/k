// expect-exit: 0

int count_after_continue(int n) {
    let x = 0;
    let i = 0;
    let hits = 0;
    while (i < n) {
        if (x * 3 > 12) {
            i += 1;
            hits += 1;
            continue;
        }
        x += 1;
        i += 1;
    }
    return hits;
}

int store_in_nested_if(int n) {
    let x = 1;
    let i = 0;
    let sum = 0;
    while (i < n) {
        sum += x * 5;
        if (i > 1) {
            if (i > 2) { x += 1; }
        }
        i += 1;
    }
    return sum;
}

int main() {
    if (count_after_continue(10) != 5) { return 1; }
    if (store_in_nested_if(6) != 45) { return 2; }
    return 0;
}
