# K Self-Hosting Roadmap

Self-hosting has been achieved through **Stage 5** (byte-for-byte reproducible Stage 2 == Stage 3 fixpoint on both Linux ELF64 and Windows PE32+, with the Rust bootstrap compiler moved out to the sibling `k-bootstrap` recovery repository).

## Completed stages (1–5)

- **Stage 1 (Reference frontend):** Complete in `k-bootstrap` (Rust lexer, parser, sema, typed IR, x86-64 codegen, and Power-of-10 `k lint`).
- **Stage 2 (K frontend):** Complete across modular Power-of-10 `.k` files (`limits.k`, `arena.k`, `io.k`, `lexer.k`, `types.k`, `ast.k`, `parser_*.k`, `sema_*.k`).
- **Stage 3 (K backend):** Complete for both `.s` assembly (`codegen_*.k`) and direct x86-64 machine code (`x64_*.k`, `fmt_elf.k`, `fmt_pe.k`) targeting Linux SysV, Windows x64, and `x86_64-krumpyos`.
- **Stage 4 (First self-hosted compiler):** Complete — `k` compiles all 26 modules of itself from disk via `k build` and `k compile`.
- **Stage 5 (Reproducible bootstrap & Rust split):** Complete — verified byte-for-byte identical Stage 2 == Stage 3 binaries on both Linux ELF64 and Windows PE32+ (`scripts/build-release.sh` and `scripts/build-selfhost.ps1`), and moved the Rust bootstrap compiler to `k-bootstrap`.

## Stage 6: KrumpyOS-native compiler

The first K compiler running inside KrumpyOS is a normal user-space program,
not kernel code and not part of PID 1. It is cross-compiled initially, bundled
in developer/full images, and launched by the shell or `kpkg` build worker.

The native gate requires:

1. compile and run a single-file K program inside KrumpyOS
2. compile a multi-file program using the native filesystem
3. reproduce hosted diagnostics for shared invalid fixtures
4. build a locked source package without network access during compilation
5. rebuild the K compiler and compare its normalized output with the hosted
   build

The Rust reference remains available as an external recovery path through this
transition, even after it is no longer the normal compiler.

## Stage 7: Toolchain distribution

The compiler, runtime, standard library, headers/interfaces, documentation, and
build tools are versioned packages. `kpkg` installs matching versions and
checks target and ABI compatibility. Official binary artifacts are signed and
checksummed; users may explicitly request source builds from exact Git commits.
Fetching and trust policy belong to `kpkg`, not to compiler source code.

## Working commands

From the repository root:

```powershell
# Windows: native Stage 2 == Stage 3 PE32+ fixpoint (verified on Windows)
.\scripts\build-selfhost.ps1
```

```sh
# Linux: native Stage 2 == Stage 3 ELF64 fixpoint + Windows PE32+ + installers
./scripts/build-release.sh 0.1.0
```
