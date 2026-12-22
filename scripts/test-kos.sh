#!/usr/bin/env bash
set -euo pipefail

usage() {
    cat >&2 <<EOF
usage: $0 check
       $0 run [--mode kos|linux] [--dir DIR] [--log FILE] [options] <binary> [args...]
       $0 insns <binary>
       $0 self-build <k> [x86_64-kos|aarch64-kos ...]
EOF
    exit 2
}

[ "$#" -gt 0 ] || usage
ROOT=$(cd "$(dirname "$0")/.." && pwd)

# A shared directory such as /tmp could hold another user's packages.
if [ -n "${TMPDIR:-}" ] && [ -O "$TMPDIR/pydeps" ]; then
    export PYTHONPATH="${PYTHONPATH:+$PYTHONPATH:}$TMPDIR/pydeps"
fi
export PYTHONDONTWRITEBYTECODE=1

emu() {
    python3 "$ROOT/scripts/kos_emu.py" "$@"
}

self_build() {
    local k target scratch
    [ "$#" -gt 0 ] || usage
    k=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
    shift
    [ "$#" -gt 0 ] || set -- x86_64-kos aarch64-kos
    scratch=$(mktemp -d "${TMPDIR:-/tmp}/kos-self-build.XXXXXX")
    trap "rm -rf '$scratch'" EXIT
    cp -R "$ROOT/src" "$scratch/src"
    cd "$scratch"
    for target in "$@"; do
        "$k" build src/compiler/main.k -o "host-$target" "$target"
        emu run --timeout 1800 --dir "$scratch" "host-$target" \
            build src/compiler/main.k -o "self-$target" "$target"
        cmp "host-$target" "self-$target"
        echo "PASS: the $target compiler rebuilt itself byte for byte in the emulator runner"
    done
}

case "$1" in
    check | run | insns) emu "$@" ;;
    self-build) shift; self_build "$@" ;;
    *) usage ;;
esac
