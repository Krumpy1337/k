# Changelog

All notable changes to K will be recorded here. The project is pre-1.0, so syntax and compiler behavior may change between releases.

## Unreleased

- **Repository layout (`src/`) & library skeleton:** Moved `compiler/`, `std/`, and `tools/` under `src/` with automatic `src/` import fallback in `driver.k` (`import "std/..."`, `import "lib/..."`), added `src/lib/{core,sys,desktop}/` module skeleton, and removed unused `linker/`.
- **Compiler & IR optimizations:** Added 0/1-parameter leaf/constant function inlining in `ir_opt.k` (eliminating `limit_*()` calls inside hot loops), generalized power-of-2 `*`, unsigned `/`, and unsigned `%` strength reduction, x86-64 IR loop-weighted register allocation + `i32` immediate folding + local-register store fusion (`x64_ir_regalloc.k`, `x64_ir_emit.k`), `u8`/`u32` arena table packing (cutting compiler arena from 128 MiB to 96 MiB), and FNV-1a hash-indexed `sema_find_fn` / `sema_find_global` / `sema_find_const` lookup (`sema_layout.k`).
- **Unified functional SSA IR ("hourglass waist"):** Routed all 8 `x86_64` and `aarch64` targets through `compiler/ir/` via `x64_ir_regalloc.k` / `x64_ir_emit.k` and `arm64_regalloc.k` / `arm64_emit.k`, removing the duplicate AST-direct x86-64 emitter. Added `%mem` memory-generation tokens, `%io` linear hardware-effect tokens, `IR_BLK_ARG` / `IR_BLK_PARAM` block parameters for short-circuit `&&` / `||`, and provenance alias analysis.
- **Structural NASA Rule 2 & pointer qualifiers:** Added bounded range loops `for (i in start..bound) { ... } [else { ... }]` (with immutable `const int` loop variable `i` and optional exhaustion `else` block), `const T*` read-only pointer enforcement in `sema_check.k`, and `volatile T*` automatic lowering to `%io`-pinned volatile loads/stores.
- **Full AArch64 & Apple Silicon parity (`dist/k-macos-arm64`, `dist/k-linux-arm64`, `aarch64-uefi`, `aarch64-krumpyos`):** Added `arm64_rt.k` (all 10 `k_rt_*` host functions + PL011 UART freestanding runtime), `__DATA,__bss` + self-signed `LC_CODE_SIGNATURE` Mach-O64 emission, `f64` hardware FP, `>8` stack arguments, `aarch64-uefi` (`BOOTAA64.EFI`), `aarch64-krumpyos` ELF64, and `mmio_read8..64`, `mmio_write8..64`, `wfi`, `ic_iallu`, `read_cntfrq`, `psci_call` builtins.
- **AArch64 backend (`aarch64-apple-darwin` & `aarch64-unknown-linux-gnu`):** Added `compiler/backend/arm64/` (`arm64_enc.k`, `arm64_emit.k`) and `compiler/format/fmt_macho.k` lowering directly from `compiler/ir/` SSA IR to native Apple Silicon Mach-O64 and ARM64 Linux ELF64 executables.
- **Module `import` & `std/` library:** Added `import "path.k";` with relative/CWD resolution and deduplication plus a zero-GC `std/` (`std/limits.k`, `std/mem.k`, `std/str.k`, `std/io.k`).
- **One-command `k run` & `match` control flow:** Added `k run <srcs...>` (compile and execute in one command) and `match (x) { case ...: _: ... }` syntax.
- **Functional SSA IR middle-end (`compiler/ir/`):** Added a fixed-arena, target-independent SSA IR (`ir_core.k`, `ir_lower.k`, `ir_opt.k`) with `k debug ir <srcs...>`, block-local store-to-load forwarding, algebraic simplification, constant folding, common subexpression elimination (CSE), and dead-instruction elimination (DCE).
- **Opt-in `pure` functions:** Added `pure` function qualifier enforced in `sema_check.k` (rejects global/pointer mutation and impure calls/intrinsics while allowing `assert`).
- **x86-64 optimizer pass:** Added unused-function dead-code elimination (`x64_opt.k`), register-direct binary ops, x86 SIB indexed loads/stores, fused `cmp + jcc` branches, loop-weighted/sub-64-bit/leaf register allocation, and small leaf-function inlining (~3.4x faster loop throughput, ~1.8x faster than MSVC `/Od`).
- **Compound assignment operators:** Added `%=`, `&=`, `|=`, `^=`, `<<=`, and `>>=` alongside `+=`, `-=`, `*=`, and `/=` across locals, globals, struct fields, pointer dereferences (`*p`), and indexed elements (`p[i]`). Fixed double resolution on global/array targets and added a semantic check rejecting function calls inside compound assignment targets (`compound assignment target must not contain calls`).
- **Constants and enums with constant-expression initializers:** Added compile-time constant expression evaluation in `const` and named/anonymous `enum` declarations (supporting explicit, negative, and hex values, implicit auto-increment, and references to earlier constants while rejecting forward references and non-constant initializers).
- **Constant folding:** Extended compile-time folding in semantic analysis to integer-literal expressions using `/`, `%`, `<<`, `>>`, `~`, and the other arithmetic/bitwise operators, guarding division/modulo by `0`, `(INT_MIN, -1)`, and shifts outside `0`–`63`.
- **x86-64 immediate & strength-reduction codegen:** Added immediate-form ALU, multiply, shift, and compare encodings (`imm8`/`imm32`), power-of-two strength reduction for `*`, unsigned `/`, and unsigned `%`, and statement-level stack-depth assertions.
- **Assembly backend (`k compile`):** Added `for`, `break`, `continue`, and `switch`. Before this change the backend emitted every case body in sequence and overflowed its statement stack on `for`. It now also prints `INT_MIN` immediates correctly.
- **Bootstrap scripts:** `build-release.sh` and `build-selfhost.ps1` build Stage 1 with the host compiler before the Stage 2 == Stage 3 check, so an older host such as `dist/k-head` can bootstrap a changed code generator.
- **Semantic checks:** Rejected `break` outside a loop or `switch`, `continue` outside a loop, non-constant `case` labels, assignment to constants and other non-assignable targets, and duplicate constant names. Each of these used to compile and then crash or miscompile.
- **Test runner (`scripts/test-k.sh`):** Added a unified fixture runner exercising the direct x64 backend, the assembly (`k compile` → `as` → `ld`) backend, and `tests/lint/` checks.

