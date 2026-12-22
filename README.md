# K

K is a standalone, self-hosted systems programming language built alongside [KrumpyOS](https://github.com/Krumpy1337/KrumpyOS).

The K compiler is written in **42 modular K source files** following NASA's [Power of 10 Rules for Developing Safety-Critical Code](https://en.wikipedia.org/wiki/The_Power_of_10:_Rules_for_Developing_Safety-Critical_Code), achieves a **byte-for-byte reproducible Stage 2 == Stage 3 self-hosting fixpoint**, routes every target through a **single fixed-arena functional SSA IR middle-end (`%mem` + `%io` tokens + block arguments)**, and emits **native x86-64 (Linux ELF64, Windows PE32+, UEFI `BOOTX64.EFI`, freestanding & Ring-3 KrumpyOS ELF64) and AArch64 (self-signed Apple Silicon Mach-O64, Linux ARM64 ELF64, UEFI `BOOTAA64.EFI`, freestanding & EL0 KrumpyOS ELF64) binaries directly** with **zero external assembler, linker, or libc dependencies**.

## Quick start

Download the latest release from [GitHub Releases](https://github.com/Krumpy1337/k/releases/latest):

- **Windows:** run `k-0.1.0-x64.msi` (installs to `%LOCALAPPDATA%\Programs\K\bin` and adds `k` to `PATH`).
- **Linux:** extract `k-0.1.0-x86_64-linux.tar.gz` and run `./install.sh` (installs to `~/.local/bin` and updates `PATH`).

Build and run a K program directly (no `gcc`, `as`, `ld`, or `mingw` needed):

```sh
# Linux (static ELF64)
k build examples/hello.k -o hello x86_64-unknown-linux-gnu
./hello
```

```powershell
# Windows (standalone PE32+ .exe)
k build examples\hello.k -o hello.exe x86_64-windows
.\hello.exe
```

See [docs/install.md](docs/install.md) for install, uninstall, and cross-compilation details.

## CLI commands

```text
k lex <file.k>
k check <sources...>
k lint <sources...>
k run <sources...>
k build <sources...> -o <output-exe> [target]
k compile <sources...> -o <output.s> [target]
k debug [tokens|ast|ir|asm|trace] <sources...> [-o <out>] [target]
```

- **`k lint`**: built-in NASA Power of 10 static analyzer (enforces <=60-line functions, zero recursion, nesting depth <=3, bounded fuel loops, checked return values, single upfront arena allocation, and Rule 5 guard density).
- **`k debug`**: built-in multi-level debugger (default `trace`):
  - `k debug tokens <srcs...>`: token stream with `<file>:<line> <start>..<end>`
  - `k debug ast <srcs...>`: struct layouts (`size`, `align`, field offsets) and function stack frames
  - `k debug ir <srcs...>`: optimized functional SSA IR dump (after constant folding, store-to-load forwarding, CSE, and DCE)
  - `k debug asm <srcs...> [target]`: `.text`/`.rodata` sizes, fixups, function map, and x86-64 assembly
  - `k debug <srcs...> -o <exe> [target]`: instrumented native executable with live call tracing and `<file>:<line>` `assert()` panics

## Supported targets

- `x86_64-unknown-linux-gnu` (`linux-x86_64`, default): System V AMD64 ABI, direct static ELF64 or `.s`
- `x86_64-windows` (`windows-x86_64`): Microsoft x64 ABI, direct standalone PE32+ `.exe` (`kernel32.dll`-only) or `.s`
- `x86_64-unknown-uefi`: UEFI PE32+ `BOOTX64.EFI` application target
- `x86_64-krumpyos` (`krumpyos-x86_64`): freestanding kernel ELF64 target with hardware intrinsics (`inb`/`outb`/`inw`/`outw`/`inl`/`outl`, `cli`/`sti`/`hlt`/`pause`, CR0-CR4, `lgdt`/`lidt`/`sidt`/`ltr`/`invlpg`, `rdmsr`/`wrmsr`, `cpuid_eax`, `rdtsc`, `xchg64`/`cmpxchg64`), `interrupt` handlers (`iretq`), `packed` and `align(N)` structs, and COM1 (`0x3F8`) serial `print()`/`assert()`
- `x86_64-kos` (`kos-x86_64`, `x86_64-krumpyos-user`): compact Ring-3 user-space ELF64 target (`0x40000000`) for KrumpyOS with `k_rt_syscall` and `lib/sys/krumpyos.k`
- `aarch64-apple-darwin` (`arm64-macos`): Apple Silicon self-signed Mach-O64 executable lowered through `compiler/ir/` SSA IR (`dist/k-macos-arm64`)
- `aarch64-unknown-linux-gnu` (`aarch64-linux`): ARM64 Linux static ELF64 executable lowered through `compiler/ir/` SSA IR (`dist/k-linux-arm64`)
- `aarch64-uefi` (`arm64-uefi`): UEFI PE32+ `BOOTAA64.EFI` (`0xAA64`) application target
- `aarch64-krumpyos` (`krumpyos-arm64`): freestanding AArch64 kernel ELF64 target with `mmio_read8..64`, `mmio_write8..64`, `wfi`, `ic_iallu`, `read_cntfrq`, `psci_call`, and PL011 UART (`0x09000000`) serial `print()`/`assert()`
- `aarch64-kos` (`kos-arm64`, `aarch64-krumpyos-user`): compact EL0 user-space ELF64 target (`0x40000000`) for KrumpyOS with `svc #0` syscall stubs and `lib/sys/krumpyos.k`

## Language & optimizer features

- **Types & declarations:** `u8`, `u16`, `u32`, `u64`, `i32`, `i64`, `int`, `char`, `bool`, `void`, `f64`, pointers, `const T*` (enforced read-only pointers), `volatile T*` (automatically lowered to `%io`-pinned volatile IR loads/stores), `struct` (`packed`, `align(N)`), `const`, `enum`, `static` globals/arrays, `extern`, `interrupt`, and opt-in `pure` functions (compile-time checked for zero global/pointer mutation and pure callees).
- **Control flow & operators:** `if`/`else`, `while`, `for`, bounded range loops `for (i in start..bound) { ... } [else { ... }]` (immutable `const int` loop index satisfying NASA Rule 2 by construction), `switch`/`case`, `match`, `break`, `continue`, full compound assignments (`+=`, `-=`, `*=`, `/=`, `%=`, `|=`, `&=`, `^=`, `<<=`, `>>=`), and compile-time constant folding.
- **SSA IR & optimizer:** unified single-waist functional SSA IR (`compiler/ir/`) with `%mem` memory-generation tokens, `%io` linear hardware-effect tokens, `IR_BLK_ARG`/`IR_BLK_PARAM` block parameters for short-circuit control flow, provenance alias analysis, store-to-load forwarding, algebraic simplification, CSE, and dead-code/unused-function elimination across both `x86_64` (`x64_ir_regalloc.k`, `x64_ir_emit.k`) and `aarch64` (`arm64_regalloc.k`, `arm64_emit.k`).
- **`kc` C-to-K transpiler (`tools/kc.k`):** standalone pure-K C transpiler targeting K and Ring-3 ELF64 binaries (`scripts/kc.ps1`).

## Self-hosting & rebuilding K

With `k` installed (or using `dist/k` / `dist/k.exe`), K rebuilds itself from scratch, verifies the byte-for-byte Stage 2 == Stage 3 fixpoint, and lints all 42 compiler modules with zero external tools:

```powershell
# Windows (PowerShell)
.\scripts\build-selfhost.ps1
.\scripts\test-kernel.ps1
.\scripts\test-debug.ps1
```

```sh
# Linux
K_HOST=./dist/k ./scripts/build-release.sh
bash scripts/test-k.sh dist/k
```

## Benchmarks (K vs C on Linux x86-64)

See [docs/benchmarks.md](docs/benchmarks.md) for full methodology and hardware notes:

| Program | K (`k build`) | `zig cc` (`clang -O2`) | `gcc -O2` |
| :--- | :---: | :---: | :---: |
| **`loop_buf`** (16 KB fill + byte sum) | **75.7 ms** | 249.8 ms (**3.3x slower**) | 426.8 ms |
| **`fib38`** (recursive) | 473.8 ms | 338.6 ms | 215.4 ms |
| **`loop`** (counted sum) | **71.9 ms** | 78.8 ms | 81.6 ms |

Self-hosting compiler build time dropped from **556.4 ms** (487,821 B) to **430.3 ms** (398,027 B before the new ARM64 modules; 414,465 B with them).

Standalone Hello World `.exe`: **3,072 B** (K) vs 9,728 B (`MSVC /MD`) / 111,104 B (`MSVC /MT`).

## Repository map

- `src/compiler/`: 39-module self-hosted K compiler (`core/`, `frontend/`, `lint/`, `ir/`, `backend/`, `format/`, `debug/`, `cli/`)
- `src/lib/`: standard library layers (`core/`: `slice.k`, `arena_pool.k`, `fmt.k`; `sys/`: `win32.k`, `linux.k`, `krumpyos.k`; `desktop/`: `window.k`, `gfx2d.k`, `net.k`)
- `src/std/`: core standard helpers (`io.k`, `limits.k`, `math.k`, `mem.k`, `str.k`)
- `src/tools/`: `kc.k` pure-K C-to-K transpiler
- `bench/`: `loop.k` throughput benchmark (`scripts/bench-k.sh`)
- `packaging/`: Linux `install.sh` / `uninstall.sh` and Windows WiX MSI (`k.wxs`)
- `scripts/`: self-hosting (`build-selfhost.ps1`, `build-release.sh`), test runners (`test-k.sh`, `test-debug.ps1`, `test-kernel.ps1`), and `kc.ps1`
- `tests/`: conformance fixtures (`tests/k/`), lint fixtures (`tests/lint/`), debug tests (`tests/debug/`), and kernel tests (`tests/kernel/`)
- `docs/`: [language](docs/language.md), [architecture](docs/architecture.md), [install](docs/install.md), [lint](docs/lint.md), [bootstrap](docs/bootstrap.md), and [self-hosting](docs/self-hosting.md)
- `examples/`: `hello.k`, `hello.c`, `serial_port.k`, `core_demo.k`, and `desktop_demo.k`
