int check_budget(int spent, int limit) {
    assert(limit > 0);
    assert(spent <= limit);
    return limit - spent;
}

int main() {
    let rem = check_budget(150, 100);
    return rem;
}
