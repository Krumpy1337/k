#!/usr/bin/env bash
set -euo pipefail

[ "$#" -eq 2 ] || { echo "usage: $0 <old_k> <new_k>" >&2; exit 2; }

ROOT=$(cd "$(dirname "$0")/.." && pwd)
OLD_K=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
NEW_K=$(cd "$(dirname "$2")" && pwd)/$(basename "$2")

[ -x "$OLD_K" ] || { echo "bench-k: $1 is not executable" >&2; exit 2; }
[ -x "$NEW_K" ] || { echo "bench-k: $2 is not executable" >&2; exit 2; }

cd "$ROOT"

TARGET=x86_64-unknown-linux-gnu
BENCH=bench/loop.k
RUNS=11

SCRATCH=$(mktemp -d "${TMPDIR:-/tmp}/bench-k.XXXXXX")
trap 'rm -rf "$SCRATCH"' EXIT

elf_text_bytes() {
    local bin=$1 hex
    hex=$(readelf -SW "$bin" 2>/dev/null | awk '$2==".text" {print "0x"$6; exit}')
    if [ -z "$hex" ]; then
        hex=$(readelf -lW "$bin" | awk '$1=="LOAD" && $7=="R" && $8=="E" {print $5; exit}')
    fi
    [ -n "$hex" ] || { echo "bench-k: could not determine .text size of $bin" >&2; exit 1; }
    printf '%d\n' "$((hex))"
}

elf_file_bytes() {
    stat -c %s "$1"
}

fmt_sec() {
    awk -v ns="$1" 'BEGIN { printf "%.4f s", ns / 1000000000.0 }'
}

fmt_pct_delta() {
    awk -v old="$1" -v new="$2" 'BEGIN {
        if (old == 0) { printf "n/a"; exit }
        d = new - old
        p = (d * 100.0) / old
        printf "%+.2f%%", p
    }'
}

fmt_speedup() {
    awk -v old="$1" -v new="$2" 'BEGIN {
        if (new == 0) { printf "n/a"; exit }
        printf "%.3fx", old / new
    }'
}

"$OLD_K" build "$BENCH" -o "$SCRATCH/loop_old" "$TARGET"
"$NEW_K" build "$BENCH" -o "$SCRATCH/loop_new" "$TARGET"

old_text=$(elf_text_bytes "$SCRATCH/loop_old")
new_text=$(elf_text_bytes "$SCRATCH/loop_new")
old_elf=$(elf_file_bytes "$SCRATCH/loop_old")
new_elf=$(elf_file_bytes "$SCRATCH/loop_new")

old_times=()
new_times=()
old_ck=""
new_ck=""

for ((i = 1; i <= RUNS; i++)); do
    t0=$(date +%s%N)
    ck=$("$SCRATCH/loop_old")
    t1=$(date +%s%N)
    if [ -z "$old_ck" ]; then
        old_ck=$ck
    elif [ "$ck" != "$old_ck" ]; then
        echo "bench-k: old checksum mismatch on run $i: got '$ck', expected '$old_ck'" >&2
        exit 1
    fi
    old_times+=("$((t1 - t0))")

    t0=$(date +%s%N)
    ck=$("$SCRATCH/loop_new")
    t1=$(date +%s%N)
    if [ -z "$new_ck" ]; then
        new_ck=$ck
    elif [ "$ck" != "$new_ck" ]; then
        echo "bench-k: new checksum mismatch on run $i: got '$ck', expected '$new_ck'" >&2
        exit 1
    fi
    new_times+=("$((t1 - t0))")
done

if [ "$old_ck" != "$new_ck" ]; then
    echo "bench-k: checksum mismatch! old='$old_ck' new='$new_ck'" >&2
    exit 1
fi

median_ns() {
    printf '%s\n' "$@" | sort -n | sed -n "$((( $# + 1 ) / 2))p"
}

old_med=$(median_ns "${old_times[@]}")
new_med=$(median_ns "${new_times[@]}")

mapfile -t SRCS < src/compiler/sources.txt

t0=$(date +%s%N)
"$OLD_K" build "${SRCS[@]}" -o "$SCRATCH/self_old" "$TARGET"
t1=$(date +%s%N)
old_self=$((t1 - t0))

t0=$(date +%s%N)
"$NEW_K" build "${SRCS[@]}" -o "$SCRATCH/self_new" "$TARGET"
t1=$(date +%s%N)
new_self=$((t1 - t0))
old_self_text=$(elf_text_bytes "$SCRATCH/self_old")
new_self_text=$(elf_text_bytes "$SCRATCH/self_new")

echo "bench-k ($BENCH, $RUNS runs):"
echo "  old: $1"
echo "  new: $2"
echo "  .text bytes: $(printf '%d -> %d (%s)' "$old_text" "$new_text" "$(fmt_pct_delta "$old_text" "$new_text")")"
echo "  ELF size:    $(printf '%d -> %d (%s)' "$old_elf" "$new_elf" "$(fmt_pct_delta "$old_elf" "$new_elf")")"
echo "  median wall: $(fmt_sec "$old_med") -> $(fmt_sec "$new_med") ($(fmt_speedup "$old_med" "$new_med"))"
echo "  checksums:   match ($old_ck)"
echo "  compiler .text bytes (self-built): $(printf '%d -> %d (%s)' "$old_self_text" "$new_self_text" "$(fmt_pct_delta "$old_self_text" "$new_self_text")")"
echo "  self-build (informational): $(fmt_sec "$old_self") -> $(fmt_sec "$new_self") ($(fmt_speedup "$old_self" "$new_self"))"
