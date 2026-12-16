#!/usr/bin/env bash
set -eu

dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
. "$dir/lib.sh"

known_targets=" linux krumpyos windows "
bad=0
count=0

complain() {
    echo "$1: $2" >&2
    bad=1
}

check_fixture() {
    local file=$1 line key value
    local exits=0 errors=0 stdouts=0 targets=0 xfails=0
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
            *) complain "$file" "unknown header key '$key'" ;;
        esac
    done < <(header_lines "$file")

    [ $((exits + errors)) -gt 0 ] || complain "$file" "no expectation (need expect-exit or expect-error)"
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
