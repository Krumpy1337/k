// targets: krumpyos
// expect-no-fn: never_called
// expect-fn-max-bytes: irq_tick 80
static u64 ticks;

interrupt void irq_tick() {
    ticks = ticks + 1;
}

int never_called(int n) {
    return n + 1000;
}

void kmain() {
    ticks = 0;
}
