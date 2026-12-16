# K External Runtime (`k_rt`)

Freestanding OS I/O runtime for compiled K programs on Linux (`x86_64-unknown-linux-gnu`) and Windows (`x86_64-windows`).

The runtime owns the process entry point (`_start` on Linux, `k_rt_entry` on Windows), initializes argument state, calls the K-compiled symbol `main` (taking no arguments and returning `i64`), and terminates the process with `main`'s return value.

## Runtime API

All runtime functions use C linkage and 64-bit signed integer (`i64`) arguments and return values. Pointers are passed as `i64` addresses.

| Function | Signature | Behavior |
|---|---|---|
| `k_rt_reserve` | `i64 k_rt_reserve(i64 bytes)` | Called once at init to reserve the memory arena (`mmap` on Linux, `VirtualAlloc` on Windows) and returns its base address. K has no globals, so the caller must keep the base. Panics if called more than once, if `bytes <= 0`, or if allocation fails. |
| `k_rt_argc` | `i64 k_rt_argc(void)` | Returns the number of command-line arguments (`>= 0`). |
| `k_rt_argv` | `i64 k_rt_argv(i64 index, i64 buf, i64 cap)` | Copies argument `index` into `buf` (up to `cap` bytes) and returns its byte length, or `-1` if `index` is out of range or `cap` is too small. |
| `k_rt_read_file` | `i64 k_rt_read_file(i64 path_ptr, i64 path_len, i64 buf, i64 cap)` | Reads the file at `(path_ptr, path_len)` into `buf`. Returns bytes read (`>= 0`), or a negative error code if the file cannot be opened/read or exceeds `cap`. |
| `k_rt_write_file` | `i64 k_rt_write_file(i64 path_ptr, i64 path_len, i64 buf, i64 len)` | Creates or truncates the file at `(path_ptr, path_len)` and writes `len` bytes from `buf`. Returns `0` on success, or a negative error code on failure. |
| `k_rt_write` | `i64 k_rt_write(i64 fd, i64 buf, i64 len)` | Writes `len` bytes from `buf` to `fd` (`1` = stdout, `2` = stderr). Returns bytes written (`>= 0`), or a negative error code. |
| `k_rt_exit` | `void k_rt_exit(i64 code)` | Terminates the process immediately with exit status `code`. Does not return. |
| `k_rt_panic` | `void k_rt_panic(i64 msg_ptr, i64 msg_len)` | Writes `(msg_ptr, msg_len)` to stderr (`fd 2`) and exits with code `101`. Does not return. |

Error codes are negative, but their values differ by platform. Linux returns the negated errno. Windows returns a fixed code per failure, for example `-2` for any open failure in `k_rt_read_file`. Callers should test only the sign.

On Windows, arguments and paths go through the ANSI APIs `GetCommandLineA` and `CreateFileA`. They must fit the ANSI code page, and paths are limited to 260 characters.

## Layout

- `linux/k_rt.S` — Freestanding GAS (Intel syntax, SysV AMD64 ABI) implementation using raw Linux syscalls only (no libc).
- `windows/k_rt.c` — Freestanding Win64 C implementation importing only 9 `kernel32.dll` functions (`GetCommandLineA`, `GetStdHandle`, `WriteFile`, `ReadFile`, `CreateFileA`, `GetFileSizeEx`, `CloseHandle`, `VirtualAlloc`, `ExitProcess`), with a pure MSVC command-line parser (`k_rt_parse_cmdline`) and freestanding `memcpy`/`memset`/`memmove`.
- `Makefile` — Builds `build/libk_rt.a`, `build/k_rt_win.o`, and runs the test suite.
- `test/` — Test harness and tests:
  - `k_rt_msabi_shim.c`: `__attribute__((ms_abi))` Linux shim for running Win64-ABI K objects natively on Linux (after `as --64` and `objcopy --redefine-sym main=k_main`).
  - `msabi_caller.s` & `msabi_harness.c`: Win64-ABI 5-argument + shadow-space + `rsp % 16 == 8` + callee-saved (`rdi`/`rsi`/`rbx`) test.
  - `msabi_shim_e2e.s`: Win64-ABI end-to-end test through `k_rt_msabi_shim.c`.
  - `test_cmdline_parser.c`: Host unit tests for `k_rt_parse_cmdline`.
  - `linux_e2e.s` & `linux_api_test.s`: Linux SysV end-to-end and full API tests linked with `ld --build-id=none` against `libk_rt.a`.
  - `win_link_smoke.s`: Minimal Win64 PE link smoke test against `k_rt_win.o` and `-lkernel32`.
  - `run_tests.sh`: Test runner invoked by `make -C runtime test`.

## Build Commands

Build both runtime artifacts (`runtime/build/libk_rt.a` and `runtime/build/k_rt_win.o`):

```sh
make -C runtime
```

Rebuild both artifacts and run all tests:

```sh
make -C runtime test
```

Clean build outputs:

```sh
make -C runtime clean
```

Equivalent direct commands:

```sh
# Linux static archive (deterministic via ar rcD)
as --64 -o runtime/build/k_rt.o runtime/linux/k_rt.S
rm -f runtime/build/libk_rt.a
ar rcD runtime/build/libk_rt.a runtime/build/k_rt.o

# Windows object file (freestanding, kernel32-only)
x86_64-w64-mingw32-gcc -ffreestanding -fno-builtin -nostdlib \
    -mno-stack-arg-probe -Wframe-larger-than=2048 -Werror -O2 \
    -c -o runtime/build/k_rt_win.o runtime/windows/k_rt.c
```

Linking a compiled K program:

```sh
# Linux
ld --build-id=none -o prog prog.o runtime/build/libk_rt.a

# Windows (mingw)
x86_64-w64-mingw32-gcc -nostdlib -Wl,-e,k_rt_entry -Wl,--no-insert-timestamp \
    -o prog.exe prog.o runtime/build/k_rt_win.o -lkernel32
```

## Windows Compiler Flags Explained

`runtime/windows/k_rt.c` is compiled with:

```sh
x86_64-w64-mingw32-gcc -ffreestanding -fno-builtin -nostdlib \
    -mno-stack-arg-probe -Wframe-larger-than=2048 -Werror -O2
```

- `-ffreestanding`: Tells GCC there is no hosted C standard library and that `main` has no special host semantics (matching K's `i64 main(void)` and custom PE entry `k_rt_entry`).
- `-fno-builtin`: Prevents GCC from assuming standard library function behavior or rewriting code into calls to CRT builtins. Combined with our own `memcpy`/`memset`/`memmove`, this ensures no hidden CRT symbols are referenced.
- `-nostdlib`: Excludes all standard C startup objects and default libraries (`msvcrt`/`ucrt`, `libgcc`) so the binary depends strictly on `kernel32.dll`.
- `-mno-stack-arg-probe`: Disables emission of `___chkstk_ms` stack-probing calls, which live in `libgcc` and are unavailable in a `-nostdlib` kernel32-only build.
- `-Wframe-larger-than=2048`: Enforces that every function's stack frame stays well below Windows' 4 KiB stack guard page. Because `-mno-stack-arg-probe` disables stack probing, a frame larger than 4 KiB could skip past the guard page and fault; keeping all buffers in the `VirtualAlloc` arena and capping frames at 2048 bytes prevents this at compile time.
- `-Werror`: Turns every warning—including any frame-size violation from `-Wframe-larger-than=2048`—into a hard build failure.
- `-O2`: Enables standard optimizations for compact, fast runtime code while keeping stack usage minimal.
