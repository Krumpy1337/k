// expect-exit: 12
int ident(int value) {
    return value;
}

struct Byte {
    u8 value;
}

struct Three {
    u8 a;
    u8 b;
    u8 c;
}

int callee(int value) {
    struct Byte one;
    one.value = (u8)value;
    return ident((int)one.value);
}

int main() {
    struct Three three;
    three.a = (u8)1;
    three.b = (u8)2;
    three.c = (u8)3;
    return callee((int)three.a + (int)three.b + (int)three.c) + ident(6);
}
