# Installing K

`k build` compiles K source into an executable with no assembler, linker, or C library. `k` is one self-contained file. K ships as two packages:

- **Linux:** `k-<version>-linux-x86_64.tar.gz`, with `bin/k`, `install.sh`, and `uninstall.sh`
- **Windows:** `k-<version>-x64.msi`, a per-user installer for `k.exe`

## Install on Linux

```sh
tar -xzf k-<version>-linux-x86_64.tar.gz
cd k-<version>-linux-x86_64
./install.sh
```

The script copies `bin/k` to `${PREFIX:-$HOME/.local}/bin/k`. If that directory is not in your `PATH`, the script prints the `export` line to add. It does not edit your shell profile.

To install somewhere else, set `PREFIX`, for example `PREFIX=/opt/k ./install.sh`. To uninstall, run `./uninstall.sh` with the same `PREFIX`.

## Install on Windows

Double-click `k-<version>-x64.msi`, or run `msiexec /i k-<version>-x64.msi`. You do not need administrator rights. The installer puts `k.exe` in `%LOCALAPPDATA%\Programs\K\bin` and appends that directory to your user `PATH`. Open a new terminal afterwards.

To uninstall, use **Settings > Apps**, or run `msiexec /x k-<version>-x64.msi`.

The Windows runtime reads paths with `GetCommandLineA` and `CreateFileA`, so non-ASCII paths are not supported.

## Build a program

```sh
# Linux
k build hello.k -o hello x86_64-unknown-linux-gnu
./hello
```

```powershell
# Windows
k build hello.k -o hello.exe x86_64-windows
.\hello.exe
```

Any host can build for any target. Put the target after the output file:

| Target | Output |
| :--- | :--- |
| `x86_64-unknown-linux-gnu` | Linux ELF64. The default. |
| `aarch64-unknown-linux-gnu` | Linux arm64 ELF64 |
| `x86_64-windows` | Windows PE32+ |
| `aarch64-apple-darwin` | Self-signed macOS Mach-O64 |
| `x86_64-kos` | KrumpyOS user program, base address `0x40000000` |
| `aarch64-kos` | KrumpyOS arm64 user program, base address `0x40000000` |
| `x86_64-krumpyos`, `aarch64-krumpyos` | KrumpyOS kernel image |
| `x86_64-uefi`, `aarch64-uefi` | UEFI application |

On a Linux x86-64 machine you can run kOS and Linux arm64 programs in [the emulator runner](self-hosting.md#run-kos-and-arm64-binaries-on-linux).

To get x86-64 assembly text instead of an executable, run `k compile`:

```sh
k compile hello.k -o hello.s
k compile hello.k -o hello.s x86_64-windows
```

## Build the compiler

`src/compiler/main.k` imports every compiler module, so one file builds the compiler for any target:

```sh
k build src/compiler/main.k -o k-new x86_64-unknown-linux-gnu
k build src/compiler/main.k -o k-kos x86_64-kos
```

To make release binaries, use the script for your host. Set `K_HOST` if `k` is not in your `PATH`:

```sh
# Linux
K_HOST=./dist/k ./scripts/build-release.sh
```

```powershell
# Windows
.\scripts\build-selfhost.ps1
```

Both scripts build Stage 1 with the host compiler, check that Stage 2 and Stage 3 are identical, and run `k lint` on the compiler. `build-release.sh` writes the Linux compiler to `dist/k` and `dist/k-linux-x86_64`, and the Windows compiler to `dist/k.exe`.

## Build the release packages

```sh
scripts/package.sh <version> [linux-k] [windows-k.exe]
```

The script reads `dist/k-linux-x86_64` and `dist/k.exe` by default, and writes the packages to `dist/`. The MSI needs `wixl` from msitools. The script skips the MSI if `wixl` is missing.

## What is not tested

- Windows output is built on Linux but not run there. The `.ps1` scripts need a Windows machine.
- macOS output is built but not run.
- kOS programs run in the emulator runner. They have not run under the KrumpyOS loader or in a real kwm window.
