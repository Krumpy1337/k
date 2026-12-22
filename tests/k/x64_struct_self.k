// expect-error: struct contains itself
struct Loop {
    int x;
    struct Loop next;
}

int main() {
    return 0;
}
