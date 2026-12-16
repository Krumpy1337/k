#!/bin/sh
# Installs k, k-build and libk_rt.a from this release folder into
# ${PREFIX:-$HOME/.local}.
set -eu

src=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd -P)
prefix=${PREFIX:-$HOME/.local}

put() {
    from=$src/$1
    to=$prefix/$1
    [ -f "$from" ] || { printf 'install.sh: missing %s\n' "$from" >&2; exit 2; }
    mkdir -p "$(dirname -- "$to")"
    cp -f "$from" "$to.tmp.$$"
    chmod "$2" "$to.tmp.$$"
    mv -f "$to.tmp.$$" "$to"
    printf 'installed %s\n' "$to"
}

put bin/k 0755
put bin/k-build 0755
put lib/libk_rt.a 0644

case ":${PATH:-}:" in
*":$prefix/bin:"*) ;;
*) printf '\n%s/bin is not on PATH. Add this line to your shell profile:\n  export PATH="%s/bin:$PATH"\n' "$prefix" "$prefix" ;;
esac
