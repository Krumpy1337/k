#!/usr/bin/env bash
set -eu

dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
. "$dir/lib.sh"

known_targets=" linux krumpyos windows linux-arm64 macos kos kos-arm64 "
int='-?(0x[0-9A-Fa-f]+|[0-9]+)'
bad=0
count=0

complain() {
    echo "$1: $2" >&2
    bad=1
}

check_single() {
    [ "$(header_values "$1" "$2" | wc -l)" -le 1 ] || complain "$1" "$2 appears more than once"
}

check_fixture() {
    local file=$1 line key value
    local exits=0 errors=0 fnmaps=0 stdouts=0 targets=0 xfails=0 insns=0
    local fixture_targets
    fixture_targets=$(header_value "$file" targets)
    while IFS= read -r line; do
        key=${line%%:*}
        value=${line#*:}
        value=${value# }
        if [ "$key" = "$line" ]; then
            complain "$file" "header line is not 'key: value': $line"
            continue
        fi
        case "$key" in
            expect-exit)
                exits=$((exits + 1))
                if ! [[ "$value" =~ ^[0-9]+$ ]] || [ "$value" -gt 255 ]; then
                    complain "$file" "expect-exit must be an integer 0..255, got '$value'"
                fi
                ;;
            expect-stdout) stdouts=$((stdouts + 1)) ;;
            expect-error)
                errors=$((errors + 1))
                [ -n "$value" ] || complain "$file" "expect-error needs a diagnostic substring"
                ;;
            targets)
                targets=$((targets + 1))
                local target
                for target in ${value//,/ }; do
                    [[ "$known_targets" == *" $target "* ]] || complain "$file" "unknown target '$target'"
                done
                [ -n "$value" ] || complain "$file" "targets is empty"
                ;;
            xfail)
                xfails=$((xfails + 1))
                [ -n "$value" ] || complain "$file" "xfail needs a reason"
                ;;
            skip-asm)
                [ -n "$value" ] || complain "$file" "skip-asm needs a reason"
                ;;
            expect-no-fn)
                fnmaps=$((fnmaps + 1))
                [[ "$value" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] ||
                    complain "$file" "expect-no-fn needs one function name, got '$value'"
                ;;
            expect-fn-max-bytes)
                fnmaps=$((fnmaps + 1))
                [[ "$value" =~ ^[A-Za-z_][A-Za-z0-9_]*\ [0-9]+$ ]] ||
                    complain "$file" "expect-fn-max-bytes needs '<name> <bytes>', got '$value'"
                ;;
            expect-insn)
                insns=$((insns + 1))
                if ! [[ "$value" =~ ^([a-z0-9-]+)\ [a-z][a-z0-9.]*$ ]]; then
                    complain "$file" "expect-insn needs '<target key> <mnemonic>', got '$value'"
                elif [[ ",${fixture_targets:-linux}," != *",${BASH_REMATCH[1]},"* ]]; then
                    complain "$file" "expect-insn target '${BASH_REMATCH[1]}' is not in targets"
                fi
                ;;
            kos-fb | kos-win | kos-ticks | kos-tick-step)
                [[ "$value" =~ ^$int$ ]] || complain "$file" "$key needs one integer, got '$value'"
                ;;
            kos-poll)
                [[ "$value" =~ ^$int(,$int)*$ ]] ||
                    complain "$file" "kos-poll needs comma-separated integers, got '$value'"
                ;;
            expect-syscall)
                [[ "$value" =~ ^[0-9]+(\ ($int|\*)){0,6}$ ]] ||
                    complain "$file" "expect-syscall needs '<number> [arg...]', got '$value'"
                ;;
            expect-no-syscall)
                [[ "$value" =~ ^[0-9]+$ ]] ||
                    complain "$file" "expect-no-syscall needs one number, got '$value'"
                ;;
            expect-fail)
                [ -n "$value" ] || complain "$file" "expect-fail needs a failure substring"
                ;;
            *) complain "$file" "unknown header key '$key'" ;;
        esac
    done < <(header_lines "$file")

    [ $((exits + errors + fnmaps + insns)) -gt 0 ] ||
        complain "$file" "no expectation (need expect-exit, expect-error, expect-insn, expect-no-fn or expect-fn-max-bytes)"
    for key in kos-fb kos-win kos-poll kos-ticks kos-tick-step expect-fail; do
        check_single "$file" "$key"
    done
    if has_key "$file" expect-syscall || has_key "$file" expect-no-syscall; then
        [ "$exits" -gt 0 ] || complain "$file" "syscall checks require expect-exit"
    fi
    [ "$exits" -le 1 ] || complain "$file" "expect-exit appears more than once"
    [ "$errors" -le 1 ] || complain "$file" "expect-error appears more than once"
    [ "$targets" -le 1 ] || complain "$file" "targets appears more than once"
    [ "$xfails" -le 1 ] || complain "$file" "xfail appears more than once"
    if [ "$errors" -gt 0 ] && [ $((exits + stdouts)) -gt 0 ]; then
        complain "$file" "expect-error cannot be combined with expect-exit or expect-stdout"
    fi
    if [ "$stdouts" -gt 0 ] && [ "$exits" -eq 0 ]; then
        complain "$file" "expect-stdout requires expect-exit"
    fi
}

[ "$#" -gt 0 ] || set -- "$dir"/*.k
for file in "$@"; do
    [ -e "$file" ] || continue
    count=$((count + 1))
    check_fixture "$file"
done

if [ "$count" -eq 0 ]; then
    echo "check-headers: no fixtures found" >&2
    exit 1
fi
if [ "$bad" -ne 0 ]; then
    exit 1
fi
echo "check-headers: $count fixtures ok"
