// targets: linux,windows
// skip-asm: asm backend lowers assert to k_rt_exit and calls k_rt_write, which the test start stub does not define
// expect-exit: 11

import "std/str.k";
import "std/mem.k";
import "std/io.k";

int main() {
    let a = "hello world";
    if (str_starts_with(a, "hello") == false) { return 1; }
    if (str_eq(a, "hello world") == false) { return 2; }
    return str_len(a);
}
