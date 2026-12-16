#!/bin/sh
# Removes the `k` compiler binary from $PREFIX (default ~/.local).
set -eu

prefix=${PREFIX:-$HOME/.local}
rm -f "$prefix/bin/k"
echo "Removed $prefix/bin/k"
