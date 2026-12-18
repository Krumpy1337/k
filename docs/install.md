# Installing K

K ships as two packages:

- **Linux:** `k-<version>-x86_64-linux.tar.gz`. It contains `bin/k`, `bin/k-build`, `lib/libk_rt.a`, `install.sh` and `uninstall.sh`.
- **Windows:** `k-<version>-x64.msi`. It is a per-user installer for `k.exe`, `k-build.cmd` and `lib\k_rt_win.o`.

`k build` compiles K source **directly into a runnable Linux ELF64 or Windows PE32+ executable** with zero external tools (no `as`, `ld`, `gcc`, or `mingw` required).

`k compile` emits GAS Intel assembly (`.s`) for inspection, KrumpyOS kernel builds, or linking with `k-build`.

## Requirements

- **Direct native builds (`k build`):** **None.** `k` / `k.exe` is completely self-contained.
- **Optional assembly/linker path (`k-build`):**
  - **Linux x86-64:** GNU `as` and `ld` from binutils (`apt install binutils` / `dnf install binutils`).
  - **Windows x64:** mingw-w64 `as` and `gcc` on `PATH` (only needed for `k-build.cmd`, not `k build`).

## Install on Linux

```sh
tar -xzf k-<version>-x86_64-linux.tar.gz
cd k-<version>-x86_64-linux
./install.sh
```

The script copies three files to `${PREFIX:-$HOME/.local}`:

- `bin/k`
- `bin/k-build`
- `lib/libk_rt.a`

It then adds this block to `~/.profile`, and also to `~/.bashrc` and `~/.zshrc` if those files already exist:

```sh
# >>> k >>>
export PATH="<bindir>:$PATH"
# <<< k <<<
```

`<bindir>` is `${PREFIX:-$HOME/.local}/bin`. Open a new shell after you install so the new `PATH` takes effect.

To install somewhere else, set `PREFIX`, for example `PREFIX=/opt/k ./install.sh`. You can run the script again safely. Each run replaces the same three files and keeps a single `PATH` block.

To skip all shell profile edits, pass `--no-modify-path`:

```sh
./install.sh --no-modify-path
```

To uninstall, run `./uninstall.sh` from the same folder, with the same `PREFIX`. It removes those three files and deletes the `# >>> k >>>` block from `~/.profile`, `~/.bashrc` and `~/.zshrc`. Every other line in those files stays unchanged. Files that are already gone are skipped.

You can also run `bin/k-build` directly from the extracted folder without installing it.

## Install on Windows

Double-click `k-<version>-x64.msi`, or run `msiexec /i k-<version>-x64.msi`. You do not need administrator rights. The installer:

- puts `k.exe` and `k-build.cmd` in `%LOCALAPPDATA%\Programs\K\bin`
- puts `k_rt_win.o` in `%LOCALAPPDATA%\Programs\K\lib`
- appends `%LOCALAPPDATA%\Programs\K\bin` to your user `PATH`

Open a new terminal after you install. Terminals that were already open keep the old `PATH`.

Non-ASCII install paths are out of scope on Windows. The Windows runtime reads paths with `GetCommandLineA` and `CreateFileA`.

To uninstall, use **Settings > Apps**, or run `msiexec /x k-<version>-x64.msi`. Uninstalling removes the files, the install folders and the `PATH` entry.

## Build a program

Direct native build (recommended — zero external dependencies):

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

Or via the external assembler/linker wrapper (`k-build`):

```sh
k-build hello.k -o hello
./hello
```

`k-build` runs `k compile`, then assembles and links in a temporary folder and deletes that folder when it finishes:

1. It writes the assembly to a temporary `.s` file.
2. Linux: it runs `as --64`, then `ld --build-id=none -o <exe> <obj> <prefix>/lib/libk_rt.a`.
3. Windows: it runs mingw `as --64`, then `gcc -nostdlib -Wl,--no-insert-timestamp -Wl,-e,k_rt_entry -o <exe> <obj> <prefix>\lib\k_rt_win.o -lkernel32`.

