# Self-Hosted K Compiler (`src/compiler/`)

`sources.txt` lists the compiler modules. They are written in K under the rules that [`k lint`](../../docs/lint.md) checks:

```text
src/compiler/
├── sources.txt              # Ordered module list for the build scripts
├── main.k                   # Imports the same modules, in the same order
├── core/                    # Limits, arena allocator, I/O, types, AST
│   ├── limits.k
│   ├── arena.k
│   ├── io.k
│   ├── types.k
│   └── ast.k
├── frontend/                # Lexer, recursive-free parser, layout & type checker
│   ├── lexer.k
│   ├── parser_core.k
│   ├── parser_expr.k
│   ├── parser_stmt.k
│   ├── parser_decl.k
│   ├── sema_layout.k
│   └── sema_check.k
├── lint/                    # Built-in NASA Power of 10 linter (`k lint`)
│   ├── lint_core.k
│   └── lint_rules.k
├── ir/                      # Functional SSA IR middle-end (`%mem` + `%io` + block args)
│   ├── ir_core.k
│   ├── ir_lower.k
│   └── ir_opt.k
├── backend/
│   ├── asm/                 # Intel-syntax x86-64 `.s` emitter (`k compile`)
│   ├── x64/                 # Direct x86-64 IR machine-code backend (`k build`, `k debug`)
│   └── arm64/               # Direct AArch64 IR machine-code backend (`k build`)
├── format/                  # ELF64, PE32+, Mach-O64, and SHA-256 writers
├── debug/                   # Multi-level debugger dumps (`k debug tokens|ast|ir|asm`)
└── cli/                     # Driver, CLI dispatch, and `main`
```

When you add a module, add it to both `sources.txt` and `main.k`. `scripts/check-sources.sh` fails if they differ.

## Rebuild and verify

```sh
# Linux
K_HOST=./dist/k ./scripts/build-release.sh
bash scripts/test-k.sh dist/k
```

```powershell
# Windows
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\build-selfhost.ps1
```

To build the compiler for one target, use `main.k`:

```sh
k build src/compiler/main.k -o k-kos x86_64-kos
```
