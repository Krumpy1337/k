#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION="${1:-0.1.0}"
BUILD="$ROOT/target/selfhost"
DIST="$ROOT/dist"
K_BIN="${K_BIN:-}"
K_BOOTSTRAP="${K_BOOTSTRAP:-$ROOT/../k-bootstrap}"

cd "$ROOT"
mkdir -p "$BUILD" "$DIST"
mapfile -t SOURCES < <(tr -d '\r' < "$ROOT/compiler/sources.txt" | grep -v '^$')

if [ -z "$K_BIN" ]; then
  if [ -x "$DIST/k" ]; then
    K_BIN="$DIST/k"
  elif command -v k >/dev/null 2>&1; then
    K_BIN="$(command -v k)"
  elif [ -f "$K_BOOTSTRAP/Cargo.toml" ]; then
    echo "=== Cold-start bootstrap from $K_BOOTSTRAP ==="
    cargo build --manifest-path "$K_BOOTSTRAP/Cargo.toml" --release --quiet
    RUST_K="$K_BOOTSTRAP/target/release/k"
    "$RUST_K" lint "${SOURCES[@]}"
    make -s -C "$ROOT/runtime" build/libk_rt.a
    "$RUST_K" compile "${SOURCES[@]}" -o "$BUILD/stage1.s" x86_64-unknown-linux-gnu
    as --64 -o "$BUILD/stage1.o" "$BUILD/stage1.s"
    ld --build-id=none -o "$BUILD/k-stage1" "$BUILD/stage1.o" "$ROOT/runtime/build/libk_rt.a"
    K_BIN="$BUILD/k-stage1"
  else
    echo "error: no installed 'k' binary found and no '$K_BOOTSTRAP' repo available" >&2
    exit 1
  fi
fi

echo "=== 1. Stage 2: $K_BIN emits native ELF64 directly (zero as/ld/rust) ==="
"$K_BIN" build "${SOURCES[@]}" -o "$BUILD/k-stage2" x86_64-unknown-linux-gnu
chmod +x "$BUILD/k-stage2"

echo "=== 2. Stage 3: Stage 2 native ELF64 emits Stage 3 native ELF64 directly ==="
"$BUILD/k-stage2" build "${SOURCES[@]}" -o "$BUILD/k-stage3" x86_64-unknown-linux-gnu
chmod +x "$BUILD/k-stage3"

echo "=== 3. Fixpoint verification (Stage 2 == Stage 3) ==="
cmp -s "$BUILD/k-stage2" "$BUILD/k-stage3" || { echo "FAIL: k-stage2 != k-stage3" >&2; exit 1; }
echo "PASS: byte-for-byte identical native ELF64 Stage 2 == Stage 3 fixpoint!"

echo "=== 4. Emit native Windows PE32+ k.exe directly ==="
"$BUILD/k-stage3" build "${SOURCES[@]}" -o "$BUILD/k.exe" x86_64-windows

echo "=== 5. Package Linux tarball & Windows MSI installer ==="
cp "$BUILD/k-stage3" "$DIST/k"
cp "$BUILD/k.exe" "$DIST/k.exe"
sh "$ROOT/scripts/package.sh" "$DIST/k" "$DIST/k.exe" "$VERSION"
sh "$ROOT/scripts/package.sh" --check-repro "$DIST/k" "$DIST/k.exe" "$VERSION"

echo "=== DONE: Standalone Self-Hosted Release Artifacts in $DIST ==="
ls -lh "$DIST"
