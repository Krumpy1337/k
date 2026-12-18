// expect-exit: 42
int classify(int v) {
    let r = 0;
    switch (v) {
        case 1:
            r = 10;
        case 2:
            r = r + 20;
            break;
        case 3:
            return 3;
        default:
            r = 7;
    }
    return r;
}

int sum_odd_below(int n) {
    let s = 0;
    for (let i = 0; i < 100; i += 1) {
        if (i >= n) { break; }
        if (i % 2 == 0) { continue; }
        s += i;
    }
    return s;
}

int count_until(int stop) {
    let i = 0;
    let hits = 0;
    while (i < 50) {
        i += 1;
        switch (i % 3) {
            case 0: continue;
            default: hits += 1;
        }
        if (i == stop) { break; }
    }
    return hits;
}

int main() {
    if (classify(1) != 30) { return 1; }
    if (classify(2) != 20) { return 2; }
    if (classify(3) != 3) { return 3; }
    if (classify(9) != 7) { return 4; }
    if (sum_odd_below(10) != 25) { return 5; }
    if (count_until(10) != 7) { return 6; }
    let nested = 0;
    for (let a = 0; a < 3; a += 1) {
        for (let b = 0; b < 3; b += 1) {
            if (b == 2) { break; }
            nested += 1;
        }
    }
    if (nested != 6) { return 7; }
    return 42;
}
