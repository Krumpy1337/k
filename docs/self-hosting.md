# K self-hosting roadmap

Stages 1 to 5 are complete. The compiler rebuilds itself on Linux and Windows with no external tools, and Stage 2 and Stage 3 are byte-for-byte identical. [How K is bootstrapped](bootstrap.md) describes the build chain.

- **Stage 1, reference frontend.** The Rust compiler, now in the `k-bootstrap` repository.
- **Stage 2, K frontend.** Lexer, parser, and semantic checker in K.
- **Stage 3, K backend.** Assembly output and direct machine code.
- **Stage 4, first self-hosted compiler.** `k` compiles every module of itself.
- **Stage 5, reproducible bootstrap.** `scripts/build-release.sh` and `scripts/build-selfhost.ps1` check the fixpoint.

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

The Rust reference stays available as a recovery path through this transition.

### Build the compiler for kOS

```sh
k build src/compiler/main.k -o k-kos x86_64-kos
k build src/compiler/main.k -o k-kos-arm64 aarch64-kos
```

`scripts/test-kos.sh self-build` proves that these compilers work. It builds each one with the host compiler, runs it in the emulator runner, lets it rebuild itself, and compares the two files:

```sh
scripts/test-kos.sh self-build dist/k
scripts/test-kos.sh self-build dist/k aarch64-kos
```

Gate 5 in the list above still needs a run inside KrumpyOS.

## Stage 7: Toolchain distribution

The compiler, runtime, standard library, headers/interfaces, documentation, and
build tools are versioned packages. `kpkg` installs matching versions and
checks target and ABI compatibility. Official binary artifacts are signed and
checksummed; users may explicitly request source builds from exact Git commits.
Fetching and trust policy belong to `kpkg`, not to compiler source code.

## Run kOS and arm64 binaries on Linux

The emulator runner executes kOS and Linux arm64 binaries on an x86-64 Linux machine. It emulates the CPU with Unicorn and answers the system calls itself. It uses Capstone to list instructions.

Install both Python packages with `pip install unicorn capstone`. If you keep them in a separate directory, add that directory to `PYTHONPATH`. The runner also searches `$TMPDIR/pydeps`.

```sh
scripts/test-kos.sh check
scripts/test-kos.sh run hello-kos
scripts/test-kos.sh run --mode linux hello-arm64
scripts/test-kos.sh run --dir work --log calls.txt k-kos check main.k
scripts/test-kos.sh insns hello-kos
```

- `check` loads the packages and runs one FP or SIMD instruction on each CPU.
- `run` executes a binary and exits with the status of that binary.
- `insns` lists the instruction mnemonics in an ELF, PE, or Mach-O file.

`run` accepts these options:

| Option | Meaning | Default |
| :--- | :--- | :--- |
| `--mode kos` or `--mode linux` | The system-call table to use | `kos` |
| `--dir DIR` | The only host directory that the program can read and write. Paths in the program start here. | No file access |
| `--log FILE` | Write each system call with its six arguments, then the result of the run | No log |
| `--timeout S` | Stop the run after this many seconds | 60 |
| `--fb N` | The result of call 200, framebuffer size | 0 |
| `--win N` | The result of call 210, window create | -1 |
| `--poll A,B` | The results of calls 203 and 212 in turn. The last value repeats. | 0 |
| `--ticks N` | The first tick count | 0 |
| `--tick-step N` | The ticks that each YIELD adds. 0 stops the clock. | 1 |

The runner exits with status 125 and prints a reason when it stops a program. The reasons include an unknown system call, which it reports by number, a CPU fault, overlapping ELF segments, and a timeout. It exits with status 3 when a Python package is missing.

### System calls

| Mode | Accepted numbers |
| :--- | :--- |
| kOS, both CPUs | 0 READ, 1 WRITE, 2 OPEN, 3 CLOSE, 8 LSEEK, 9 MMAP, 12 BRK, 24 YIELD, 39 GETPID, 60 EXIT, 100 TICKS, 200 FB_SIZE, 201 FB_RECT, 202 FB_TEXT, 203 POLL_EVENT, 210 to 213 window create, present, poll, and close |
| kOS on arm64 only | 93 and 94, both exit |
| Linux x86-64 | 0, 1, 3, 9, 35, 228, 231, 257 |
| Linux arm64 | 56, 57, 63, 64, 93, 222 |

### Limits of the runner

The runner is not KrumpyOS. A program that passes here can still fail on a real machine for these reasons:

- The CPU does not trap a misaligned `movaps`, a misaligned arm64 stack access, or a privileged instruction. The runner checks arm64 stack alignment only at each system call.
- FP and SIMD are always on. A real kernel must enable them for user programs and save the FP registers when it switches tasks.
- The stack is 8 MiB, and the drawing calls draw nothing.

## Fixture headers

Each fixture in `tests/k/` starts with `// key: value` lines. `scripts/test-k.sh <k>` runs all fixtures, and `tests/k/check-headers.sh` validates the headers.

| `targets` key | Target | What `test-k` does |
| :--- | :--- | :--- |
| `linux` | `x86_64-unknown-linux-gnu` | Runs natively, and also through `k compile`, `as`, and `ld` |
| `windows` | `x86_64-windows` | Builds only |
| `krumpyos` | `x86_64-krumpyos` | Builds only |
| `linux-arm64` | `aarch64-unknown-linux-gnu` | Runs in the emulator runner |
| `macos` | `aarch64-apple-darwin` | Builds only |
| `kos` | `x86_64-kos` | Runs in the emulator runner |
| `kos-arm64` | `aarch64-kos` | Runs in the emulator runner |

A fixture whose `targets` line omits `linux` skips the `k compile` backend. These headers control the emulator runner:

| Header | Meaning |
| :--- | :--- |
| `expect-insn: <target key> <mnemonic>` | The built code contains this Capstone mnemonic |
| `kos-fb`, `kos-win`, `kos-poll`, `kos-ticks`, `kos-tick-step` | The value for the `run` option of the same name |
| `expect-syscall: <number> [args...]` | The program made this call. `*` matches any argument, and you can omit trailing arguments. |
| `expect-no-syscall: <number>` | The program never made this call |
| `expect-fail: <text>` | The fixture must fail, and each failure must contain this text |

With the `linux` key, `test-k` also runs the binary in the runner if the fixture has a system-call header.

If a Python package is missing, `test-k` prints `SKIPPED` with the number of checks and fixtures it left out.

## Working commands

```powershell
# Windows
.\scripts\build-selfhost.ps1
```

```sh
# Linux
K_HOST=./dist/k ./scripts/build-release.sh
bash scripts/test-k.sh dist/k
```
