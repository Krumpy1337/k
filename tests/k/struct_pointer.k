// expect-exit: 9
struct Counter {
    u8 tag;
    int value;
}

void bump(struct Counter* counter) {
    counter.value = counter.value + 3;
}

int main() {
    struct Counter counter;
    counter.tag = (u8)1;
    counter.value = 3;
    bump(&counter);
    bump(&counter);
    return counter.value;
}
