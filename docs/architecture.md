# Compiler Architecture

The K compiler is written in K, in the modules that [src/compiler/sources.txt](../src/compiler/sources.txt) lists. It writes ELF64, PE32+, and Mach-O64 executables directly, with no external assembler or linker. [src/compiler/main.k](../src/compiler/main.k) imports the same modules in the same order, so one file builds the whole compiler.

```text
source text
    -> frontend/lexer.k       (UTF-8/ASCII tokenization with byte spans)
    -> frontend/parser_*.k    (iterative Pratt & statement parser -> arena AST)
    -> frontend/sema_*.k      (struct layout, type checking, constant folding, pure checking)
    -> lint/lint_*.k          (NASA Power-of-10 static analyzer)
    -> ir/ir_*.k              (fixed-arena functional SSA IR + forwarding, CSE, alg fold, DCE)
    -> backend/x64/           (register allocation, loop and branch fusion, x86-64 machine code)
       or backend/arm64/      (register allocation, AArch64 machine code)
    -> format/fmt_*.k         (ELF64, PE32+, or Mach-O64 file)
```

## Memory & NASA Power-of-10 Discipline

- **Single upfront arena:** `cli_run` reserves one fixed arena (`limit_arena_bytes()`) at startup via `k_rt_reserve`. Every table (tokens, AST, SSA IR, x64 code buffer, fixups, relocations) is carved from that arena with zero post-init heap allocation.
- **Iterative, zero recursion:** All passes (Pratt expression parser, sema worklist, SSA IR lowerer, x64 emitter) use explicit fixed-capacity stacks bounded by `src/compiler/core/limits.k`.
- **Self-linted:** All compiler modules pass `k lint` (<= 60 lines per function, nesting depth <= 3, bounded fuel loops, checked returns).

## Module Layout

| Directory | Files | Responsibility |
| :--- | :--- | :--- |
| `src/compiler/core/` | `limits.k`, `arena.k`, `io.k`, `types.k`, `ast.k` | Fixed limits, arena allocator, host file I/O, type encoding, AST storage |
| `src/compiler/frontend/` | `lexer.k`, `parser_core.k`, `parser_expr.k`, `parser_stmt.k`, `parser_decl.k`, `sema_layout.k`, `sema_check.k` | Lexing, parsing, struct/global layout, type checking, constant folding, `pure` enforcement |
| `src/compiler/lint/` | `lint_core.k`, `lint_rules.k` | NASA Power-of-10 static analysis (`k lint`) |
| `src/compiler/ir/` | `ir_core.k`, `ir_lower.k`, `ir_opt.k` | Target-independent fixed-arena functional SSA IR (`k debug ir`), store-to-load forwarding, algebraic simplification, CSE, and DCE |
| `src/compiler/backend/asm/` | `codegen_abi.k`, `codegen_expr.k`, `codegen_stmt.k` | Textual x86-64 assembly backend (`k compile`) |
| `src/compiler/backend/x64/` | `x64_*.k` | x86-64 encoder, register allocation, instruction selection, loop fusion, kernel intrinsics, and the Linux, kOS, and Windows runtimes |
| `src/compiler/backend/arm64/` | `arm64_*.k` | AArch64 encoder, register allocation, instruction selection, and the Linux, macOS, kOS, and KrumpyOS kernel runtimes |
| `src/compiler/format/` | `fmt_elf.k`, `fmt_pe.k`, `fmt_macho.k`, `fmt_sha256.k` | ELF64 (Linux, kOS, KrumpyOS kernel), PE32+ (Windows, UEFI), and signed Mach-O64 (macOS) writers |
| `src/compiler/debug/` | `debug_dump.k` | Token, AST, and x64 assembly/symbol map dumpers |
| `src/compiler/cli/` | `driver.k`, `cli.k`, `main.k` | CLI command dispatch and pipeline orchestration |

## Targets

- `x86_64-unknown-linux-gnu` (`target = 0`): System V AMD64 ABI, static ELF64 with direct Linux syscalls (`write`, `open`, `read`, `mmap`, `exit`).
- `x86_64-krumpyos` (`target = 1`): Freestanding kernel ELF64 with privileged hardware intrinsics, `interrupt` handlers (`iretq`), and COM1 serial debug/trace output.
- `x86_64-windows` (`target = 2`): Microsoft x64 ABI, standalone PE32+ `.exe` importing only `kernel32.dll`.
- `x86_64-uefi` (`target = 3`): UEFI PE32+ `BOOTX64.EFI` application.
- `aarch64-apple-darwin` (`target = 4`): self-signed Mach-O64 for Apple Silicon.
- `aarch64-unknown-linux-gnu` (`target = 5`): static ELF64 for Linux arm64.
- `aarch64-uefi` (`target = 6`): UEFI PE32+ `BOOTAA64.EFI` application.
- `aarch64-krumpyos` (`target = 7`): freestanding kernel ELF64 with PL011 serial output.
- `x86_64-kos` (`target = 8`): KrumpyOS user program, ELF64 at base `0x40000000`.
- `aarch64-kos` (`target = 9`): the arm64 form of the same user program.

A program reads its own target number with [`k_rt_target()`](language.md#the-target-number).

## kOS user programs

Both kOS targets use one system-call table, which [the self-hosting page](self-hosting.md#system-calls) lists. `src/lib/sys/krumpyos.k` wraps each call. At entry the stack holds `argc`, the `argv` pointers, and a zero, and it is 16-byte aligned. The two CPUs pass arguments differently:

| | x86-64 | arm64 |
| :--- | :--- | :--- |
| Call number | `rax` | `x8` |
| Arguments | `rdi`, `rsi`, `rdx`, `r10`, `r8`, `r9` | `x0` to `x5` |
| Instruction | `syscall` | `svc #0` |

`k_rt_syscall` passes five arguments and sets the sixth to zero.

## Windows on the desktop

`src/lib/desktop/window.k` picks a backend when a program calls `window_open`:

1. On kOS it first asks the window manager, kwm, for a window with call 210.
2. If kwm refuses, it draws on the whole framebuffer with call 201, one call for each run of pixels with the same color. A noisy image needs many calls, so this path can be slow.
3. If there is no framebuffer either, the window is headless. `window_open` still succeeds, and `window_present` does nothing.

On Windows it opens a Win32 window. On Linux and macOS the window is always headless, and the program makes no kOS call.

A kwm window that closes, or a poll that returns an error, makes `window_poll` return false. `window_sleep_ms` on kOS yields until the tick count has moved far enough. It gives up after a fixed number of yields, so a stopped clock cannot hang the program.

## Benchmarks

See [the benchmark results](benchmarks.md).

## Known problems

- The file runtime copies each path into a stack buffer of about 4 KB and does not check the length. A longer path overwrites the stack. The Linux, macOS, and kOS runtimes share this problem.
- `src/lib/sys/linux.k` uses x86-64 system-call numbers. Its timers and sockets are wrong on Linux arm64 and macOS.
