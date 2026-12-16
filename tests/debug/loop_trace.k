int step_accum(int acc, int n) {
    assert(n >= 0);
    return acc + n;
}

int sum_to(int max_n) {
    let acc = 0;
    let i = 1;
    let steps = 0;
    while (steps < max_n) {
        steps = steps + 1;
        if (i > max_n) {
            return acc;
        }
        acc = step_accum(acc, i);
        i = i + 1;
    }
    return acc;
}

int main() {
    let total = sum_to(5);
    assert(total == 15);
    return total;
}
