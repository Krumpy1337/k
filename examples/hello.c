#include <stdio.h>

#define GREETING "Hello from C via kc -> k -> ELF64!"

struct Pair {
    int a;
    int b;
}

int sum_pair(struct Pair* p) {
    return p->a + p->b;
}

int main() {
    puts(GREETING);
    struct Pair pt;
    pt.a = 19;
    pt.b = 23;
    printf("pair sum = ");
    print_int(sum_pair(&pt));
    putchar(10);
    for (int i = 0; i < 3; i++) {
        printf("  loop ");
        print_int(i);
        putchar(10);
    }
    return 0;
}
