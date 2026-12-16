#!/bin/sh
# Tests packaging/install.sh and packaging/uninstall.sh against fake HOME dirs
# under $TMPDIR using stub binaries (does not build the compiler).
set -eu

fail() {
    printf 'FAIL: %s\n' "$*" >&2
    exit 1
}

root=$(CDPATH='' cd -- "$(dirname -- "$0")/../.." && pwd -P)
work=$(mktemp -d "${TMPDIR:-/tmp}/k-test-install.XXXXXX")
trap 'rm -rf "$work"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# Stage a minimal release directory with dummy k, k-build and libk_rt.a.
pkg=$work/pkg
mkdir -p "$pkg/bin" "$pkg/lib"
cp "$root/packaging/install.sh" "$pkg/install.sh"
cp "$root/packaging/uninstall.sh" "$pkg/uninstall.sh"
chmod 0755 "$pkg/install.sh" "$pkg/uninstall.sh"
printf '#!/bin/sh\necho dummy-k\n' > "$pkg/bin/k"
printf '#!/bin/sh\necho dummy-k-build\n' > "$pkg/bin/k-build"
chmod 0755 "$pkg/bin/k" "$pkg/bin/k-build"
printf 'dummy-rt\n' > "$pkg/lib/libk_rt.a"

assert_block_once() {
    file=$1
    bindir=$2
    [ -f "$file" ] || fail "expected file to exist: $file"
    expected_line=$(printf 'export PATH="%s:$PATH"' "$bindir")
    start_count=$(awk '$0 == "# >>> k >>>" { n++ } END { print n + 0 }' "$file")
    end_count=$(awk '$0 == "# <<< k <<<" { n++ } END { print n + 0 }' "$file")
    line_count=$(K_LINE=$expected_line awk '$0 == ENVIRON["K_LINE"] { n++ } END { print n + 0 }' "$file")
    block_count=$(K_LINE=$expected_line awk '
        $0 == "# >>> k >>>" { state = 1; next }
        state == 1 && $0 == ENVIRON["K_LINE"] { state = 2; next }
        state == 2 && $0 == "# <<< k <<<" { n++; state = 0; next }
        { state = 0 }
        END { print n + 0 }
    ' "$file")
    [ "$start_count" -eq 1 ] || fail "$file: expected 1 start marker, got $start_count"
    [ "$end_count" -eq 1 ] || fail "$file: expected 1 end marker, got $end_count"
    [ "$line_count" -eq 1 ] || fail "$file: expected 1 export PATH line for $bindir, got $line_count"
    [ "$block_count" -eq 1 ] || fail "$file: expected 1 intact block for $bindir, got $block_count"
}

assert_no_block() {
    file=$1
    [ -f "$file" ] || return 0
    if grep -Fxq -- '# >>> k >>>' "$file" || grep -Fxq -- '# <<< k <<<' "$file"; then
        fail "$file: unexpected k PATH block present"
    fi
}

assert_installed() {
    prefix=$1
    [ -x "$prefix/bin/k" ] || fail "missing $prefix/bin/k"
    [ -x "$prefix/bin/k-build" ] || fail "missing $prefix/bin/k-build"
    [ -f "$prefix/lib/libk_rt.a" ] || fail "missing $prefix/lib/libk_rt.a"
}

assert_uninstalled() {
    prefix=$1
    [ ! -e "$prefix/bin/k" ] || fail "still present: $prefix/bin/k"
    [ ! -e "$prefix/bin/k-build" ] || fail "still present: $prefix/bin/k-build"
    [ ! -e "$prefix/lib/libk_rt.a" ] || fail "still present: $prefix/lib/libk_rt.a"
}

# (a) Block added once to .profile, and to .bashrc/.zshrc only when they exist.
home_a1=$work/home_a1
mkdir -p "$home_a1"
HOME=$home_a1 sh "$pkg/install.sh" >/dev/null
assert_installed "$home_a1/.local"
assert_block_once "$home_a1/.profile" "$home_a1/.local/bin"
[ ! -e "$home_a1/.bashrc" ] || fail "home_a1: .bashrc should not be created"
[ ! -e "$home_a1/.zshrc" ] || fail "home_a1: .zshrc should not be created"

home_a2=$work/home_a2
mkdir -p "$home_a2"
printf 'export EXISTING_BASH=1\n' > "$home_a2/.bashrc"
HOME=$home_a2 sh "$pkg/install.sh" >/dev/null
assert_block_once "$home_a2/.profile" "$home_a2/.local/bin"
assert_block_once "$home_a2/.bashrc" "$home_a2/.local/bin"
[ ! -e "$home_a2/.zshrc" ] || fail "home_a2: .zshrc should not be created"

home_a3=$work/home_a3
mkdir -p "$home_a3"
printf 'export EXISTING_ZSH=1\n' > "$home_a3/.zshrc"
HOME=$home_a3 sh "$pkg/install.sh" >/dev/null
assert_block_once "$home_a3/.profile" "$home_a3/.local/bin"
assert_block_once "$home_a3/.zshrc" "$home_a3/.local/bin"
[ ! -e "$home_a3/.bashrc" ] || fail "home_a3: .bashrc should not be created"
printf 'ok (a) block added to .profile and existing .bashrc/.zshrc only\n'

# (b) Second install does not duplicate the block (and updating PREFIX keeps one block).
home_b=$work/home_b
mkdir -p "$home_b"
printf '# profile header\n\nexport FOO="a\\nb"\n\tindented  \n' > "$home_b/.profile"
printf 'alias ll="ls -la"\necho "# >>> k >>>"\nexport FMT="%%s"\n' > "$home_b/.bashrc"
printf 'setopt PROMPT_SUBST\n' > "$home_b/.zshrc"
cp "$home_b/.profile" "$work/orig_b.profile"
cp "$home_b/.bashrc" "$work/orig_b.bashrc"
cp "$home_b/.zshrc" "$work/orig_b.zshrc"

HOME=$home_b sh "$pkg/install.sh" >/dev/null
cp "$home_b/.profile" "$work/first_b.profile"
cp "$home_b/.bashrc" "$work/first_b.bashrc"
cp "$home_b/.zshrc" "$work/first_b.zshrc"

HOME=$home_b sh "$pkg/install.sh" >/dev/null
for name in profile bashrc zshrc; do
    assert_block_once "$home_b/.$name" "$home_b/.local/bin"
    cmp -s "$work/first_b.$name" "$home_b/.$name" || fail "second install changed .$name"
done

custom_prefix=$work/custom_prefix
HOME=$home_b PREFIX=$custom_prefix sh "$pkg/install.sh" >/dev/null
for name in profile bashrc zshrc; do
    assert_block_once "$home_b/.$name" "$custom_prefix/bin"
done
printf 'ok (b) second install does not duplicate block\n'

# (c) --no-modify-path leaves files untouched (neither creates nor modifies).
home_c1=$work/home_c1
mkdir -p "$home_c1"
HOME=$home_c1 sh "$pkg/install.sh" --no-modify-path >/dev/null
assert_installed "$home_c1/.local"
[ ! -e "$home_c1/.profile" ] || fail "home_c1: --no-modify-path created .profile"
[ ! -e "$home_c1/.bashrc" ] || fail "home_c1: --no-modify-path created .bashrc"
[ ! -e "$home_c1/.zshrc" ] || fail "home_c1: --no-modify-path created .zshrc"

home_c2=$work/home_c2
mkdir -p "$home_c2"
printf 'export KEEP_PROFILE=1\n' > "$home_c2/.profile"
printf 'export KEEP_BASHRC=1\n' > "$home_c2/.bashrc"
printf 'export KEEP_ZSHRC=1\n' > "$home_c2/.zshrc"
cp "$home_c2/.profile" "$work/orig_c2.profile"
cp "$home_c2/.bashrc" "$work/orig_c2.bashrc"
cp "$home_c2/.zshrc" "$work/orig_c2.zshrc"

HOME=$home_c2 sh "$pkg/install.sh" --no-modify-path >/dev/null
assert_installed "$home_c2/.local"
for name in profile bashrc zshrc; do
    cmp -s "$work/orig_c2.$name" "$home_c2/.$name" || fail "--no-modify-path modified .$name"
done
printf 'ok (c) --no-modify-path leaves profile files untouched\n'

# (d) Uninstall restores each file byte-for-byte to its pre-install content.
home_d=$work/home_d
mkdir -p "$home_d"
printf '# top comment\n\nexport A="1\\t2"\nprintf "%%s\\n" "$HOME"\n\n' > "$home_d/.profile"
printf 'export PATH="/usr/local/bin:$PATH"\n# comment with # >>> k >>> inside\n' > "$home_d/.bashrc"
: > "$home_d/.zshrc"
cp "$home_d/.profile" "$work/orig_d.profile"
cp "$home_d/.bashrc" "$work/orig_d.bashrc"
cp "$home_d/.zshrc" "$work/orig_d.zshrc"

HOME=$home_d sh "$pkg/install.sh" >/dev/null
assert_installed "$home_d/.local"
for name in profile bashrc zshrc; do
    assert_block_once "$home_d/.$name" "$home_d/.local/bin"
done

HOME=$home_d sh "$pkg/uninstall.sh" >/dev/null
assert_uninstalled "$home_d/.local"
for name in profile bashrc zshrc; do
    assert_no_block "$home_d/.$name"
    cmp -s "$work/orig_d.$name" "$home_d/.$name" || fail "uninstall did not restore .$name byte-for-byte"
done

# Running uninstall a second time is safe and keeps files identical.
HOME=$home_d sh "$pkg/uninstall.sh" >/dev/null
for name in profile bashrc zshrc; do
    cmp -s "$work/orig_d.$name" "$home_d/.$name" || fail "second uninstall changed .$name"
done

# Content appended after install is also preserved byte-for-byte on uninstall.
HOME=$home_d sh "$pkg/install.sh" >/dev/null
printf 'export AFTER_INSTALL=1\n' >> "$home_d/.bashrc"
{ cat "$work/orig_d.bashrc"; printf 'export AFTER_INSTALL=1\n'; } > "$work/expected_d.bashrc"
HOME=$home_d sh "$pkg/uninstall.sh" >/dev/null
cmp -s "$work/expected_d.bashrc" "$home_d/.bashrc" || fail "uninstall did not preserve trailing lines in .bashrc"
printf 'ok (d) uninstall restores each file byte-for-byte\n'

printf 'PASS: tests/packaging/test-install.sh\n'
