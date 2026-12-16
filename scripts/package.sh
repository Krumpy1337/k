#!/usr/bin/env bash
# Packages standalone Linux .tar.gz and Windows .msi installers for K.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="${1:-0.1.0}"
LINUX_K="${2:-$ROOT/dist/k-linux-x86_64}"
WIN_K="${3:-$ROOT/dist/k.exe}"
DIST="$ROOT/dist"

mkdir -p "$DIST"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

if [ -f "$LINUX_K" ]; then
  TREE="$WORK/k-$VERSION-linux-x86_64"
  mkdir -p "$TREE/bin"
  cp "$LINUX_K" "$TREE/bin/k"
  cp "$ROOT/packaging/install.sh" "$TREE/install.sh"
  cp "$ROOT/packaging/uninstall.sh" "$TREE/uninstall.sh"
  chmod 0755 "$TREE/bin/k" "$TREE/install.sh" "$TREE/uninstall.sh"
  tar -czf "$DIST/k-$VERSION-linux-x86_64.tar.gz" -C "$WORK" "k-$VERSION-linux-x86_64"
  echo "Built $DIST/k-$VERSION-linux-x86_64.tar.gz"
fi

if [ -f "$WIN_K" ] && command -v wixl >/dev/null 2>&1; then
  wixl -a x64 -D Version="$VERSION" -D KExe="$WIN_K" \
    -o "$DIST/k-$VERSION-x64.msi" "$ROOT/packaging/k.wxs"
  echo "Built $DIST/k-$VERSION-x64.msi"
fi
