#!/usr/bin/env bash
set -u

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
RUNTIME_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
BUILD_DIR="$RUNTIME_DIR/build"
TEST_BUILD_DIR="$BUILD_DIR/test"

mkdir -p "$TEST_BUILD_DIR"

PASS_COUNT=0
FAIL_COUNT=0

pass() {
    echo "PASS: $1"
    PASS_COUNT=$((PASS_COUNT + 1))
}

fail() {
    echo "FAIL: $1 -- $2"
    FAIL_COUNT=$((FAIL_COUNT + 1))
}

# 1. Linux end-to-end test (SysV .s calling k_rt_write and returning 3, linked with ld --build-id=none)
test_linux_e2e() {
    local name="linux_e2e"
    local obj="$TEST_BUILD_DIR/linux_e2e.o"
    local bin="$TEST_BUILD_DIR/linux_e2e"

    if ! as --64 -o "$obj" "$SCRIPT_DIR/linux_e2e.s"; then
        fail "$name" "failed to assemble linux_e2e.s"
        return
    fi
    if ! ld --build-id=none -o "$bin" "$obj" "$BUILD_DIR/libk_rt.a"; then
        fail "$name" "failed to link linux_e2e against libk_rt.a"
        return
    fi

    local out rc
    out="$("$bin")"
    rc=$?
    if [ "$rc" -ne 3 ]; then
        fail "$name" "expected exit code 3, got $rc"
        return
    fi
    if [ "$out" != "hello from k_rt" ]; then
        fail "$name" "expected stdout 'hello from k_rt', got '$out'"
        return
    fi
    pass "$name"
}

# 2. Linux full runtime API test (reserve, argc/argv, read/write_file, panic, exit)
test_linux_rt_api() {
    local name="linux_rt_api"
    local obj="$TEST_BUILD_DIR/linux_api_test.o"
    local bin="$TEST_BUILD_DIR/linux_api_test"
    local tmpfile="$TEST_BUILD_DIR/rt_roundtrip.txt"
    rm -f "$tmpfile"

    if ! as --64 -o "$obj" "$SCRIPT_DIR/linux_api_test.s"; then
        fail "$name" "failed to assemble linux_api_test.s"
        return
    fi
    if ! ld --build-id=none -o "$bin" "$obj" "$BUILD_DIR/libk_rt.a"; then
        fail "$name" "failed to link linux_api_test against libk_rt.a"
        return
    fi

    # 2a. Normal mode: reserve + argc/argv + write_file/read_file + error paths
    local out rc
    out="$("$bin" normal "$tmpfile")"
    rc=$?
    if [ "$rc" -ne 0 ] || [ "$out" != "linux-rt-roundtrip!" ]; then
        fail "$name" "normal mode failed (rc=$rc, out='$out')"
        return
    fi

    # 2b. Double reserve must panic with stderr message and exit code 101
    local err
    err="$("$bin" double-reserve 2>&1 >/dev/null)"
    rc=$?
    if [ "$rc" -ne 101 ] || [ -z "$err" ]; then
        fail "$name" "double-reserve expected exit 101 + stderr, got rc=$rc err='$err'"
        return
    fi

    # 2c. Explicit k_rt_panic writes message to stderr and exits 101
    err="$("$bin" panic 2>&1 >/dev/null)"
    rc=$?
    if [ "$rc" -ne 101 ] || [ "$err" != "boom!" ]; then
        fail "$name" "panic expected exit 101 + 'boom!', got rc=$rc err='$err'"
        return
    fi

    # 2d. Explicit k_rt_exit(42) exits 42
    "$bin" exit42
    rc=$?
    if [ "$rc" -ne 42 ]; then
        fail "$name" "exit42 expected exit 42, got rc=$rc"
        return
    fi

    rm -f "$tmpfile"
    pass "$name"
}

# 3. Windows command-line parser unit tests (compiled with host gcc)
test_cmdline_parser() {
    local name="cmdline_parser"
    local bin="$TEST_BUILD_DIR/test_cmdline_parser"

    if ! gcc -O2 -Wall -Wextra -Werror -o "$bin" \
        "$RUNTIME_DIR/windows/k_rt.c" \
        "$SCRIPT_DIR/test_cmdline_parser.c"; then
        fail "$name" "failed to compile command-line parser tests with host gcc"
        return
    fi

    if ! "$bin"; then
        fail "$name" "parser unit tests reported failures"
        return
    fi
    pass "$name"
}

# 4. ms_abi harness test (5 args w/ stack arg + 32B shadow space, rsp % 16 == 8, rdi/rsi/rbx preserved)
test_msabi_harness() {
    local name="msabi_harness"
    local caller_obj="$TEST_BUILD_DIR/msabi_caller.o"
    local bin="$TEST_BUILD_DIR/msabi_harness"

    if ! as --64 -o "$caller_obj" "$SCRIPT_DIR/msabi_caller.s"; then
        fail "$name" "failed to assemble msabi_caller.s"
        return
    fi
    if ! gcc -O2 -fomit-frame-pointer -fno-stack-protector -Wall -Wextra -Werror \
        -o "$bin" "$SCRIPT_DIR/msabi_harness.c" "$caller_obj"; then
        fail "$name" "failed to build msabi_harness"
        return
    fi

    if ! "$bin"; then
        fail "$name" "msabi_harness failed"
        return
    fi
    pass "$name"
}

