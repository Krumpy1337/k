# Self-Hosted K Compiler (`compiler/`)

This directory contains the complete, standalone, self-hosted K compiler — 26 modular `.k` files listed in `compiler/sources.txt`.

## Architecture

Every module follows NASA's Power of 10 rules (≤60 lines per function, zero call-graph cycles / zero recursion, block nesting depth ≤3, bounded fuel loops, single upfront `k_rt_reserve` arena in `main`, no discarded non-void return values, and zero double pointers):

- **Core & I/O:** `limits.k`, `arena.k`, `io.k`, `lexer.k`
- **Types & AST:** `types.k`, `ast.k` (flat Structure-of-Arrays tables)
- **Iterative Parser (zero recursion):** `parser_core.k`, `parser_expr.k` (explicit-stack Pratt parser), `parser_stmt.k` (explicit block-frame stack), `parser_decl.k`
- **Iterative Semantic Analysis:** `sema_layout.k` (struct layout & locals), `sema_check.k` (explicit worklist type checker)
- **x86-64 Assembly Backend (`k compile`):** `codegen_abi.k`, `codegen_expr.k`, `codegen_stmt.k` (System V, KrumpyOS, and Win64 ABI)
- **Direct x86-64 Machine-Code Backend (`k build`):**
  - `x64_buf.k`, `x64_enc.k` — byte buffer, fixup patcher, peephole `push/pop` elimination, compact encodings
  - `x64_emit_expr.k`, `x64_emit_stmt.k` — iterative x86-64 instruction emitters
  - `x64_rt_linux.k`, `fmt_elf.k` — embedded Linux raw-syscall runtime + static ELF64 writer
  - `x64_rt_win.k`, `fmt_pe.k` — embedded Windows `kernel32.dll` IAT runtime + PE32+ `.exe` writer
- **Driver & CLI:** `driver.k`, `cli.k`, `main.k`

## Rebuilding itself

From the repository root, with `k` installed (or `dist/k` / `dist/k.exe` present):

```powershell
# Windows: Stage 1 -> Stage 2 -> Stage 3 byte-identical PE32+ fixpoint
.\scripts\build-selfhost.ps1
```

```sh
# Linux: Stage 2 == Stage 3 ELF64 fixpoint + Windows PE32+ k.exe + installers
./scripts/build-release.sh 0.1.0
```

For cold-start bootstrap from Rust or running `k lint` on `compiler/*.k`, see the sibling `k-bootstrap` repository.
