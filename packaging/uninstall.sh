#!/bin/sh
# Removes the files install.sh put under ${PREFIX:-$HOME/.local}
# and removes the k PATH block from ~/.profile, ~/.bashrc and ~/.zshrc.
set -eu

prefix=${PREFIX:-$HOME/.local}

tmp_file=
cleanup() {
    if [ -n "$tmp_file" ]; then
        rm -f "$tmp_file"
    fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

for f in bin/k bin/k-build lib/libk_rt.a; do
    if [ -e "$prefix/$f" ]; then
        rm -f "$prefix/$f"
        printf 'removed %s\n' "$prefix/$f"
    fi
done

remove_path_block() {
    file=$1
    [ -f "$file" ] || return 0
    grep -Fxq -- '# >>> k >>>' "$file" || return 0
    tmp_file=$file.tmp.$$
    awk '
        BEGIN {
            start = "# >>> k >>>"
            end = "# <<< k <<<"
            in_block = 0
            buf = ""
        }
        !in_block && $0 == start {
            in_block = 1
            buf = $0 "\n"
            next
        }
        in_block && $0 == start {
            printf "%s", buf
            buf = $0 "\n"
            next
        }
        in_block {
            if ($0 == end) {
                in_block = 0
                buf = ""
            } else {
                buf = buf $0 "\n"
            }
            next
        }
        { print }
        END {
            if (in_block) {
                printf "%s", buf
            }
        }
    ' "$file" > "$tmp_file"
    if ! cmp -s "$file" "$tmp_file"; then
        cat "$tmp_file" > "$file"
        printf 'updated %s\n' "$file"
    fi
    rm -f "$tmp_file"
    tmp_file=
}

if [ -n "${HOME:-}" ]; then
    for rc in "$HOME/.profile" "$HOME/.bashrc" "$HOME/.zshrc"; do
        remove_path_block "$rc"
    done
fi
