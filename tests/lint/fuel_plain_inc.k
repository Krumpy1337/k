// expect-lint: ok
int count_to(int target) {
    let steps = 0;
    while (steps < limit_tokens()) {
        steps = steps + 1;
        if (steps == target) {
            return steps;
        }
    }
    return fail_fuel();
}

int fail_fuel() {
    return 0 - 1;
}
