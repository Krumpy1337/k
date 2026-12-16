# Self-Hosted K Compiler (`compiler/`)

30 modular `.k` files written in pure K under NASA Power of 10 rules, organized by subsystem:

```text
compiler/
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
├── backend/
│   ├── asm/                 # Intel-syntax x86-64 `.s` emitter (`k compile`)
│   │   ├── codegen_abi.k
│   │   ├── codegen_expr.k
│   │   └── codegen_stmt.k
│   └── x64/                 # Direct x86-64 machine-code backend (`k build`, `k debug`)
│       ├── x64_buf.k
│       ├── x64_enc.k
│       ├── x64_emit_expr.k
│       ├── x64_emit_stmt.k
│       ├── x64_kernel.k     # Freestanding KrumpyOS builtins, ISR `iretq`, COM1 runtime
│       ├── x64_rt_linux.k   # Embedded Linux raw-syscall runtime
│       └── x64_rt_win.k     # Embedded Windows kernel32.dll IAT runtime
├── format/                  # Direct binary format writers
│   ├── fmt_elf.k            # ELF64 executable writer
│   └── fmt_pe.k             # PE32+ executable writer
├── debug/                   # Multi-level debugger dumps (`k debug tokens|ast|asm`)
│   └── debug_dump.k
└── cli/                     # Driver, CLI dispatch, and `main`
    ├── driver.k
    ├── cli.k
    └── main.k
```

## Rebuild & Verify

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\build-selfhost.ps1
```
