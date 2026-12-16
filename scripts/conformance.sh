#!/bin/sh
set -eu

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
. "$root/tests/k/lib.sh"

LINUX_TARGET=x86_64-unknown-linux-gnu
KRUMPYOS_TARGET=x86_64-krumpyos
WINDOWS_TARGET=${K_WINDOWS_TARGET:-x86_64-windows}
SHIM=${K_RT_SHIM:-$root/runtime/test/k_rt_msabi_shim.c}
RUN_TIMEOUT=10

usage() {
    echo "usage: $0 <path-to-k> [--target windows]" >&2
    exit 2
}

[ "$#" -ge 1 ] || usage
k=$1
shift
mode=linux
if [ "$#" -gt 0 ]; then
    [ "$#" -eq 2 ] && [ "$1" = --target ] && [ "$2" = windows ] || usage
    mode=windows
fi
case "$k" in
    */*) k=$(CDPATH= cd -- "$(dirname -- "$k")" && pwd)/$(basename -- "$k") ;;
esac

scratch=$root/target/conformance/$mode
rm -rf "$scratch"
mkdir -p "$scratch"

# P3 replaces the body with a link against runtime/build/libk_rt.a once codegen
# stops emitting `_start`.
link_linux() {
    as --64 -o "$2.o" "$1" && ld -o "$2" "$2.o"
}

link_windows() {
    sed 's/^\.section \.rdata,"dr"/.section .rodata/' "$1" >"$2.elf.s" &&
        as --64 -o "$2.o" "$2.elf.s" &&
        objcopy --redefine-sym main=k_main "$2.o" &&
        gcc -no-pie -o "$2" "$SHIM" "$2.o"
}

if [ "$mode" = windows ]; then
    run_target=$WINDOWS_TARGET
    reject_targets=$WINDOWS_TARGET
    printf 'int main() {\n    return 0;\n}\n' >"$scratch/probe.k"
    if ! compile_k "$k" "$scratch/probe.k" "$scratch/probe.s" "$scratch/probe.err" "$WINDOWS_TARGET"; then
        echo "conformance: $k rejects $WINDOWS_TARGET:" >&2
        cat "$scratch/probe.err" >&2
        exit 1
    fi
    if [ ! -f "$SHIM" ]; then
        echo "conformance: missing $SHIM" >&2
        exit 2
    fi
else
    run_target=$LINUX_TARGET
    reject_targets="$LINUX_TARGET $KRUMPYOS_TARGET"
fi

reason=

check_reject() {
    want=$(header_value "$1" expect-error)
    checked=0
    for target in $reject_targets; do
        fixture_applies "$1" "$target" || continue
        checked=1
        base=$scratch/$2.$(target_key "$target")
        if compile_k "$k" "$1" "$base.s" "$base.err" "$target"; then
            reason="$target: accepted, expected rejection containing '$want'"
            return 1
        fi
        if ! grep -qF -- "$want" "$base.err"; then
            reason="$target: diagnostic lacks '$want': $(head -n 1 "$base.err")"
            return 1
        fi
    done
    [ "$checked" -eq 1 ] || reason=skip
}

check_run() {
    fixture_applies "$1" "$run_target" || {
        reason=skip
        return 0
    }
    base=$scratch/$2
    if ! compile_k "$k" "$1" "$base.s" "$base.err" "$run_target"; then
        reason="rejected: $(head -n 1 "$base.err")"
        return 1
    fi
    if ! "link_$mode" "$base.s" "$base" >"$base.link" 2>&1; then
        reason="assemble/link failed: $(head -n 1 "$base.link")"
        return 1
    fi
    if timeout "$RUN_TIMEOUT" "$base" >"$base.out" 2>"$base.stderr"; then
        status=0
    else
        status=$?
    fi
    want=$(header_value "$1" expect-exit)
    if [ "$status" -ne "$want" ]; then
        reason="exit $status, expected $want"
        return 1
    fi
    header_values "$1" expect-stdout >"$base.expected"
    if ! cmp -s "$base.expected" "$base.out"; then
        reason="stdout differs: $(diff "$base.expected" "$base.out" | head -n 5 | tr '\n' ' ')"
        return 1
    fi
}

pass=0
fail=0
skip=0
xfail=0
for fixture in "$root"/tests/k/*.k; do
    name=$(basename "$fixture" .k)
    reason=
    if has_key "$fixture" expect-error; then
        check=check_reject
    else
        check=check_run
    fi
    if "$check" "$fixture" "$name"; then ok=1; else ok=0; fi
    expected_failure=$(header_value "$fixture" xfail)
    if [ "$reason" = skip ]; then
        echo "SKIP $name (not for $mode)"
        skip=$((skip + 1))
    elif [ -n "$expected_failure" ] && [ "$ok" -eq 0 ]; then
        echo "XFAIL $name ($expected_failure): $reason"
        xfail=$((xfail + 1))
    elif [ -n "$expected_failure" ]; then
        echo "FAIL $name: passed but marked xfail ($expected_failure)"
        fail=$((fail + 1))
    elif [ "$ok" -eq 1 ]; then
        echo "PASS $name"
        pass=$((pass + 1))
    else
        echo "FAIL $name: $reason"
        fail=$((fail + 1))
    fi
done

echo "conformance ($mode): $pass passed, $fail failed, $skip skipped, $xfail xfailed"
[ "$fail" -eq 0 ]