## 0.1.0 - 2026-12-16 (Standalone Self-Hosted Release)

- **Full self-hosting & Power of 10 overhaul:** Rebuilt the K-written compiler across 26 modular `.k` files (`compiler/sources.txt`) strictly following NASA's Power of 10 rules (≤60 lines/fn, zero recursion, nesting depth ≤3, bounded fuel loops, single upfront bump arena, checked returns).
- **Direct native ELF64 & PE32+ executable emission (`k build`):** Added an in-compiler x86-64 machine-code encoder (`x64_buf.k`, `x64_enc.k`, `x64_emit_*.k`), embedded Linux raw-syscall runtime + static ELF64 writer (`x64_rt_linux.k`, `fmt_elf.k`), and embedded Windows `kernel32.dll` IAT runtime + PE32+ `.exe` writer (`x64_rt_win.k`, `fmt_pe.k`) — dropping `as`, `ld`, `gcc`, and `mingw` completely for native builds.
- **Byte-for-byte Stage 2 == Stage 3 fixpoint:** Verified identical self-hosted binaries on both Linux ELF64 and Windows PE32+.
- **x86-64 peephole & compact encoding optimizations:** Added `push rax; pop reg` elimination, `xor eax, eax` / `mov eax, imm32` constants, and 8-bit `disp8`/`imm8` encodings (~30% binary size reduction).
- **Installers & release pipeline:** Added reproducible Linux tarball (`packaging/install.sh`, `packaging/uninstall.sh`) and per-user Windows MSI installer (`packaging/k.wxs`, adds `k` to User `PATH`), plus `scripts/build-release.sh` and `scripts/build-selfhost.ps1`.
- **Extracted Rust bootstrap:** Split the temporary Rust bootstrap compiler and `k lint` into the standalone `k-bootstrap` repository; `k` is now a pure self-hosted K repository.
- **Editor & GitHub syntax:** Updated the VS Code TextMate grammar (`0.2.0`) and configured `.gitattributes` so GitHub highlights and detects `.k` files cleanly.

