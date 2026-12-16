#!/usr/bin/env sh
# Compiles compiler/sources.txt as one program with the Rust host.
# Until the K compiler rewrite lands, the old sources fail with a duplicate
# `lex_one`; that one diagnostic is reported as XFAIL. Any other failure fails.
set -eu

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"

cargo build --offline --quiet
scratch=$root/target/check-bootstrap
rm -rf "$scratch"
mkdir -p "$scratch"

sources=
while IFS= read -r source; do
    [ -n "$source" ] && sources="$sources $source"
done < compiler/sources.txt

# shellcheck disable=SC2086
if target/debug/k compile $sources -o "$scratch/compiler.s" 2>"$scratch/compiler.err"; then
    echo "PASS check-bootstrap: compiler/sources.txt compiles as one program"
    exit 0
fi

if [ -s "$scratch/compiler.err" ] && ! grep -v 'duplicate function `lex_one`' "$scratch/compiler.err" | grep -q .; then
    echo "XFAIL check-bootstrap: duplicate \`lex_one\` until the K compiler rewrite lands"
    exit 0
fi

echo "FAIL check-bootstrap: compiler/sources.txt does not compile:" >&2
cat "$scratch/compiler.err" >&2
exit 1
