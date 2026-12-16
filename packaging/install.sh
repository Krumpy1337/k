#!/bin/sh
# Installs the standalone `k` compiler binary into $PREFIX (default ~/.local).
set -eu

here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
prefix=${PREFIX:-$HOME/.local}
bin="$prefix/bin"

mkdir -p "$bin"
cp -f "$here/bin/k" "$bin/k"
chmod 0755 "$bin/k"

echo "Installed k to $bin/k"
case ":$PATH:" in
  *":$bin:"*) ;;
  *) echo "Add $bin to your PATH: export PATH=\"$bin:\$PATH\"" ;;
esac
