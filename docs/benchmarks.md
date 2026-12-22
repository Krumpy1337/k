# x86-64 benchmarks

Measured on 2026-12-21. Times are wall-clock milliseconds, including process start.

| Program | K at `7a61e4e` | K after fixes, before speed work | K now | zig cc (clang 22.1.8) -O2 | gcc 16.2.1 -O2 |
|---|---|---|---|---|---|
| `loop_buf` | 532.1 (508.1 to 547.2) | 532.0 (509.8 to 553.4) | 75.7 (73.2 to 81.9) | 249.8 (240.6 to 261.2) | 426.8 (412.2 to 438.2) |
| `fib38` | 558.4 (547.7 to 788.7) | 555.9 (546.2 to 749.0) | 473.8 (466.4 to 503.4) | 338.6 (327.4 to 382.6) | 215.4 (210.3 to 259.0) |
| `loop` | 74.4 (71.9 to 85.9) | 74.6 (73.0 to 80.0) | 71.9 (70.3 to 77.3) | 78.8 (76.3 to 82.8) | 81.6 (79.9 to 83.9) |

Each cell is the median of 15 runs, with the minimum and maximum in parentheses. All five builds of a program print the same checksum.

The compiler building itself, median of 11 runs:

| Compiler | Time | Binary size |
|---|---|---|
| K at `7a61e4e` | 556.4 (543.8 to 742.4) | 487,821 bytes |
| K now | 430.3 (417.8 to 455.1) | 398,027 bytes |

Both compilers built the same source tree, taken just before the new arm64 modules landed. With those modules the compiler binary is 414,465 bytes.

## What the results show

- **`loop_buf`: K is 3.3 times as fast as clang here.** The program fills and sums 16 KB and 16 KB buffers. K sums bytes with `psadbw`, 32 bytes per iteration. This clang build keeps the byte sum scalar and adds 8 bytes per iteration. K recognizes this exact loop shape, so other loops do not get this speedup.
- **`fib38`: K is 15% faster than before, and clang is still 1.4 times as fast as K.** Call overhead limits this program. K pads the stack in every call and compares `n` twice on entry. clang does neither. gcc inlines several levels of the recursion.
- **`loop`: no clear change.** The ranges before and after overlap.

## Method

- The CPU is reported as an Intel Xeon E312xx (Sandy Bridge) in a KVM guest with 16 cores. Every run was pinned to one core.
- Other jobs were running, with a load average between 5 and 10. The builds ran in turn, so each one saw the same noise.
- The clang column uses the `ziglang` 0.17.1 package from PyPI: `zig cc -O2 -target x86_64-linux-gnu -mcpu=x86_64`. A stock clang was not measured.
- The gcc column uses `gcc -O2`.
- The disassembly of the clang `loop_buf` and `fib38` binaries still contains the loops and the recursive calls. The compiler did not replace the work with a constant.

## Run it again

```sh
dist/k build bench/loop_buf.k -o loop_buf_k
gcc -O2 bench/loop_buf.c -o loop_buf_c
time ./loop_buf_k
time ./loop_buf_c
```
