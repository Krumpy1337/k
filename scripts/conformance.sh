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

RUNTIME=$root/runtime/build/libk_rt.a
RUNTIME_WIN=$root/runtime/build/k_rt_win.o
MINGW_AS=${MINGW_AS:-x86_64-w64-mingw32-as}
MINGW_CC=${MINGW_CC:-x86_64-w64-mingw32-gcc}

# k_test_movaps faults unless its caller left rsp 16-byte aligned at the call.
# k_test_rdi_rsi_probe calls k_test_probe_callee(1, 2, 3, 4, 5) the Win64 way
# and returns 1 when the callee returned 15 and preserved rdi and rsi.
write_helper() {
    if [ "$mode" = windows ]; then arg=rcx; else arg=rdi; fi
    cat <<HELPER
.intel_syntax noprefix
.text
.globl k_test_movaps
k_test_movaps:
  push rbp
  mov rbp, rsp
  sub rsp, 16
  movaps XMMWORD PTR [rsp], xmm0
  mov rax, $arg
  leave
  ret
HELPER
}

write_probe() {
    cat <<'HELPER'
.intel_syntax noprefix
.text
.globl k_test_rdi_rsi_probe
k_test_rdi_rsi_probe:
  push rbp
  mov rbp, rsp
  push rdi
  push rsi
  sub rsp, 48
  mov rdi, 0x1122334455667788
  mov rsi, 0x0102030405060708
  mov QWORD PTR [rsp+32], 5
  mov rcx, 1
  mov rdx, 2
  mov r8, 3
  mov r9, 4
  call k_test_probe_callee
  cmp rax, 15
  jne .Lprobe_fail
  mov rcx, 0x1122334455667788
  cmp rdi, rcx
  jne .Lprobe_fail
  mov rcx, 0x0102030405060708
  cmp rsi, rcx
  jne .Lprobe_fail
  mov rax, 1
  jmp .Lprobe_done
.Lprobe_fail:
  mov rax, 0
.Lprobe_done:
  add rsp, 48
  pop rsi
  pop rdi
  leave
  ret
HELPER
}

# Objects a fixture links besides itself: the movaps helper, plus the probe
# when the fixture calls it.
helpers() {
    printf '%s\n' "$scratch/helper$1.o"
    if grep -q k_test_rdi_rsi_probe "$2"; then
        printf '%s\n' "$scratch/rdi_rsi_probe$1.o"
    fi
}

link_linux() {
    as --64 -o "$2.o" "$1" &&
        ld --build-id=none -o "$2" "$2.o" $(helpers "" "$1") "$RUNTIME"
}

# Runs the Win64 object on Linux through the ms_abi shim, and also links a PE
# with mingw against k_rt_win.o to prove no symbol is left unresolved.
link_windows() {
    as --64 -o "$2.o" "$1" &&
        objcopy --redefine-sym main=k_main "$2.o" &&
        gcc -no-pie -o "$2" "$SHIM" "$2.o" $(helpers "" "$1") &&
        "$MINGW_AS" -o "$2.pe.o" "$1" &&
        "$MINGW_CC" -nostdlib -Wl,--no-insert-timestamp -Wl,-e,k_rt_entry \
            -o "$2.exe" "$2.pe.o" $(helpers .pe "$1") "$RUNTIME_WIN" -lkernel32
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
    for need in "$SHIM" "$RUNTIME_WIN"; do
        if [ ! -f "$need" ]; then
            echo "conformance: missing $need (run make -C runtime)" >&2
            exit 2
        fi
    done
else
    run_target=$LINUX_TARGET
    reject_targets="$LINUX_TARGET $KRUMPYOS_TARGET"
    if [ ! -f "$RUNTIME" ]; then
        echo "conformance: missing $RUNTIME (run make -C runtime)" >&2
        exit 2
    fi
fi

write_helper >"$scratch/helper.s"
as --64 -o "$scratch/helper.o" "$scratch/helper.s"
if [ "$mode" = windows ]; then
    write_probe >"$scratch/rdi_rsi_probe.s"
    as --64 -o "$scratch/rdi_rsi_probe.o" "$scratch/rdi_rsi_probe.s"
    "$MINGW_AS" -o "$scratch/helper.pe.o" "$scratch/helper.s"
    "$MINGW_AS" -o "$scratch/rdi_rsi_probe.pe.o" "$scratch/rdi_rsi_probe.s"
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
