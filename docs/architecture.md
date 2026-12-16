# Compiler Architecture

K is organized as a sequence of explicit transformations. Each stage owns one kind of knowledge and communicates through data structures that can be tested independently.

```text
source text
    -> lexer       (tokens with byte spans)
    -> parser      (syntax tree)
    -> resolver    (names and scopes)
    -> type checker (types and diagnostics)
    -> lowerer     (typed intermediate representation)
    -> backend     (target machine code)
```

## Host boundary

The command-line binary in `src/main.rs` handles files, arguments, and human-readable output. The compiler library in `src/lib.rs` owns language behavior. Keeping those responsibilities separate is important for self-hosting: the K implementation can replace the host shell while reusing the same pipeline concepts.

The long-term command-line host is KrumpyOS user space. The compiler must not
depend directly on kernel internals, privileged instructions, `kinit`, or
`kpkg`. Host services such as files, processes, diagnostics, and output must
enter through a small platform layer so the same compiler core can run on
KrumpyOS and supported bootstrap hosts.

## Target boundary

Target selection is explicit at the driver boundary. `x86_64-unknown-linux-gnu`
and `x86_64-krumpyos` currently use the implemented x86-64 backend. The
`aarch64-krumpyos` target is reserved but rejected before code generation until
its calling convention, object format, and backend are implemented.

`x86_64-krumpyos` is the kernel-facing target: it does not emit the Linux
`_start`/`exit` trampoline, and it is the only target that accepts the
`outb`/`inb` I/O-port intrinsics plus the `cli`/`sti`/`hlt`/`pause` CPU
control intrinsics. `x86_64-unknown-linux-gnu` remains a hosted target used
for the `print` intrinsic and for running compiled programs without a kernel
or emulator during development.

The current `x86_64-krumpyos` target is specifically a privileged,
kernel-facing target. A separate KrumpyOS user-space target will be introduced
once the executable format and system-call ABI are stable. User applications,
the self-hosted compiler, editor, shell, manual viewer, and `kpkg` must target
that user-space ABI and must not receive privileged hardware intrinsics.

Planned target separation:

- `x86_64-krumpyos-kernel`: privileged freestanding kernel code.
- `x86_64-krumpyos-user`: isolated user programs using the KrumpyOS ABI.
- `x86_64-unknown-linux-gnu`: hosted bootstrap and differential testing.

Renaming the existing `x86_64-krumpyos` target is a compatibility decision for
the first versioned target contract; until then it remains the kernel target.

The first kernel image layout is defined by
[`linker/x86_64-krumpyos.ld`](../linker/x86_64-krumpyos.ld). It produces an
`elf64-x86-64` image beginning at physical address `0x00010000` and requires a
boot stub to provide `_start`. The script places `.text`, `.rodata`, `.data`,
and `.bss` in that order and exports section boundary symbols
(`__text_start`/`__text_end`, `__rodata_start`/`__rodata_end`,
`__data_start`/`__data_end`, and `__bss_start`/`__bss_end`) plus
`__kernel_start`/`__kernel_end`. The linker script does not select a boot
protocol or initialize the CPU; those responsibilities remain with the
boot-stub milestone.

## Planned modules

- `lexer`: converts source bytes into tokens and reports spans.
- `parser`: validates grammar and creates the source-spanned untyped syntax tree in `src/parser.rs`.
- `sema`: resolves declarations, scopes, types, invalid operations, and enforces definite-return verification on non-void functions.
- `ir`: lowers checked programs into typed locals, basic blocks, explicit
  constants, loads/stores, arithmetic, calls, and control-flow instructions;
  it enforces strict IR control-flow validation (valid block indices `0..N`, entry block 0,
  every block terminated by `Return`, `Jump`, or `Branch`, no dead instructions after terminators,
  and in-range jump targets), performs constant folding with signedness awareness,
  unreachable-block pruning, and deterministic struct layouts with natural alignment and padding.
- `codegen`: emits deterministic x86-64 System V assembly for the first
  supported target with signed vs. unsigned instruction selection (`idiv`/`div`, `sar`/`shr`, `setl`/`setb`, etc.)
  and padded struct stack frames. It has no runtime or libc dependency, which is the first
  step toward a freestanding kernel toolchain.
- Fixed-width loads and stores use the IR type to select byte, word, dword,
  or qword operations; narrow values are extended into the virtual stack
  representation before arithmetic or calls.
- String literals are emitted into `.rodata`; indexed pointer arithmetic uses
  the pointee size recorded by the typed IR; struct field access lowers to
  address adjustment followed by the normal load/store instructions.
- Explicit `(type)expression` casts between pointers and integers lower to a
  single `Cast` IR instruction. Because every value already lives in a full
  64-bit stack slot with the correct sign/zero extension applied at load
  time, widening and pointer-to-pointer casts require no instructions;
  narrowing casts emit one register-width truncation (`movzx`/`mov`/`movsxd`)
  so the stored bit pattern matches the target type.
