/*
 * Host unit tests for k_rt_parse_cmdline in runtime/windows/k_rt.c.
 * Compiled on Linux with host gcc alongside runtime/windows/k_rt.c.
 */

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef int64_t i64;

extern i64 k_rt_parse_cmdline(
    const char *cmd,
    char *out,
    i64 cap,
    i64 *offsets,
    i64 max_args);

static int g_failures = 0;

static void check_case(const char *name, const char *cmd, const char *const *expected, i64 expected_argc) {
    char out[4096];
    i64 offsets[64];
    memset(out, 0xaa, sizeof(out));
    memset(offsets, 0x55, sizeof(offsets));

    i64 argc = k_rt_parse_cmdline(cmd, out, (i64)sizeof(out), offsets, 64);
    if (argc != expected_argc) {
        fprintf(stderr, "FAIL [%s]: argc=%ld, expected=%ld (cmd=<%s>)\n",
                name, (long)argc, (long)expected_argc, cmd ? cmd : "(null)");
        g_failures++;
        return;
    }

    for (i64 i = 0; i < expected_argc; i++) {
        const char *got = out + offsets[i];
        if (strcmp(got, expected[i]) != 0) {
            fprintf(stderr, "FAIL [%s]: argv[%ld]=<%s>, expected=<%s> (cmd=<%s>)\n",
                    name, (long)i, got, expected[i], cmd);
            g_failures++;
            return;
        }
    }
}

static void test_error_paths(void) {
    char out[16];
    i64 offsets[4];

    /* Buffer too small for output bytes + NUL ("hello" needs 6 bytes). */
    if (k_rt_parse_cmdline("hello", out, 5, offsets, 4) != -1) {
        fprintf(stderr, "FAIL [cap_too_small]: expected -1 when cap=5 for \"hello\"\n");
        g_failures++;
    }
    /* Exact fit (6 bytes) succeeds. */
    if (k_rt_parse_cmdline("hello", out, 6, offsets, 4) != 1 || strcmp(out + offsets[0], "hello") != 0) {
        fprintf(stderr, "FAIL [cap_exact_fit]: expected 1 when cap=6 for \"hello\"\n");
        g_failures++;
    }

    /* Too many arguments for max_args. */
    if (k_rt_parse_cmdline("a b c", out, (i64)sizeof(out), offsets, 2) != -1) {
        fprintf(stderr, "FAIL [max_args_too_small]: expected -1 when max_args=2 for 3 args\n");
        g_failures++;
    }

    /* Negative cap / max_args. */
    if (k_rt_parse_cmdline("a", out, -1, offsets, 4) != -1) {
        fprintf(stderr, "FAIL [negative_cap]: expected -1\n");
        g_failures++;
    }
    if (k_rt_parse_cmdline("a", out, 16, offsets, -1) != -1) {
        fprintf(stderr, "FAIL [negative_max_args]: expected -1\n");
        g_failures++;
    }

    /* NULL command line returns 0 args. */
    if (k_rt_parse_cmdline(NULL, out, 16, offsets, 4) != 0) {
        fprintf(stderr, "FAIL [null_cmd]: expected 0\n");
        g_failures++;
    }

    /* Empty command line with 0 cap/max_args succeeds with 0 args. */
    if (k_rt_parse_cmdline("", NULL, 0, NULL, 0) != 0) {
        fprintf(stderr, "FAIL [empty_zero_cap]: expected 0\n");
        g_failures++;
    }
}

int main(void) {
    /* 1. Plain arguments */
    {
        const char *exp[] = {"k.exe", "foo", "bar", "baz"};
        check_case("plain", "k.exe foo bar baz", exp, 4);
    }

    /* 2. Leading, trailing, and tab whitespace */
    {
        const char *exp[] = {"prog", "one", "two"};
        check_case("whitespace_tabs", "  \t prog \t  one   two \t ", exp, 3);
    }

    /* 3. Empty and whitespace-only command lines */
    check_case("empty_string", "", NULL, 0);
    check_case("whitespace_only", "   \t  \t ", NULL, 0);

    /* 4. Quoted arguments with spaces (Windows paths + spaced args) */
    {
        const char *exp[] = {
            "C:\\Program Files\\k\\k.exe",
            "my input file.k",
            "out dir/a  b.s"
        };
        check_case(
            "quoted_spaced_paths",
            "\"C:\\Program Files\\k\\k.exe\" \"my input file.k\" \"out dir/a  b.s\"",
            exp,
            3);
    }

    /* 5. Empty "" arguments in all positions */
    {
        const char *exp[] = {"", "a", "", "", "b", ""};
        check_case("empty_quoted_args", "\"\" a \"\" \"\" b \"\"", exp, 6);
    }

    /* 6. Embedded \" inside and outside quotes */
    {
        const char *exp[] = {"prog", "a\"b", "c\"d", "say \"hi\""};
        check_case("embedded_escaped_quotes", "prog \"a\\\"b\" c\\\"d \"say \\\"hi\\\"\"", exp, 4);
    }

    /* 7. Backslash runs before quotes (even vs odd counts) */
    {
        const char *exp[] = {
            "prog",
            "a\\",
            "b",
            "a\\\"b",
            "a\\\\b",
            "a\\\\\"b"
        };
        check_case(
            "backslash_runs_before_quotes",
            "prog \"a\\\\\" b \"a\\\\\\\"b\" \"a\\\\\\\\\"b \"a\\\\\\\\\\\"b\"",
            exp,
            6);
    }

    /* 8. Trailing backslashes (unquoted and quoted) */
    {
        const char *exp[] = {"prog", "foo\\", "bar\\\\", "C:\\dir\\", "end\\"};
        check_case(
            "trailing_backslashes",
            "prog foo\\ bar\\\\ \"C:\\dir\\\\\" end\\",
            exp,
            5);
    }

    /* 9. Adjacent quoted and unquoted segments */
    {
        const char *exp[] = {"prog", "foo barbaz", "foobar bazqux", "axb"};
        check_case("adjacent_segments", "prog \"foo bar\"baz foo\"bar baz\"qux \"a\"x\"b\"", exp, 4);
    }

    /* 10. Consecutive double quotes inside quotes (MSVC 2008+ rule) */
    {
        const char *exp[] = {"prog", "\"", "a\"b", "a\"\"b"};
        check_case("doubled_quotes", "prog \"\"\"\" \"a\"\"b\" \"a\"\"\"\"b\"", exp, 4);
    }

    test_error_paths();

    if (g_failures != 0) {
        fprintf(stderr, "cmdline parser tests: %d failure(s)\n", g_failures);
        return 1;
    }
    return 0;
}
