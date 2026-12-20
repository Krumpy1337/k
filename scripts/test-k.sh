#!/usr/bin/env bash
set -euo pipefail

[ "$#" -eq 1 ] || { echo "usage: $0 <k>" >&2; exit 2; }
ROOT=$(cd "$(dirname "$0")/.." && pwd)
K=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
[ -x "$K" ] || { echo "test-k: $1 is not executable" >&2; exit 2; }
. "$ROOT/tests/k/lib.sh"
cd "$ROOT"

bash tests/k/check-headers.sh

SCRATCH=$(mktemp -d "${TMPDIR:-/tmp}/test-k.XXXXXX")
trap 'rm -rf "$SCRATCH"' EXIT

cat >"$SCRATCH/start.s" <<'ASM'
.intel_syntax noprefix
.text
.globl _start
_start:
  xor ebp, ebp
  and rsp, -16
  call main
  mov rdi, rax
  mov eax, 60
  syscall
ASM
as --64 -o "$SCRATCH/start.o" "$SCRATCH/start.s"

pass=0
fail=0
xfail=0
case_failed=0
failures=

note_fail() {
    failures+="FAIL $1: $2"$'\n'
    case_failed=1
}

triple() {
    case "$1" in
        linux) echo x86_64-unknown-linux-gnu ;;
        windows) echo x86_64-windows ;;
        krumpyos) echo x86_64-krumpyos ;;
        *) echo "$1" ;;
    esac
}

check_run() {
    local name=$1 exe=$2 fixture=$3 want_exit want_out got_exit=0 got_out
    want_exit=$(header_value "$fixture" expect-exit)
    want_out=$(header_values "$fixture" expect-stdout)
    got_out=$(timeout 10 "$exe" 2>/dev/null) || got_exit=$?
    [ "$got_exit" -eq "$want_exit" ] || note_fail "$name" "exit $got_exit, want $want_exit"
    if has_key "$fixture" expect-stdout && [ "$got_out" != "$want_out" ]; then
        note_fail "$name" "stdout '$got_out', want '$want_out'"
    fi
}

check_error() {
    local name=$1 errfile=$2 fixture=$3 status=$4 want
    want=$(header_value "$fixture" expect-error)
    if [ "$status" -eq 0 ]; then
        note_fail "$name" "compiled, want error '$want'"
    elif ! grep -qF -- "$want" "$errfile"; then
        note_fail "$name" "error '$(head -n 1 "$errfile")', want '$want'"
    fi
}

fn_sizes() {
    awk '
        /^\.text bytes:/ { text = $3 }
        /^functions:/ { on = 1; next }
        /^---/ { on = 0 }
        on && /^  \+/ { n++; off[n] = substr($1, 2) + 0; name[n] = $2 }
        END {
            for (i = 1; i <= n; i++) {
                end = (i < n) ? off[i + 1] : text
                if (end <= off[i]) { print "!nonincreasing " name[i]; continue }
                print name[i], end - off[i]
            }
        }' "$1"
}

check_fn_map() {
    local name=$1 f=$2 tgt=$3 map sizes fn want got
    has_key "$f" expect-no-fn || has_key "$f" expect-fn-max-bytes || return 0
    map=$SCRATCH/$(basename "$f" .k).$tgt.map
    if ! "$K" debug asm "$f" "$tgt" >"$map" 2>&1; then
        note_fail "$name" "debug asm failed: $(head -n 1 "$map")"
        return
    fi
    sizes=$(fn_sizes "$map")
    if grep -q '^!nonincreasing ' <<<"$sizes"; then
        note_fail "$name" "function map offsets not increasing at $(grep -m1 '^!' <<<"$sizes" | cut -d' ' -f2)"
    fi
    while IFS= read -r fn; do
        [ -n "$fn" ] || continue
        if grep -q "^$fn " <<<"$sizes"; then
            note_fail "$name" "function '$fn' emitted, want expect-no-fn"
        fi
    done < <(header_values "$f" expect-no-fn)
    while read -r fn want; do
        [ -n "$fn" ] || continue
        got=$(awk -v n="$fn" '$1 == n { print $2 }' <<<"$sizes")
        if [ -z "$got" ]; then
            note_fail "$name" "function '$fn' not emitted, want at most $want bytes"
        elif [ "$got" -gt "$want" ]; then
            note_fail "$name" "function '$fn' is $got bytes, want at most $want"
        fi
    done < <(header_values "$f" expect-fn-max-bytes)
}

run_target() {
    local f=$1 key=$2 tgt out rc
    tgt=$(triple "$key")
    out=$SCRATCH/$(basename "$f" .k).$key

    rc=0; "$K" build "$f" -o "$out.direct" "$tgt" >/dev/null 2>"$out.direct.err" || rc=$?
    if has_key "$f" expect-error; then
        check_error "$f [$key direct]" "$out.direct.err" "$f" "$rc"
    elif [ "$rc" -ne 0 ]; then
        note_fail "$f [$key direct]" "build failed: $(head -n 1 "$out.direct.err")"
    else
        [ "$key" != linux ] || check_run "$f [$key direct]" "$out.direct" "$f"
        check_fn_map "$f [$key fnmap]" "$f" "$tgt"
    fi

    has_key "$f" skip-asm && return
    rc=0; compile_k "$K" "$f" "$out.s" "$out.asm.err" "$tgt" || rc=$?
    if has_key "$f" expect-error; then
        check_error "$f [$key asm]" "$out.asm.err" "$f" "$rc"
    elif [ "$rc" -ne 0 ]; then
        note_fail "$f [$key asm]" "compile failed: $(head -n 1 "$out.asm.err")"
    elif [ "$key" = linux ]; then
        if as --64 -o "$out.o" "$out.s" 2>"$out.asm.err" &&
            ld -o "$out.asm" "$SCRATCH/start.o" "$out.o" 2>>"$out.asm.err"; then
            check_run "$f [$key asm]" "$out.asm" "$f"
        else
            note_fail "$f [$key asm]" "as/ld failed: $(head -n 1 "$out.asm.err")"
        fi
    fi
}

run_lint() {
    local f=$1 out=$SCRATCH/$(basename "$1" .k).lint rc=0
    "$K" lint "$f" src/compiler/core/limits.k >"$out" 2>&1 || rc=$?
    if has_key "$f" expect-error; then
        check_error "$f [lint]" "$out" "$f" "$rc"
    elif [ "$(header_value "$f" expect-lint)" != ok ]; then
        note_fail "$f [lint]" "needs 'expect-lint: ok' or 'expect-error: <text>'"
    elif [ "$rc" -ne 0 ]; then
        note_fail "$f [lint]" "lint failed: $(head -n 1 "$out")"
    fi
}

tally() {
    if has_key "$1" xfail; then
        if [ "$case_failed" -eq 1 ]; then
            xfail=$((xfail + 1))
        else
            echo "XPASS $1: passes now, remove 'xfail: $(header_value "$1" xfail)'"
            fail=$((fail + 1))
        fi
    elif [ "$case_failed" -eq 1 ]; then
        printf '%s' "$failures"
        fail=$((fail + 1))
    else
        pass=$((pass + 1))
    fi
}

for f in tests/k/*.k; do
    case_failed=0 failures=
    targets=$(header_value "$f" targets)
    for key in ${targets//,/ }; do run_target "$f" "$key"; done
    [ -n "$targets" ] || run_target "$f" linux
    tally "$f"
done

for f in tests/lint/*.k; do
    case_failed=0 failures=
    run_lint "$f"
    tally "$f"
done

echo "test-k: $pass passed, $xfail xfail, $fail failed"
[ "$fail" -eq 0 ]
