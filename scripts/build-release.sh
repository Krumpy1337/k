#!/usr/bin/env bash
# Builds standalone, self-hosted Linux ELF64 and Windows PE32+ binaries of K
# using an existing `k` binary (zero Rust, gcc, as, or ld required).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIST="$ROOT/dist"
BUILD="$ROOT/target/selfhost"
mkdir -p "$DIST" "$BUILD"

mapfile -t SOURCES < <(tr -d '\r' < "$ROOT/src/compiler/sources.txt" | grep -v '^$')

K_HOST="${K_HOST:-$(command -v k || echo "$DIST/k-linux-x86_64")}"
[ -x "$K_HOST" ] || { echo "error: no executable 'k' found at $K_HOST" >&2; exit 1; }

echo "=== Host -> Stage 1 (Linux ELF64) ==="
(cd "$ROOT" && "$K_HOST" build "${SOURCES[@]}" -o "$BUILD/k-stage1" x86_64-unknown-linux-gnu)
chmod +x "$BUILD/k-stage1"

echo "=== Stage 1 -> Stage 2 (Linux ELF64) ==="
(cd "$ROOT" && "$BUILD/k-stage1" build "${SOURCES[@]}" -o "$BUILD/k-stage2" x86_64-unknown-linux-gnu)
chmod +x "$BUILD/k-stage2"

echo "=== Stage 2 -> Stage 3 (Linux ELF64 fixed-point check) ==="
(cd "$ROOT" && "$BUILD/k-stage2" build "${SOURCES[@]}" -o "$BUILD/k-stage3" x86_64-unknown-linux-gnu)
chmod +x "$BUILD/k-stage3"
cmp -s "$BUILD/k-stage2" "$BUILD/k-stage3" || { echo "FAIL: Stage 2 != Stage 3" >&2; exit 1; }
echo "PASS: byte-for-byte identical Linux ELF64 Stage 2 == Stage 3"

echo "=== Self-hosted Power-of-10 lint ==="
(cd "$ROOT" && "$BUILD/k-stage3" lint "${SOURCES[@]}")

echo "=== Cross-compile Windows PE32+ ==="
(cd "$ROOT" && "$BUILD/k-stage3" build "${SOURCES[@]}" -o "$DIST/k.exe" x86_64-windows)
cp -f "$BUILD/k-stage3" "$DIST/k-linux-x86_64"
cp -f "$BUILD/k-stage3" "$DIST/k"
echo "Done: $DIST/k, $DIST/k-linux-x86_64, and $DIST/k.exe"
