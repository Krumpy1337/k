struct Table {
    int len;
    int cap;
}

extern i64 k_rt_reserve(i64 bytes);

void report_step_limit(int limit) {
    print("error: step limit exceeded\n");
}

int scan(int limit) {
    let steps = 0;
    let found = 0;
    while (steps < limit) {
        steps = steps + 1;
        if (found == 1) {
            return steps;
        }
        found = 1;
    }
    report_step_limit(limit);
    return 0;
}

int drain() {
    let steps = 0;
    while (steps < max_steps()) {
        steps = steps + 1;
        if (steps > 5) {
            return steps;
        }
    }
    report_step_limit(max_steps());
    return 0;
}

int count(struct Table* table) {
    let steps = 0;
    while (steps < table.len) {
        steps = steps + 1;
        if (steps == 2) {
            return steps;
        }
    }
    report_step_limit(table.len);
    return 0;
}

int main() {
    let base = k_rt_reserve((i64)4096);
    struct Table table;
    table.len = 3;
    table.cap = 4;
    let total = scan(4) + drain() + count(&table);
    return total;
}
