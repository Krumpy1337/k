#!/usr/bin/env bash
set -euo pipefail

[ "$#" -eq 1 ] || { echo "usage: $0 <k>" >&2; exit 2; }
ROOT=$(cd "$(dirname "$0")/.." && pwd)
K=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
[ -x "$K" ] || { echo "test-k: $1 is not executable" >&2; exit 2; }
. "$ROOT/tests/k/lib.sh"
cd "$ROOT"

bash tests/k/check-headers.sh

emu_ready=1
emu_problem=$(bash scripts/test-kos.sh check 2>&1) || emu_ready=0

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
skipped=0
cases_skipped=0
case_failed=0
case_skipped=0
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
        linux-arm64) echo aarch64-unknown-linux-gnu ;;
        macos) echo aarch64-apple-darwin ;;
        kos) echo x86_64-kos ;;
        kos-arm64) echo aarch64-kos ;;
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

log_has_call() {
    local want=() words=() word
    read -ra words <<<"$2"
    for word in "${words[@]}"; do
        [ "$word" = "*" ] || word=$((word))
        want+=("$word")
    done
    awk -v want="${want[*]}" '
        BEGIN { n = split(want, args, " ") }
        $1 == "syscall" {
            for (i = 1; i <= n; i++) if (args[i] != "*" && args[i] "" != $(i + 1) "") next
            found = 1; exit
        }
        END { exit !found }' "$1"
}

check_emulated() {
    local name=$1 exe=$2 f=$3 mode=$4 log=$2.log dir=$2.dir value got_exit=0 got_out
    local want_exit want_out key opts=()
    if [ "$emu_ready" -eq 0 ]; then
        skipped=$((skipped + 1))
        case_skipped=1
        return
    fi
    for key in fb win poll ticks tick-step; do
        has_key "$f" "kos-$key" && opts+=("--$key=$(header_value "$f" "kos-$key")")
    done
    mkdir -p "$dir"
    got_out=$(bash scripts/test-kos.sh run --mode "$mode" --timeout 30 --dir "$dir" --log "$log" \
        ${opts[@]+"${opts[@]}"} "$exe" 2>"$exe.stderr") || got_exit=$?
    if ! grep -q '^exit ' "$log" 2>/dev/null; then
        note_fail "$name" "$(tail -n 1 "$exe.stderr")"
        return
    fi
    want_exit=$(header_value "$f" expect-exit)
    want_out=$(header_values "$f" expect-stdout)
    if [ -n "$want_exit" ] && [ "$got_exit" -ne "$want_exit" ]; then
        note_fail "$name" "exit $got_exit, want $want_exit"
    fi
    if has_key "$f" expect-stdout && [ "$got_out" != "$want_out" ]; then
        note_fail "$name" "stdout '$got_out', want '$want_out'"
    fi
    while IFS= read -r value; do
        [ -n "$value" ] || continue
        log_has_call "$log" "$value" || note_fail "$name" "no syscall '$value' in the log"
    done < <(header_values "$f" expect-syscall)
    while IFS= read -r value; do
        [ -n "$value" ] || continue
        ! log_has_call "$log" "$value" || note_fail "$name" "syscall $value was made, want expect-no-syscall"
    done < <(header_values "$f" expect-no-syscall)
}

check_insns() {
    local name=$1 exe=$2 f=$3 key=$4 target mnemonic
    header_values "$f" expect-insn | grep -q "^$key " || return 0
    if [ "$emu_ready" -eq 0 ]; then
        skipped=$((skipped + 1))
        case_skipped=1
        return
    fi
    if ! bash scripts/test-kos.sh insns "$exe" >"$exe.insns" 2>&1; then
        note_fail "$name" "$(tail -n 1 "$exe.insns")"
        return
    fi
    while read -r target mnemonic; do
        [ "$target" = "$key" ] || continue
        grep -qxF -- "$mnemonic" "$exe.insns" || note_fail "$name" "no '$mnemonic' instruction in the $key code"
    done < <(header_values "$f" expect-insn)
}

run_built() {
    local f=$1 key=$2 exe=$3
    case "$key" in
        linux)
            check_run "$f [linux direct]" "$exe" "$f"
            if has_key "$f" expect-syscall || has_key "$f" expect-no-syscall; then
                check_emulated "$f [linux emulated]" "$exe" "$f" linux
            fi
            ;;
        linux-arm64) check_emulated "$f [$key emulated]" "$exe" "$f" linux ;;
        kos | kos-arm64) check_emulated "$f [$key emulated]" "$exe" "$f" kos ;;
    esac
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
        run_built "$f" "$key" "$out.direct"
        check_insns "$f [$key insns]" "$out.direct" "$f" "$key"
        check_fn_map "$f [$key fnmap]" "$f" "$tgt"
    fi

    has_key "$f" skip-asm && return
    fixture_applies "$f" x86_64-unknown-linux-gnu || return 0
    case "$key" in linux | windows | krumpyos) ;; *) return 0 ;; esac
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
    local want
    if has_key "$1" expect-fail && [ "$case_failed" -eq 1 ]; then
        want=$(header_value "$1" expect-fail)
        if grep -vF -- "$want" <<<"${failures%$'\n'}"; then
            echo "FAIL $1: the failures above do not contain '$want'"
            fail=$((fail + 1))
        else
            pass=$((pass + 1))
        fi
    elif [ "$case_failed" -eq 0 ] && [ "$case_skipped" -eq 1 ]; then
        cases_skipped=$((cases_skipped + 1))
    elif has_key "$1" expect-fail; then
        echo "FAIL $1: passed, want a failure containing '$(header_value "$1" expect-fail)'"
        fail=$((fail + 1))
    elif has_key "$1" xfail; then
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

bash scripts/check-sources.sh || fail=$((fail + 1))

for f in tests/k/*.k; do
    case_failed=0 case_skipped=0 failures=
    targets=$(header_value "$f" targets)
    for key in ${targets//,/ }; do run_target "$f" "$key"; done
    [ -n "$targets" ] || run_target "$f" linux
    tally "$f"
done

for f in tests/lint/*.k; do
    case_failed=0 case_skipped=0 failures=
    run_lint "$f"
    tally "$f"
done

if [ "$emu_ready" -eq 0 ]; then
    echo "test-k: SKIPPED $skipped kOS, arm64 and instruction checks in $cases_skipped fixtures"
    echo "test-k: reason: $emu_problem"
    echo "test-k: install the unicorn and capstone Python packages, see docs/self-hosting.md"
fi
echo "test-k: $pass passed, $xfail xfail, $cases_skipped skipped, $fail failed"
[ "$fail" -eq 0 ]
