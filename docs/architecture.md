# Compiler Architecture

The K compiler is 100% self-hosted in 35 modular `.k` files (listed in [compiler/sources.txt](../compiler/sources.txt)) and compiles directly to native ELF64 and PE32+ binaries with zero external assembler or linker dependencies.

```text
source text
    -> frontend/lexer.k       (UTF-8/ASCII tokenization with byte spans)
    -> frontend/parser_*.k    (iterative Pratt & statement parser -> arena AST)
    -> frontend/sema_*.k      (struct layout, type checking, constant folding, pure checking)
    -> lint/lint_*.k          (NASA Power-of-10 static analyzer)
    -> ir/ir_*.k              (fixed-arena functional SSA IR + forwarding, CSE, alg fold, DCE)
    -> backend/x64/           (DCE reachability, loop-weighted/leaf regalloc, leaf inlining, SIB/fused-branch x64 emission)
    -> format/fmt_*.k         (direct Linux ELF64, Windows PE32+, UEFI PE32+, KrumpyOS kernel ELF64)
```

## Memory & NASA Power-of-10 Discipline

- **Single upfront arena:** `cli_run` reserves one fixed arena (`limit_arena_bytes()`) at startup via `k_rt_reserve`. Every table (tokens, AST, SSA IR, x64 code buffer, fixups, relocations) is carved from that arena with zero post-init heap allocation.
- **Iterative, zero recursion:** All passes (Pratt expression parser, sema worklist, SSA IR lowerer, x64 emitter) use explicit fixed-capacity stacks bounded by `compiler/core/limits.k`.
- **Self-linted:** All 35 compiler modules pass `k lint` (<= 60 lines per function, nesting depth <= 3, bounded fuel loops, checked returns).

## Module Layout

| Directory | Files | Responsibility |
| :--- | :--- | :--- |
| `compiler/core/` | `limits.k`, `arena.k`, `io.k`, `types.k`, `ast.k` | Fixed limits, arena allocator, host file I/O, type encoding, AST storage |
| `compiler/frontend/` | `lexer.k`, `parser_core.k`, `parser_expr.k`, `parser_stmt.k`, `parser_decl.k`, `sema_layout.k`, `sema_check.k` | Lexing, parsing, struct/global layout, type checking, constant folding, `pure` enforcement |
| `compiler/lint/` | `lint_core.k`, `lint_rules.k` | NASA Power-of-10 static analysis (`k lint`) |
| `compiler/ir/` | `ir_core.k`, `ir_lower.k`, `ir_opt.k` | Target-independent fixed-arena functional SSA IR (`k debug ir`), store-to-load forwarding, algebraic simplification, CSE, and DCE |
| `compiler/backend/asm/` | `codegen_abi.k`, `codegen_expr.k`, `codegen_stmt.k` | Textual x86-64 assembly backend (`k compile`) |
| `compiler/backend/x64/` | `x64_buf.k`, `x64_enc.k`, `x64_regalloc.k`, `x64_opt.k`, `x64_emit_expr.k`, `x64_emit_stmt.k`, `x64_kernel.k`, `x64_rt_linux.k`, `x64_rt_win.k` | Direct x86-64 machine-code encoder, DCE reachability, leaf inlining, loop-weighted & leaf register allocation, SIB indexing, fused `cmp+jcc` branches, and minimal OS runtimes |
| `compiler/format/` | `fmt_elf.k`, `fmt_pe.k` | Standalone ELF64 (Linux & KrumpyOS kernel) and PE32+ (Windows & UEFI) emitters |
| `compiler/debug/` | `debug_dump.k` | Token, AST, and x64 assembly/symbol map dumpers |
| `compiler/cli/` | `driver.k`, `cli.k`, `main.k` | CLI command dispatch and pipeline orchestration |

## Targets

- `x86_64-unknown-linux-gnu` (`target = 0`): System V AMD64 ABI, static ELF64 with direct Linux syscalls (`write`, `open`, `read`, `mmap`, `exit`).
- `x86_64-krumpyos` (`target = 1`): Freestanding kernel ELF64 with privileged hardware intrinsics, `interrupt` handlers (`iretq`), and COM1 serial debug/trace output.
- `x86_64-windows` (`target = 2`): Microsoft x64 ABI, standalone PE32+ `.exe` importing only `kernel32.dll`.
- `x86_64-unknown-uefi` (`target = 3`): UEFI PE32+ `BOOTX64.EFI` application.
- **Future AArch64 target:** The target-independent SSA IR in `compiler/ir/` is designed so an AArch64 codegen backend (`ir_emit_arm64.k`) and Mach-O/ELF64 formatter can plug into the same frontend, linter, and IR optimizer.