To use other tools, set `AS` and `LD` on Linux, or `KBUILD_AS` and `KBUILD_GCC` on Windows. On Windows, each value must be a command name that is on `PATH`.

If you want only the assembly, run `k compile <sources...> -o <out.s> [target]`:

```sh
k compile hello.k -o hello.s
k compile hello.k -o hello.s x86_64-windows
```

The default target is `x86_64-unknown-linux-gnu`.

## Build release binaries

Both self-hosting build scripts build Stage 1 with the host compiler, then verify the Stage 2 == Stage 3 fixpoint. The extra stage lets an older host, such as `dist/k-head`, bootstrap a compiler whose code generator has changed. Both scripts also run `k lint` on `compiler/sources.txt`, and write the Linux ELF64 binary to both `dist/k` and `dist/k-linux-x86_64`, alongside the Windows PE32+ binary at `dist/k.exe`:

```sh
# Linux (set K_HOST if k is not on PATH)
K_HOST=./dist/k ./scripts/build-release.sh
```

```powershell
# Windows
.\scripts\build-selfhost.ps1
```

`dist/k` and `dist/k-linux-x86_64` are identical copies of the Stage 3 Linux ELF64 compiler. `scripts/package.sh` reads `dist/k-linux-x86_64` and `dist/k.exe` by default.

## Build the release packages

```sh
scripts/package.sh <linux-k> <windows-k.exe> <version>
scripts/package.sh --check-repro <linux-k> <windows-k.exe> <version>
```

The first command builds `runtime/` from a clean copy with `make build/libk_rt.a build/k_rt_win.o`. It then writes the tarball, the MSI and `SHA256SUMS` to `dist/`. The MSI build needs `wixl` from msitools. `<version>` must have the form `MAJOR.MINOR.PATCH`.

`--check-repro` builds the tarball twice in separate temporary folders, fails if the two hashes differ, and writes nothing to `dist/`.

The tarball is reproducible. It is built with `tar --sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner` and `gzip -n`. The MSI is not reproducible, because wixl writes new GUIDs and timestamps on every build. `SHA256SUMS` says so in a comment line.

## What is verified

These checks ran on Linux. Unless a line says otherwise, they used stand-in inputs: a fake `k`, a stub `libk_rt.a`, and a dummy `k.exe`.

- `sh tests/packaging/test-install.sh` tests `install.sh` and `uninstall.sh` against a fake `HOME` with stub binaries. It verifies profile edits, idempotency on a second install, `--no-modify-path` and byte-for-byte restoration on uninstall.
- The MSI builds with `wixl -a x64`. `msiinfo export` shows `=-PATH` in `Environment` and lists `INSTALLDIR`, `BinDir` and `LibDir` in `RemoveFile`.
- `scripts/package.sh --check-repro` produced identical tarball hashes. Its inputs were a static ELF stub `k` and a mingw-built PE32+ `k.exe`. It rejects a `k` that is not a static ELF64 x86-64 executable and a `k.exe` that is not a PE32+ x86-64 console executable.
- `k-build tests/k/print_hello.k -o hello` with the Rust host `k` and the real `libk_rt.a` in a staged prefix. The program printed `Hello, world!` and exited with 0.

These parts are not verified:

- `k-build.cmd` has never been run. The build machine has no Windows and no wine.
- The MSI has never been installed or uninstalled on Windows.
- None of the steps has been run with the real self-hosted `k`.

## Current limits

- The self-hosted `k` does not exist yet. These packages wrap a compiler that later phases of the bootstrap plan will produce.
- The Rust host `k` still emits its own `_start` and prints with raw syscalls. Its output references no `k_rt_*` symbol, so `ld` never pulls the runtime out of `libk_rt.a`, and the program runs without it. Once `print` calls `k_rt_write`, codegen must also stop emitting `_start`, or the link fails with a duplicate `_start`.
- On Windows the runtime reads the command line with `GetCommandLineA` and opens files with `CreateFileA`. Non-ASCII install paths and arguments are out of scope, and paths are limited to 260 characters.
