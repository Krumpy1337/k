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

echo "=== 2. Build bootstrap Linux runtime (Stage 1 only) ==="
make -s -C "$ROOT/runtime" build/libk_rt.a

echo "=== 3. Stage 1: Rust bootstrap compiles K compiler ==="
"$RUST_K" compile "${SOURCES[@]}" -o "$BUILD/stage1.s" x86_64-unknown-linux-gnu
as --64 -o "$BUILD/stage1.o" "$BUILD/stage1.s"
ld --build-id=none -o "$BUILD/k-stage1" "$BUILD/stage1.o" "$ROOT/runtime/build/libk_rt.a"

echo "=== 4. Stage 2: Stage 1 K emits native ELF64 directly (NO as / NO ld) ==="
"$BUILD/k-stage1" build "${SOURCES[@]}" -o "$BUILD/k-stage2" x86_64-unknown-linux-gnu
chmod +x "$BUILD/k-stage2"

echo "=== 5. Stage 3: Stage 2 native ELF64 emits Stage 3 native ELF64 directly (NO as / NO ld) ==="
"$BUILD/k-stage2" build "${SOURCES[@]}" -o "$BUILD/k-stage3" x86_64-unknown-linux-gnu
chmod +x "$BUILD/k-stage3"

echo "=== 6. Native ELF64 Fixpoint Verification (Stage 2 == Stage 3) ==="
cmp -s "$BUILD/k-stage2" "$BUILD/k-stage3" || { echo "FAIL: k-stage2 != k-stage3" >&2; exit 1; }
echo "PASS: byte-for-byte identical native ELF64 Stage 2 == Stage 3 fixpoint (zero as/ld/gcc)!"

echo "=== 7. Emit native Windows PE32+ k.exe directly from Stage 3 K (NO mingw / NO gcc / NO ld) ==="
"$BUILD/k-stage3" build "${SOURCES[@]}" -o "$BUILD/k.exe" x86_64-windows

echo "=== 8. Verify native Linux & Windows binary types ==="
file "$BUILD/k-stage3" "$BUILD/k.exe"

echo "=== 9. Package Linux tarball & Windows MSI installer ==="
cp "$BUILD/k-stage3" "$DIST/k"
cp "$BUILD/k.exe" "$DIST/k.exe"
sh "$ROOT/scripts/package.sh" "$DIST/k" "$DIST/k.exe" "$VERSION"
sh "$ROOT/scripts/package.sh" --check-repro "$DIST/k" "$DIST/k.exe" "$VERSION"

echo "=== DONE: 100% Standalone Self-Hosted Release Artifacts in $DIST ==="
ls -lh "$DIST"
