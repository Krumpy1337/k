#!/bin/sh
# scripts/package.sh [--check-repro] <linux-k> <windows-k.exe> <version>
#
# Writes to $DIST (default dist/):
#   k-<version>-x86_64-linux.tar.gz  reproducible
#   k-<version>-x64.msi              not reproducible (wixl stamps GUIDs and times)
#   SHA256SUMS
# --check-repro builds the tarball twice in separate temp dirs and compares hashes;
# it writes nothing to $DIST. RUNTIME_DIR overrides the runtime source folder.
set -eu

die() {
    printf 'package.sh: %s\n' "$*" >&2
    exit 2
}

root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd -P)
pkg=$root/packaging
runtime=${RUNTIME_DIR:-$root/runtime}
dist=${DIST:-$root/dist}

repro=0
if [ "${1:-}" = --check-repro ]; then
    repro=1
    shift
fi
[ "$#" -eq 3 ] || die "usage: scripts/package.sh [--check-repro] <linux-k> <windows-k.exe> <version>"
linux_k=$1
win_k=$2
version=$3

[ -f "$linux_k" ] || die "Linux compiler not found: $linux_k"
[ -f "$win_k" ] || die "Windows compiler not found: $win_k"
command -v file >/dev/null 2>&1 || die "'file' not found; needed to check the compiler binaries"
case $(file -b "$linux_k") in
    "ELF 64-bit LSB executable, x86-64, "*"statically linked"*) ;;
    *) die "Linux compiler must be a static ELF64 x86-64 executable: $linux_k is '$(file -b "$linux_k")'" ;;
esac
case $(file -b "$win_k") in
    "PE32+ executable "*"(console), x86-64"*) ;;
    *) die "Windows compiler must be a PE32+ x86-64 console executable: $win_k is '$(file -b "$win_k")'" ;;
esac
win_k=$(CDPATH='' cd -- "$(dirname -- "$win_k")" && pwd -P)/$(basename -- "$win_k")
printf '%s\n' "$version" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' ||
    die "version must be MAJOR.MINOR.PATCH (MSI ProductVersion rule), got '$version'"
[ -f "$runtime/Makefile" ] ||
    die "$runtime/Makefile not found; the runtime must exist to build lib/libk_rt.a and lib/k_rt_win.o"
for tool in make tar gzip sha256sum; do
    command -v "$tool" >/dev/null 2>&1 || die "'$tool' not found"
done

export LC_ALL=C TZ=UTC
umask 022
scratch=$(mktemp -d "${TMPDIR:-/tmp}/k-package.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

build_runtime() {
    rm -rf "$1/runtime"
    cp -R "$runtime" "$1/runtime"
    rm -rf "$1/runtime/build"
    make -s -C "$1/runtime" build/libk_rt.a build/k_rt_win.o >&2
}

stage_tarball() {
    work=$1
    name=k-$version-x86_64-linux
    tree=$work/$name
    mkdir -p "$tree/bin" "$tree/lib"
    cp "$linux_k" "$tree/bin/k"
    cp "$pkg/k-build" "$tree/bin/k-build"
    cp "$work/runtime/build/libk_rt.a" "$tree/lib/libk_rt.a"
    cp "$pkg/install.sh" "$pkg/uninstall.sh" "$tree/"
    cp "$root/docs/install.md" "$tree/INSTALL.md"
    find "$tree" -type d -exec chmod 0755 {} +
    find "$tree" -type f -exec chmod 0644 {} +
    chmod 0755 "$tree/bin/k" "$tree/bin/k-build" "$tree/install.sh" "$tree/uninstall.sh"
    tar --format=gnu --sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner \
        -C "$work" -cf - "$name" | gzip -n -9 >"$work/$name.tar.gz"
    printf '%s\n' "$work/$name.tar.gz"
}

stage_msi() {
    work=$1
    out=$2
    command -v wixl >/dev/null 2>&1 || die "'wixl' not found (msitools); needed to build the MSI"
    sed 's/$/\r/' "$pkg/k-build.cmd" >"$work/k-build.cmd"
    wixl -a x64 -D Version="$version" -D KExe="$win_k" -D KBuildCmd="$work/k-build.cmd" \
        -D RtObj="$work/runtime/build/k_rt_win.o" -o "$out" "$pkg/k.wxs"
}

if [ "$repro" -eq 1 ]; then
    for n in 1 2; do
        mkdir "$scratch/$n"
        build_runtime "$scratch/$n"
        tarball=$(stage_tarball "$scratch/$n")
        sha256sum "$tarball" | cut -d' ' -f1 >"$scratch/$n.sha"
        printf 'build %s: %s\n' "$n" "$(cat "$scratch/$n.sha")"
    done
    cmp -s "$scratch/1.sha" "$scratch/2.sha" || die "tarball is not reproducible: hashes differ"
    printf 'reproducible: tarball hashes match\n'
    exit 0
fi

build_runtime "$scratch"
tarball=$(stage_tarball "$scratch")
msi=k-$version-x64.msi
stage_msi "$scratch" "$scratch/$msi"
mkdir -p "$dist"
cp "$tarball" "$scratch/$msi" "$dist/"
(
    cd "$dist"
    printf '# %s is not reproducible: wixl embeds fresh GUIDs and timestamps on every build.\n' "$msi"
    sha256sum "$(basename "$tarball")" "$msi"
) >"$dist/SHA256SUMS.tmp"
mv -f "$dist/SHA256SUMS.tmp" "$dist/SHA256SUMS"
printf 'wrote %s/%s\nwrote %s/%s\nwrote %s/SHA256SUMS\n' "$dist" "$(basename "$tarball")" "$dist" "$msi" "$dist"
