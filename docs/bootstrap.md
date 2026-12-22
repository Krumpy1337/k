# How K is bootstrapped

K is written in K, so you need a K compiler to build one. This page lists the compiler chain that leads to HEAD and the rules that keep the chain usable. The stages that remain are in [the self-hosting roadmap](self-hosting.md).

## Build from an existing compiler

`scripts/build-release.sh` builds the compiler three times and fails unless Stage 2 and Stage 3 are identical:

```sh
K_HOST=./dist/k ./scripts/build-release.sh
```

A single step looks like this:

```sh
dist/k build src/compiler/main.k -o k-next x86_64-unknown-linux-gnu
```

`src/compiler/main.k` holds one `import` line per compiler module, in the order of [`src/compiler/sources.txt`](../src/compiler/sources.txt). `scripts/check-sources.sh` fails if the two lists differ. `scripts/test-k.sh` and CI run that check.

A compiler from before the `import` statement existed cannot read `main.k`. Give it the file list instead, and run the command under `bash`, because zsh does not split `$(...)` into words:

```bash
dist/k build $(cat src/compiler/sources.txt) -o k-next x86_64-unknown-linux-gnu
```

## The chain from the seed binary

A compiler can build a commit only if it already parses the syntax that the commit uses. Start from the last seed binary that needs no Rust, and build each commit with the compiler from the commit before it:

```text
seed -> d552123 -> 894dae8 -> 89c006c -> 755446d -> 48de5df -> e16fffa -> ccf1d3f -> HEAD
```

These older commits keep their module list in `compiler/sources.txt`, without the `src/` prefix.

On 2026-12-18, a replay of this chain reproduced every binary byte for byte up to the HEAD of that day. Later commits have not been replayed from the seed.

The seed binary is not in the repository, so no script runs the chain. The Rust compiler that produced the first seed is in the separate `k-bootstrap` repository, as a recovery path.

## Rules for compiler sources

- Use only syntax that the previous released compiler already parses.
- Change the language notes and the tests in the same commit as the language rule.
- Keep compiler output deterministic. The Stage 2 and Stage 3 comparison depends on it.
- Run the same fixtures on hosted and kOS builds of the compiler.
