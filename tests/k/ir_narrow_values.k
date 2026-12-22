// expect-exit: 0

u8 raw_u8(int a) { return a; }
bool raw_bool(int a) { return a; }

int same_type_cast(u8 a, u16 b, u32 c, i32 d) {
    if ((int)(u8)(a + a) != 144) { return 1; }
    if ((int)(u16)(b + b) != 4464) { return 2; }
    if ((int)(u32)(c + c) != 2) { return 3; }
    if ((int)(i32)(d + d) != -2) { return 4; }
    if ((int)(u8)raw_u8(300) != 44) { return 5; }
    if ((int)raw_u8(300) != 300) { return 6; }
    return 0;
}

int bool_storage(int v) {
    let b = true;
    b = v;
    if (b) { return 1; }
    b = raw_bool(v);
    if (b) { return 2; }
    b = (bool)v;
    if (!b) { return 3; }
    return 0;
}

int tail_u8(int n, u8 a) {
    if (n == 0) { return (int)a; }
    return tail_u8(n - 1, (int)a + 200);
}

int tail_one(u8 n) {
    if ((int)n == 4) { return 40; }
    return tail_one((int)n + 129);
}

u8 tail_acc(int n) {
    if (n == 0) { return (u8)0; }
    return (u8)100 + tail_acc(n - 1);
}

int main() {
    let r = same_type_cast((u8)200, (u16)35000, (u32)2147483649, (i32)2147483647);
    if (r != 0) { return r; }
    r = bool_storage(256);
    if (r != 0) { return 20 + r; }
    if (tail_u8(2, 1) != 145) { return 30; }
    if (tail_one(1) != 40) { return 31; }
    if ((int)tail_acc(5) != 500) { return 32; }
    return 0;
}
