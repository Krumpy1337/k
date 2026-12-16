#include <stdio.h>

#define GREETING "Hello from C compiled via kc -> k -> ELF64!"

int add(int a, int b) {
    int sum = a + b;
    return sum;
}

int main() {
    puts(GREETING);
    int i = 0;
    while (i < 3) {
        puts("  tick from C!");
        i++;
    }
    return add(0, 0);
}
