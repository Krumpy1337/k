// targets: x86_64-unknown-linux-gnu x86_64-windows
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
