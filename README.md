# K

K is a small, standalone, self-hosted systems programming language designed alongside [KrumpyOS](https://github.com/CommanderCortex/KrumpyOS).

The K compiler is written in **30 modular K source files** following NASA's [Power of 10 Rules for Developing Safety-Critical Code](https://en.wikipedia.org/wiki/The_Power_of_10:_Rules_for_Developing_Safety-Critical_Code), achieves a **byte-for-byte reproducible Stage 2 == Stage 3 self-hosting fixpoint**, and emits **native Linux x86-64 ELF64, Windows x86-64 PE32+ (`.exe`), and freestanding KrumpyOS kernel ELF64 binaries directly** — with **zero external assembler, linker, or libc dependencies**.

## Quick start

Download the latest release from [GitHub Releases](https://github.com/Krumpy1337/k/releases/latest):

- **Windows:** run `k-0.1.0-x64.msi` (per-user install to `%LOCALAPPDATA%\Programs\K\bin`, automatically adds `k` to your user `PATH`).
- **Linux:** extract `k-0.1.0-x86_64-linux.tar.gz` and run `./install.sh` (installs to `~/.local/bin` and updates `PATH`).

Build and run a K program directly (no `gcc`, `as`, `ld`, or `mingw` needed):

```sh
# Linux (emits static ELF64 directly)
k build examples/hello.k -o hello x86_64-unknown-linux-gnu
./hello
```

```powershell
# Windows (emits standalone PE32+ .exe directly)
k build examples\hello.k -o hello.exe x86_64-windows
.\hello.exe
```

See [docs/install.md](docs/install.md) for full install, uninstall, and cross-compilation details.

## CLI commands

```text
k lex <file.k>
k check <sources...>
k lint <sources...>
k build <sources...> -o <output-exe> [target]
k compile <sources...> -o <output.s> [target]
k debug [tokens|ast|asm|trace] <sources...> [-o <out>] [target]
```

- **`k lint`** — built-in NASA Power of 10 static analyzer (enforces ≤60-line functions, zero recursion, nesting depth ≤3, bounded fuel loops, checked return values, single upfront allocation, and Rule 5 assertion/guard density).
- **`k debug`** — built-in multi-level debugger (**default: highest level `trace`**):
  - `k debug tokens <srcs...>` — token stream with `<file>:<line> <start>..<end>`
  - `k debug ast <srcs...>` — struct layouts (`size`, `align`, field offsets) and function stack frames (`[rbp-off]`)
  - `k debug asm <srcs...> [target]` — `.text`/`.rodata` sizes, fixups, function offset map, and x86-64 assembly
  - `k debug <srcs...> -o <exe> [target]` (default `trace`) — builds an instrumented native executable with live `-> fn` / `<- fn` call tracing and `<file>:<line>` `assert()` panics

Supported targets:

- `x86_64-unknown-linux-gnu` (`linux-x86_64`, default) — System V AMD64 ABI, direct static ELF64 or `.s` assembly
- `x86_64-windows` (`windows-x86_64`) — Microsoft x64 ABI, direct standalone PE32+ `.exe` (`kernel32.dll`-only) or `.s` assembly
- `x86_64-krumpyos` (`krumpyos-x86_64`) — freestanding kernel ELF64 target with hardware intrinsics (`inb`/`outb`/`inw`/`outw`/`inl`/`outl`, `cli`/`sti`/`hlt`/`pause`, CR0–CR4, `lgdt`/`lidt`/`sidt`/`ltr`/`invlpg`, `rdmsr`/`wrmsr`), `interrupt` handlers (`iretq`), `packed` & `align(N)` structs/static arrays, and COM1 (`0x3F8`) serial `print()`, `assert()`, and `k debug` tracing

## Self-hosting & rebuilding K

With `k` installed (or using `dist/k` / `dist/k.exe`), K rebuilds itself from scratch (~68 ms on Windows), verifies the byte-for-byte Stage 2 == Stage 3 fixpoint, and lints all 30 compiler modules with zero external tools:

```powershell
# Windows (PowerShell)
.\scripts\build-selfhost.ps1
.\scripts\test-kernel.ps1
.\scripts\test-debug.ps1
```

```sh
# Linux
./scripts/build-release.sh
```

## Benchmarks (K vs C)

Measured head-to-head against GCC on Linux (`x86_64`, 16-core Arch) and Visual Studio 2022 MSVC on Windows (`x86_64`):

### Compile speed scaling (~9,100 lines / 1,000 functions)
| Platform | K (`k build`) | C (`-O0` / `/Od`) | C (`-O2` / `/O2`) | K speedup |
| :--- | :---: | :---: | :---: | :--- |
| **Linux** | **67.45 ms** (~135k LOC/s) | 1,179.82 ms | 4,851.86 ms | **17.5× vs `-O0`, 71.9× vs `-O2`** |
| **Windows** | **31.27 ms** (~291k LOC/s) | 123.48 ms | 289.20 ms | **4.0× vs `/Od`, 9.2× vs `/O2`** |

### Standalone Hello World binary size & startup
| Platform | K (standalone) | C (min dynamic) | C (min static) | K run time |
| :--- | :---: | :---: | :---: | :---: |
| **Linux** | **8,207 B** | 14,472 B (`gcc -Os -s`) | 772,200 B (`-static`) | **0.337 ms** (2.5× faster than GCC) |
| **Windows** | **3,072 B** | 9,728 B (`MSVC /O1 /Os /MD`) | 111,104 B (`/MT`) | **5.48 ms** (~15% faster than MSVC) |

### Hot-loop throughput (4 MB buffer, 20M byte read/write ops)
| Platform | K (`k build`) | C (`-O0` / `/Od`) | C (`-O2` / `/O2`) |
| :--- | :---: | :---: | :---: |
| **Linux** | 301.68 ms | 132.41 ms | **13.21 ms** |
| **Windows** | 91.83 ms | 49.20 ms | **16.82 ms** |

## Design & Power of 10 rules

The self-hosted compiler in `compiler/` is engineered under NASA's Power of 10 rules and checked by `k lint`:

- **Flat, acyclic control flow:** zero recursion (iterative Pratt parser, iterative worklist sema & codegen), block nesting depth ≤ 3.
- **Bounded loops:** every `while` is a fuel loop with an explicit upper bound and exhaustion handler.
- **No post-init heap allocation:** one upfront `k_rt_reserve` arena in `main`; all tables and stacks are caller-owned fixed slices.
- **Small single-responsibility functions:** every function body is ≤ 60 lines across 30 focused modules.
- **Assertion density & checked returns:** built-in `assert(cond)` with `<file>:<line>` panics, enforced Rule 5 guard density, and explicit fixed-width types (`u8`–`u64`, `i32`, `i64`, `bool`, `char`, `void`, `packed`/`align(N)` structs, static arrays, pointers, `volatile`).

See [docs/lint.md](docs/lint.md) for the exact rules enforced on `compiler/`.

## Repository map

- `compiler/` — 30-module self-hosted K compiler organized into `core/`, `frontend/`, `lint/`, `backend/asm/`, `backend/x64/`, `format/`, `debug/`, and `cli/`.
- `packaging/` — Linux `install.sh` / `uninstall.sh` and Windows WiX MSI definition (`k.wxs`).
- `scripts/` — self-hosting (`build-selfhost.ps1`, `build-release.sh`), packaging (`package.sh`), and test suites (`test-debug.ps1`, `test-kernel.ps1`).
- `tests/` — language conformance fixtures (`tests/k/`), debugger & Rule 5 tests (`tests/debug/`), and kernel feature tests (`tests/kernel/`).
- `editors/vscode/` — VS Code TextMate syntax grammar and language metadata for `.k` and K assembly.
- `linker/x86_64-krumpyos.ld` — KrumpyOS kernel ELF layout contract.
- `docs/` — [language](docs/language.md), [architecture](docs/architecture.md), [install](docs/install.md), [lint](docs/lint.md), and [self-hosting](docs/self-hosting.md).
- `examples/` — `hello.k` and freestanding `serial_port.k` (`x86_64-krumpyos`).
