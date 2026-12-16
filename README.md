# K

K is a small, standalone, self-hosted systems programming language designed alongside [KrumpyOS](https://github.com/CommanderCortex/KrumpyOS).

The K compiler is written in **26 modular K source files** following NASA's [Power of 10 Rules for Developing Safety-Critical Code](https://en.wikipedia.org/wiki/The_Power_of_10:_Rules_for_Developing_Safety-Critical_Code), achieves a **byte-for-byte reproducible Stage 2 == Stage 3 self-hosting fixpoint**, and emits **native Linux x86-64 ELF64 and Windows x86-64 PE32+ (`.exe`) executables directly** — with **zero external assembler, linker, libc, or Rust dependencies**.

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
k build <sources...> -o <output-exe> [target]
k compile <sources...> -o <output.s> [target]
```

Supported targets:

- `x86_64-unknown-linux-gnu` (`linux-x86_64`, default) — System V AMD64 ABI, direct static ELF64 or `.s` assembly
- `x86_64-windows` (`windows-x86_64`) — Microsoft x64 ABI, direct standalone PE32+ `.exe` (`kernel32.dll`-only) or `.s` assembly
- `x86_64-krumpyos` (`krumpyos-x86_64`) — freestanding kernel target with hardware intrinsics (`inb`/`outb`, `cli`/`sti`/`hlt`/`pause`, CR0–CR4, `lidt`/`sidt`/`invlpg`, `rdmsr`/`wrmsr`)
- `aarch64-krumpyos` — reserved (fails explicitly until ARM64 backend is implemented)

## Self-hosting & rebuilding K

With `k` installed (or using `dist/k` / `dist/k.exe`), K rebuilds itself from scratch and verifies the byte-for-byte Stage 2 == Stage 3 fixpoint with zero external tools:

```powershell
# Windows (PowerShell)
.\scripts\build-selfhost.ps1
```

```sh
# Linux (builds Stage 2 == Stage 3 ELF64, Windows PE32+ k.exe, tarball & MSI)
./scripts/build-release.sh 0.1.0
```

The original Rust bootstrap compiler and `k lint` static analyzer have been split out into a separate sibling repository (`k-bootstrap`) for cold-start recovery and linting until `k lint` is ported into K itself.

## Benchmarks (K v0.1.0 vs C)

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

*(K's single-pass stack-based backend prioritizes compile speed, simplicity, and tiny standalone binaries; register allocation for hot locals is planned next.)*

## Design & Power of 10 rules

The self-hosted compiler in `compiler/` is engineered under NASA's Power of 10 rules:

- **Flat, acyclic control flow:** zero recursion (iterative Pratt parser, iterative worklist sema & codegen), block nesting depth ≤ 3.
- **Bounded loops:** every `while` is a fuel loop with an explicit upper bound and exhaustion handler.
- **No post-init heap allocation:** one upfront `k_rt_reserve` arena in `main`; all tables and stacks are caller-owned fixed slices.
- **Small single-responsibility functions:** every function body is ≤ 60 lines across 26 focused modules.
- **Explicit types & checked returns:** fixed-width integers (`u8`–`u64`, `i32`, `i64`), `bool`, `char`, `void`, structs, pointers, `volatile`, and explicit casts.

See [docs/lint.md](docs/lint.md) for the exact rules enforced on `compiler/`.

## Repository map

- `compiler/` — 26-module self-hosted K compiler (lexer, iterative parser, semantic analyzer, `.s` assembly backend, direct x86-64 machine-code encoder, embedded Linux & Windows runtimes, ELF64 & PE32+ writers, driver, and CLI).
- `runtime/` — standalone Linux (`k_rt.S`) and Windows (`k_rt.c`) runtimes for `.s` assembly builds via `k-build`.
- `packaging/` — Linux `install.sh` / `uninstall.sh`, `k-build` wrappers, and Windows WiX MSI definition (`k.wxs`).
- `scripts/` — self-hosting (`build-selfhost.ps1`, `build-release.sh`), packaging (`package.sh`), conformance, and differential test scripts.
- `tests/` — K conformance fixtures (`tests/k/`) and packaging tests (`tests/packaging/`).
- `editors/vscode/` — VS Code TextMate syntax grammar and language metadata for `.k` and K assembly.
- `linker/x86_64-krumpyos.ld` — KrumpyOS kernel ELF layout contract.
- `docs/` — [language](docs/language.md), [architecture](docs/architecture.md), [install](docs/install.md), [lint](docs/lint.md), [bootstrap](docs/bootstrap.md), and [self-hosting](docs/self-hosting.md).
- `examples/` — `hello.k` and freestanding `serial_port.k` (`x86_64-krumpyos`).
