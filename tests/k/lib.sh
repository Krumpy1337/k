# Shared fixture helpers, sourced by scripts/test-k.sh and tests/k/check-headers.sh. POSIX sh.
#
# A fixture header is the run of `// key: value` lines at the top of the file.

header_lines() {
    awk '!/^\/\//{exit} {sub(/^\/\/ ?/, ""); print}' "$1"
}

header_values() {
    header_lines "$1" | awk -v key="$2" '{
        i = index($0, ":")
        if (i > 0 && substr($0, 1, i - 1) == key) {
            value = substr($0, i + 1)
            sub(/^ /, "", value)
            print value
        }
    }'
}

header_value() {
    header_values "$1" "$2" | head -n 1
}

has_key() {
    header_lines "$1" | grep -q "^$2:"
}

# Short target names used by the `targets:` header.
target_key() {
    case "$1" in
        default | x86_64-unknown-linux-gnu) echo linux ;;
        x86_64-krumpyos) echo krumpyos ;;
        aarch64-unknown-linux-gnu) echo linux-arm64 ;;
        aarch64-apple-darwin) echo macos ;;
        x86_64-kos) echo kos ;;
        aarch64-kos) echo kos-arm64 ;;
        "${K_WINDOWS_TARGET:-x86_64-windows}") echo windows ;;
        *) echo "$1" ;;
    esac
}

fixture_applies() {
    _applies_targets=$(header_value "$1" targets)
    [ -z "$_applies_targets" ] && return 0
    case ",$_applies_targets," in
        *",$(target_key "$2"),"*) return 0 ;;
        *) return 1 ;;
    esac
}

# compile_k <k> <src.k> <out.s> <errfile> [target]; an empty target means the
# compiler's default target.
compile_k() {
    if [ -n "${5:-}" ]; then
        "$1" compile "$2" -o "$3" "$5" >/dev/null 2>"$4"
    else
        "$1" compile "$2" -o "$3" >/dev/null 2>"$4"
    fi
}
