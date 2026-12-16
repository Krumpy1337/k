#!/bin/sh
# Removes the files install.sh put under ${PREFIX:-$HOME/.local}.
set -eu

prefix=${PREFIX:-$HOME/.local}

for f in bin/k bin/k-build lib/libk_rt.a; do
    if [ -e "$prefix/$f" ]; then
        rm -f "$prefix/$f"
        printf 'removed %s\n' "$prefix/$f"
    fi
done
