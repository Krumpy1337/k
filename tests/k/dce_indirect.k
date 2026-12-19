// expect-exit: 40
// skip-asm: asm backend has no codegen for function addresses or call_fn
// expect-no-fn: never_called
// expect-no-fn: dead_taker
// expect-no-fn: taken_only_when_dead
int never_called(int n) {
    return n + 1000;
}

int taken_only_when_dead(int n) {
    return n + 2000;
}

int dead_taker(int n) {
    let g = taken_only_when_dead;
    return (int)call_fn(g, n);
}

int via_pointer(int n) {
    return n * 2;
}

int main() {
    let f = via_pointer;
    return (int)call_fn(f, 20);
}