- Pointer types may carry a `volatile` qualifier, tracked as part of the
  pointer's type in the parser, sema, and IR layers (`Type::Pointer`,
  `ValueType::Pointer`, and `IrType::Pointer` each carry a `volatile: bool`).
  Loads and stores lowered through a volatile pointer are tagged
  `volatile` on the IR instruction itself (`Load`, `Store`, and the
  `Unary`/`Dereference` read), independent of any type inference elsewhere
  in the pipeline. **This is a hard contract for every future optimization
  pass**: constant folding, common subexpression elimination, dead-store
  elimination, and any instruction scheduling must treat `volatile`
  instructions as an ordering barrier and must never merge, reorder, hoist,
  sink, or eliminate them. The current backend performs none of those
  optimizations, so today the tag mainly documents an assembly comment
  (`; volatile load` / `; volatile store`); its purpose is to make later
  optimization work MMIO-safe by construction instead of by review.
- `driver`: coordinates stages and diagnostics without embedding policy in them.
- `driver::compile_source` & `driver::compile_sources`: the filesystem-independent source-buffer API supporting single- and multi-file compilation;
  merges parsed ASTs in source order, deduplicates forward declarations against definitions, checks for conflicts, and compiles the combined program deterministically. Filesystem reads and writes remain in the command-line binary.

## Rust host layout

The IR and the backend are split by concern:

| Module | Owns |
|---|---|
| `ir/types.rs` | `IrType`, `Instruction`, `TypedProgram`, and the mapping from source types |
| `ir/layout.rs` | sizes, alignment, and struct field offsets |
| `ir/lower_stmt.rs` | functions, blocks, statements, and the basic-block builder |
| `ir/lower_expr.rs` | expressions, lvalues, and intrinsic calls |
| `ir/optimize.rs` | AST and IR constant folding, unreachable-block pruning |
| `ir/validate.rs` | IR structure checks and the nesting-depth check |
| `codegen/abi.rs` | `Abi`: argument registers, shadow space, and the scratch register for each target |
| `codegen/format.rs` | `Format`: file header, function directives, read-only data section, and entry stub for each target |
| `codegen/frame.rs` | local slots, prologue, parameter spills, and epilogue |
| `codegen/stmt.rs` | instruction dispatch and control flow |
| `codegen/expr.rs` | constants, locals, memory access, arithmetic, and casts |
| `codegen/call.rs` | calls |
| `codegen/data.rs` | string literals in read-only data |
| `codegen/intrinsics.rs` | `print` and the KrumpyOS kernel intrinsics |

`Abi::for_target` and `Format::for_target` return `None` for a target
without a backend, and code generation then reports it as not implemented.
New per-target behaviour belongs in those two values, not in `Target` checks
spread across the generator.

`clippy.toml` sets `too-many-lines-threshold = 60`. `ir` and `codegen` deny
`clippy::too_many_lines`, so a function longer than 60 lines in either module
fails CI.

`scripts/asm-diff.sh` guards refactors of the host. Run
`sh scripts/asm-diff.sh baseline` before a change and `sh scripts/asm-diff.sh`
after it. The script compiles every K program in the repository for every
implemented target and fails on any byte difference in the assembly or in
the diagnostics. CI builds the baseline from the pull request's base commit
with `sh scripts/asm-diff.sh baseline <rev>`.

### Exemption: recursive tree walks

The Rust host follows the Power of 10 rules except for one: the parser, the
checker, constant folding, and IR lowering recurse over the syntax tree.
They stay recursive, and `parser::MAX_NESTING_DEPTH` (256) bounds their
depth instead:

- The parser counts one level for each block, prefix expression, binary
  operator, index, field access, and call it wraps around an expression. Past
  the limit it reports `nesting depth exceeds the limit of 256`. Every tree
  the parser returns is therefore at most 256 levels deep, so the later
  recursive passes, and the derived `Clone`, `Drop`, and `Debug` on the tree,
  stay within a 2 MiB thread stack in a debug build.
- `ir::check_nesting_depth` measures a tree without recursion. `ir::lower`
  runs it before any other pass, so an AST built through the library API,
  not the parser, gets the same limit.

The limit also applies to programs: a chain of more than 254 binary operators
in one expression is rejected.

## Design constraints

The core should remain deterministic, testable without a filesystem, and suitable for a future freestanding build. Allocation may be used in the Rust bootstrap implementation, but compiler stages should not depend on hidden global state or host-specific behavior. Fixed-width primitive names are now part of the prototype type pipeline; their exact instruction selection remains a backend contract to be completed.

Every stage should preserve enough source span information for diagnostics. Intermediate representations should be serializable or printable so the Rust compiler and future K compiler can be compared during bootstrap.

Compiler artifacts must also carry a target triple, compiler version, language
version, ABI version, and reproducibility metadata. Those fields will allow
KrumpyOS and `kpkg` to reject incompatible binaries and rebuild a package from
an exact source revision when requested.
