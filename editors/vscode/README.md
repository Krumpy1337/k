# K language support for VS Code

This directory contains TextMate grammars and language configurations for
editing `.k` and assembly (`.s`, `.S`, `.asm`) files.

K highlighting covers:
- Control flow and module directives (`import`, `if`, `else`, `while`, `for`, `in`, `switch`, `match`, `case`, `default`, `_:`, `break`, `continue`, `return`)
- Declarations and modifiers (`let`, `const`, `static`, `struct`, `enum`, `extern`, `volatile`, `pure`, `interrupt`, `packed`, `align`, `sizeof`)
- Primitive types (`void`, `bool`, `char`, `int`, `u8`, `u16`, `u32`, `u64`, `i32`, `i64`, `f64`)
- Numeric literals (hex, binary, float, decimal with `_` separators), strings, chars, and comments
- Operators (including `..` range and compound assignments) and punctuation
- Compiler builtins and `k_rt_*` runtime intrinsics across x86-64 and AArch64

Assembly highlighting covers `.s`, `.S`, and `.asm` files, including directives,
labels, x86-64 and AArch64 instructions and registers, immediates, strings, and
comments.

To use it locally during development:

1. Open `editors/vscode` as a folder in VS Code.
2. Press `F5` to launch an Extension Development Host.
3. Open a `.k` or assembly file in that new window. Select **K** or
   **K Assembly** as the language if VS Code does not detect it automatically.

The extension has no runtime dependencies. To install it permanently, package
the folder with the VS Code extension tooling and install the resulting `.vsix`
file from **Extensions: Install from VSIX**.

The repository also includes `.gitattributes` with a Linguist override so
GitHub identifies `.k` files on the web. GitHub's web highlighter is maintained
by Linguist; the TextMate grammar here is for local editors.

This extension is a host-development tool. On target systems, KrumpyOS (`kOS`)
ships with `ked`, its native Vim-inspired editor.
