#!/bin/sh
set -eu

# `default` compiles with no target argument. Add x86_64-windows here once the
# Rust host implements it.
TARGETS="default x86_64-unknown-linux-gnu x86_64-krumpyos"

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
. "$root/tests/k/lib.sh"

if [ "$#" -ne 1 ]; then
    echo "usage: $0 <path-to-k>" >&2
    exit 2
fi
candidate=$1
case "$candidate" in
    */*) candidate=$(CDPATH= cd -- "$(dirname -- "$candidate")" && pwd)/$(basename -- "$candidate") ;;
esac

(cd "$root" && cargo build --offline --quiet)
reference=$root/target/debug/k

scratch=$root/target/differential
rm -rf "$scratch"
mkdir -p "$scratch"

target_arg() {
    [ "$1" = default ] || echo "$1"
}

printf 'int main() {\n    return 0;\n}\n' >"$scratch/probe.k"

pass=0
fail=0
skip=0
shown=0
for target in $TARGETS; do
    dir=$scratch/$target
    mkdir -p "$dir"
    if ! compile_k "$reference" "$scratch/probe.k" "$dir/probe.s" "$dir/probe.err" "$(target_arg "$target")"; then
        echo "FAIL $target: rejected by the reference host"
        cat "$dir/probe.err"
        fail=$((fail + 1))
        continue
    fi
    for fixture in "$root"/tests/k/*.k; do
        name=$(basename "$fixture" .k)
        if ! fixture_applies "$fixture" "$target"; then
            skip=$((skip + 1))
            continue
        fi
        ref=$dir/$name.ref
        cand=$dir/$name.cand
        if compile_k "$reference" "$fixture" "$ref.s" "$ref.err" "$(target_arg "$target")"; then ref_ok=1; else ref_ok=0; fi
        if compile_k "$candidate" "$fixture" "$cand.s" "$cand.err" "$(target_arg "$target")"; then cand_ok=1; else cand_ok=0; fi
        problem=
        if [ "$ref_ok" -ne "$cand_ok" ]; then
            [ "$ref_ok" -eq 1 ] && problem="reference accepts, candidate rejects" || problem="reference rejects, candidate accepts"
        elif [ "$ref_ok" -eq 1 ] && ! cmp -s "$ref.s" "$cand.s"; then
            problem="assembly differs"
        fi
        if [ -z "$problem" ]; then
            pass=$((pass + 1))
            continue
        fi
        echo "FAIL $target $name: $problem"
        fail=$((fail + 1))
        [ "$shown" -eq 0 ] || continue
        shown=1
        if [ "$problem" = "assembly differs" ]; then
            diff -u "$ref.s" "$cand.s" | head -n 60 || true
        else
            echo "--- reference stderr"
            cat "$ref.err"
            echo "--- candidate stderr"
            cat "$cand.err"
        fi
    done
done

echo "differential: $pass identical, $fail mismatched, $skip not applicable"
[ "$fail" -eq 0 ]
