void report_step_limit(int limit) {
    print("error: step limit exceeded\n");
}

int literal_bound() {
    let steps = 0;
    while (steps < 10) {
        steps = steps + 1;
        if (steps == 3) {
            return steps;
        }
    }
    report_step_limit(10);
    return 0;
}

int late_increment(int limit) {
    let steps = 0;
    while (steps < limit) {
        if (steps == 3) {
            return steps;
        }
        steps = steps + 1;
    }
    report_step_limit(limit);
    return 0;
}

int no_early_return(int limit) {
    let steps = 0;
    let sum = 0;
    while (steps < limit) {
        steps = steps + 1;
        sum = sum + steps;
    }
    report_step_limit(limit);
    return sum;
}

int silent_exhaustion(int limit) {
    let steps = 0;
    while (steps < limit) {
        steps = steps + 1;
        if (steps == 3) {
            return steps;
        }
    }
    return 0;
}

int main() {
    let a = literal_bound();
    let b = late_increment(4);
    let c = no_early_return(4);
    let d = silent_exhaustion(4);
    return a + b + c + d;
}
