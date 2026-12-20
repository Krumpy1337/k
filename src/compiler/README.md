# Self-Hosted K Compiler (`src/compiler/`)

39 modular `.k` files written in pure K under NASA Power of 10 rules, organized by subsystem:

```text
src/compiler/
├── sources.txt              # Ordered module list for self-hosting builds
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

## Rebuild & Verify

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\build-selfhost.ps1
```
