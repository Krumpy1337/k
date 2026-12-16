#!/bin/sh
# Installs k, k-build and libk_rt.a from this release folder into
# ${PREFIX:-$HOME/.local}, and adds <prefix>/bin to PATH in ~/.profile
# (plus ~/.bashrc and ~/.zshrc if they exist) unless --no-modify-path is given.
set -eu

modify_path=1
while [ "$#" -gt 0 ]; do
    case "$1" in
        --no-modify-path) modify_path=0 ;;
        *)
            printf 'install.sh: unknown option: %s\nusage: install.sh [--no-modify-path]\n' "$1" >&2
            exit 2
            ;;
    esac
    shift
done

src=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd -P)
prefix=${PREFIX:-$HOME/.local}

case "$prefix" in
    /) bindir=/bin ;;
    */) bindir=${prefix%/}/bin ;;
    *) bindir=$prefix/bin ;;
esac

tmp_file=
cleanup() {
    if [ -n "$tmp_file" ]; then
        rm -f "$tmp_file"
    fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

put() {
    from=$src/$1
    to=$prefix/$1
    [ -f "$from" ] || { printf 'install.sh: missing %s\n' "$from" >&2; exit 2; }
    mkdir -p "$(dirname -- "$to")"
    tmp_file=$to.tmp.$$
    cp -f "$from" "$tmp_file"
    chmod "$2" "$tmp_file"
    mv -f "$tmp_file" "$to"
    tmp_file=
    printf 'installed %s\n' "$to"
}

add_path_block() {
    file=$1
    tmp_file=$file.tmp.$$
    if [ -f "$file" ]; then
        K_BINDIR=$bindir awk '
            BEGIN {
                start = "# >>> k >>>"
                end = "# <<< k <<<"
                line = "export PATH=\"" ENVIRON["K_BINDIR"] ":$PATH\""
                in_block = 0
                replaced = 0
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
                    if (!replaced) {
                        print start
                        print line
                        print end
                        replaced = 1
                    }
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
                if (!replaced) {
                    print start
                    print line
                    print end
                }
            }
        ' "$file" > "$tmp_file"
    else
        printf '# >>> k >>>\nexport PATH="%s:$PATH"\n# <<< k <<<\n' "$bindir" > "$tmp_file"
    fi
    if [ ! -f "$file" ] || ! cmp -s "$file" "$tmp_file"; then
        cat "$tmp_file" > "$file"
        printf 'updated %s\n' "$file"
    fi
    rm -f "$tmp_file"
    tmp_file=
}

put bin/k 0755
put bin/k-build 0755
put lib/libk_rt.a 0644

if [ "$modify_path" -eq 1 ]; then
    if [ -z "${HOME:-}" ]; then
        printf 'install.sh: HOME is not set; pass --no-modify-path to skip profile edits\n' >&2
        exit 2
    fi
    add_path_block "$HOME/.profile"
    for rc in "$HOME/.bashrc" "$HOME/.zshrc"; do
        if [ -f "$rc" ]; then
            add_path_block "$rc"
        fi
    done
fi