## 0.1.0-alpha - 2026-09-17

- Added the Rust compiler workspace.
- Added a source-spanned lexer and token dump command.
- Added parsing, semantic checking, and an initial freestanding-friendly
  x86-64 assembly emitter.
- Added pointer types, address/dereference operations, indexing, memory
  assignment, and the first typed IR boundary before code generation.
- Added a stack-based typed IR with explicit constants, loads/stores,
  arithmetic, calls, branches, jumps, and returns; native emission now
  consumes IR instead of walking the parser AST.
- Added target-independent IR optimization for constant instruction folding
  and unreachable basic-block pruning.
- Added `void` returns, zero-terminated string literals, static string data,
  and pointee-size-aware pointer indexing.
- Added named structs, deterministic field layouts, and field load/store
  lowering.
- Added the first K-written lexer component with caller-owned `Token` records.
- Added a Rust pipeline test that compiles `compiler/lexer.k`.
- Added the freestanding Linux `print(char*)` intrinsic and
  `compiler/hello.k` smoke test.
- Added a Linux `_start` wrapper so generated `main` programs exit cleanly.
- Added GitHub Linguist metadata and a VS Code/TextMate syntax grammar for
  `.k` files.
- Added language, architecture, contribution, and self-hosting documentation.

## Unreleased

- Added explicit IR returns for reachable function-end blocks so nested
  control-flow blocks cannot be entered accidentally through assembly
  fallthrough.
- Aligned the compiler roadmap with the KrumpyOS product path: a distinct
  kernel and user-space target, a K compiler running as an ordinary KrumpyOS
  process, reproducible native builds, and `kpkg`-managed toolchain
  distribution.

- Added prototype fixed-width primitive type names: `u8`, `u16`, `u32`, `u64`,
  `i32`, `i64`, and `bool`.
- Carried fixed-width types through parsing, semantic analysis, and IR layout
  sizing, with tests for primitive struct field sizes.
- Added the first kernel-facing intrinsics, `outb(u16, u8) -> void` and
  `inb(u16) -> u8`, lowering to the x86-64 `out`/`in` port instructions.
  They are only accepted on the freestanding `x86_64-krumpyos` target and
  are rejected at code generation on hosted targets. Added
  `examples/serial_port.k` as a smoke test.
- Added `cli()`, `sti()`, `hlt()`, and `pause()` intrinsics for the
  `x86_64-krumpyos` target, lowering directly to the matching x86-64
  instructions and rejecting hosted targets at code generation.
- Added explicit `(type)expression` casts between pointers and integers of
  any width, restricted to K's scalar machine-model types (`bool`, `void`,
  and `struct` are rejected as cast sources or targets). Widening and
  pointer-reinterpretation casts are free; narrowing casts emit a single
  truncating instruction. This is the mechanism for naming fixed hardware
  addresses (MMIO, the VGA text buffer) as pointers, and
  `examples/serial_port.k` now demonstrates it.
- Added a `volatile` pointer qualifier (`volatile T*`). Loads and stores
  performed through a volatile pointer (`*ptr`, `*ptr = value`, `ptr[i]`,
  `ptr[i] = value`) are lowered to IR instructions explicitly tagged
  `volatile`, which the backend never merges, reorders, or elides, and
  which any future optimization pass is required to honor the same way.
  `volatile` and non-`volatile` pointers to the same pointee are distinct
  types; converting between them requires an explicit cast, matching K's
  exact-type-match rules. `examples/serial_port.k`'s VGA buffer now uses
  `volatile u16*`.
- The next language milestone is exact-width arithmetic, conversions,
  overflow rules, and backend load/store lowering.
