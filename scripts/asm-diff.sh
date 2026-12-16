#!/bin/sh
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
out="$root/target/asm-diff"
targets="x86_64-unknown-linux-gnu x86_64-krumpyos"

build_compiler() {
    if [ -z "${1:-}" ]; then
        cargo build --offline --quiet --manifest-path "$root/Cargo.toml"
        k="$root/target/debug/k"
        return
    fi
    src="$out/base-src"
    rm -rf "$src"
    mkdir -p "$src"
    git -C "$root" archive "$1" | tar -x -C "$src"
    cargo build --offline --quiet --manifest-path "$src/Cargo.toml" --target-dir "$out/base-build"
    k="$out/base-build/debug/k"
}

programs() {
    for file in examples/*.k; do
        echo "examples-$(basename "$file" .k) $file"
    done
    echo "compiler-hello compiler/hello.k"
    echo "lexer-conformance compiler/lexer_conformance.k"
    echo "lexer-conformance-harness compiler/lexer.k compiler/lexer_conformance_harness.k"
    echo "compiler-modules compiler/parser.k compiler/backend.k compiler/driver.k compiler/main.k"
    echo "compiler-sources $(tr '\n' ' ' < compiler/sources.txt)"
}

emit_all() {
    dest=$1
    rm -rf "$dest"
    mkdir -p "$dest"
    cd "$root"
    programs | while read -r name files; do
        for target in $targets; do
            base="$dest/$name.$target"
            if "$k" compile $files -o "$base.s" "$target" 2> "$base.err"; then
                rm "$base.err"
            else
                rm -f "$base.s"
            fi
        done
    done
}

case "${1:-}" in
    baseline)
        build_compiler "${2:-}"
        emit_all "$out/baseline"
        echo "asm-diff: baseline saved to target/asm-diff/baseline ($(ls "$out/baseline" | wc -l) files)"
        ;;
    "")
        if [ ! -d "$out/baseline" ]; then
            echo "asm-diff: no baseline; run 'sh scripts/asm-diff.sh baseline' first" >&2
            exit 2
        fi
        build_compiler ""
        emit_all "$out/current"
        if (cd "$out" && diff -r -q baseline current); then
            echo "asm-diff: identical ($(ls "$out/current" | wc -l) files)"
        else
            echo "asm-diff: output differs from baseline" >&2
            exit 1
        fi
        ;;
    *)
        echo "usage: sh scripts/asm-diff.sh [baseline [REV]]" >&2
        exit 2
        ;;
esac