# 5. ms_abi shim end-to-end test (Win64 .s -> as --64 -> objcopy main=k_main -> link with shim)
test_msabi_shim_e2e() {
    local name="msabi_shim_e2e"
    local raw_obj="$TEST_BUILD_DIR/msabi_shim_e2e_raw.o"
    local renamed_obj="$TEST_BUILD_DIR/msabi_shim_e2e.o"
    local bin="$TEST_BUILD_DIR/msabi_shim_e2e"
    local tmpfile="$TEST_BUILD_DIR/shim_roundtrip.txt"
    rm -f "$tmpfile"

    if ! as --64 -o "$raw_obj" "$SCRIPT_DIR/msabi_shim_e2e.s"; then
        fail "$name" "failed to assemble msabi_shim_e2e.s"
        return
    fi
    if ! objcopy --redefine-sym main=k_main "$raw_obj" "$renamed_obj"; then
        fail "$name" "objcopy --redefine-sym main=k_main failed"
        return
    fi
    if ! gcc -O2 -Wall -Wextra -Werror -o "$bin" \
        "$SCRIPT_DIR/k_rt_msabi_shim.c" "$renamed_obj"; then
        fail "$name" "failed to link msabi_shim_e2e with k_rt_msabi_shim.c"
        return
    fi

    local out rc
    out="$("$bin" "$tmpfile")"
    rc=$?
    rm -f "$tmpfile"
    if [ "$rc" -ne 7 ]; then
        fail "$name" "expected exit code 7, got $rc"
        return
    fi
    if [ "$out" != "win64-shim-ok" ]; then
        fail "$name" "expected stdout 'win64-shim-ok', got '$out'"
        return
    fi
    pass "$name"
}

# 6. Verify k_rt_win.o imports ONLY allowed kernel32 symbols (+ main) and links cleanly with -lkernel32
test_win_imports() {
    local name="win_kernel32_imports"
    local obj="$BUILD_DIR/k_rt_win.o"

    if [ ! -f "$obj" ]; then
        fail "$name" "$obj does not exist"
        return
    fi

    local syms
    if ! syms="$(x86_64-w64-mingw32-nm -u "$obj" | awk '{print $2}' | sort)"; then
        fail "$name" "x86_64-w64-mingw32-nm -u failed"
        return
    fi

    local expected
    expected="$(printf '%s\n' \
        __imp_CloseHandle \
        __imp_CreateFileA \
        __imp_ExitProcess \
        __imp_GetCommandLineA \
        __imp_GetFileSizeEx \
        __imp_GetStdHandle \
        __imp_ReadFile \
        __imp_VirtualAlloc \
        __imp_WriteFile \
        main | sort)"

    if [ "$syms" != "$expected" ]; then
        fail "$name" "unexpected undefined symbols in k_rt_win.o: got [$(echo "$syms" | tr '\n' ' ')], expected [$(echo "$expected" | tr '\n' ' ')]"
        return
    fi

    # Also verify PE link against ONLY -lkernel32 succeeds with zero CRT
    local smoke_obj="$TEST_BUILD_DIR/win_link_smoke.o"
    local smoke_exe="$TEST_BUILD_DIR/win_link_smoke.exe"
    if ! x86_64-w64-mingw32-as -o "$smoke_obj" "$SCRIPT_DIR/win_link_smoke.s"; then
        fail "$name" "failed to assemble win_link_smoke.s"
        return
    fi
    if ! x86_64-w64-mingw32-gcc -nostdlib -Wl,-e,k_rt_entry -Wl,--no-insert-timestamp \
        -o "$smoke_exe" "$obj" "$smoke_obj" -lkernel32; then
        fail "$name" "failed to link k_rt_win.o with only -lkernel32"
        return
    fi

    pass "$name"
}

test_deterministic_archive() {
    local name="deterministic_archive"
    local work="$TEST_BUILD_DIR/archive"
    rm -rf "$work"
    mkdir -p "$work/a" "$work/b"

    cp "$BUILD_DIR/k_rt.o" "$work/a/k_rt.o"
    cp "$BUILD_DIR/k_rt.o" "$work/b/k_rt.o"
    touch -d @1 "$work/a/k_rt.o"
    touch -d @1000000000 "$work/b/k_rt.o"
    (cd "$work/a" && ar rcD libk_rt.a k_rt.o) && (cd "$work/b" && ar rcD libk_rt.a k_rt.o) || {
        fail "$name" "ar rcD failed"
        return
    }

    if ! cmp -s "$work/a/libk_rt.a" "$work/b/libk_rt.a"; then
        fail "$name" "archives built from different mtimes differ"
        return
    fi
    if ! cmp -s "$work/a/libk_rt.a" "$BUILD_DIR/libk_rt.a"; then
        fail "$name" "Makefile's libk_rt.a differs from a fresh ar rcD build"
        return
    fi
    pass "$name"
}

test_linux_e2e
test_linux_rt_api
test_cmdline_parser
test_msabi_harness
test_msabi_shim_e2e
test_win_imports
test_deterministic_archive

echo "Summary: $PASS_COUNT passed, $FAIL_COUNT failed"
if [ "$FAIL_COUNT" -ne 0 ]; then
    exit 1
fi
exit 0
