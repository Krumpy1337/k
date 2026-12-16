#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION="${1:-0.1.0}"
BUILD="$ROOT/target/selfhost"
DIST="$ROOT/dist"

cd "$ROOT"
mkdir -p "$BUILD" "$DIST"

echo "=== 1. Rust reference tests & Power-of-10 lint ==="
cargo test --quiet
cargo build --release --quiet
RUST_K="$ROOT/target/release/k"
mapfile -t SOURCES < <(tr -d '\r' < "$ROOT/compiler/sources.txt" | grep -v '^$')
"$RUST_K" lint "${SOURCES[@]}"

echo "=== 2. Build Linux & Windows runtimes ==="
make -s -C "$ROOT/runtime" build/libk_rt.a build/k_rt_win.o

echo "=== 3. Stage 1: Rust compiles K compiler (Linux x86-64) ==="
"$RUST_K" compile "${SOURCES[@]}" -o "$BUILD/stage1.s" x86_64-unknown-linux-gnu
as --64 -o "$BUILD/stage1.o" "$BUILD/stage1.s"
ld --build-id=none -o "$BUILD/k-stage1" "$BUILD/stage1.o" "$ROOT/runtime/build/libk_rt.a"

echo "=== 4. Stage 2: Stage 1 K compiler compiles itself ==="
"$BUILD/k-stage1" compile "${SOURCES[@]}" -o "$BUILD/stage2.s" x86_64-unknown-linux-gnu
as --64 -o "$BUILD/stage2.o" "$BUILD/stage2.s"
ld --build-id=none -o "$BUILD/k-stage2" "$BUILD/stage2.o" "$ROOT/runtime/build/libk_rt.a"

echo "=== 5. Stage 3: Stage 2 K compiler compiles itself ==="
"$BUILD/k-stage2" compile "${SOURCES[@]}" -o "$BUILD/stage3.s" x86_64-unknown-linux-gnu
as --64 -o "$BUILD/stage3.o" "$BUILD/stage3.s"
ld --build-id=none -o "$BUILD/k-stage3" "$BUILD/stage3.o" "$ROOT/runtime/build/libk_rt.a"

echo "=== 6. Fixpoint verification (Stage 2 == Stage 3) ==="
cmp -s "$BUILD/stage2.s" "$BUILD/stage3.s" || { echo "FAIL: stage2.s != stage3.s" >&2; exit 1; }
cmp -s "$BUILD/k-stage2" "$BUILD/k-stage3" || { echo "FAIL: k-stage2 != k-stage3" >&2; exit 1; }
echo "PASS: byte-for-byte identical Stage 2 == Stage 3 self-hosting fixpoint!"

echo "=== 7. Cross-compile self-hosted Windows k.exe (using Stage 2 K compiler) ==="
"$BUILD/k-stage2" compile "${SOURCES[@]}" -o "$BUILD/win.s" x86_64-windows
x86_64-w64-mingw32-as --64 -o "$BUILD/win.o" "$BUILD/win.s"
x86_64-w64-mingw32-gcc -nostdlib -Wl,-e,k_rt_entry -Wl,--no-insert-timestamp \
    -o "$BUILD/k.exe" "$BUILD/win.o" "$ROOT/runtime/build/k_rt_win.o" -lkernel32

echo "=== 8. Package Linux tarball & Windows MSI installer ==="
cp "$BUILD/k-stage3" "$DIST/k"
cp "$BUILD/k.exe" "$DIST/k.exe"
sh "$ROOT/scripts/package.sh" "$DIST/k" "$DIST/k.exe" "$VERSION"
sh "$ROOT/scripts/package.sh" --check-repro "$DIST/k" "$DIST/k.exe" "$VERSION"

echo "=== DONE: Self-hosted release artifacts in $DIST ==="
ls -lh "$DIST"
