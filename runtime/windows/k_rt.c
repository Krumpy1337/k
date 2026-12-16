/*
 * Freestanding Windows x86-64 runtime for the K compiler.
 * Built with:
 *   x86_64-w64-mingw32-gcc -ffreestanding -fno-builtin -nostdlib \
 *       -mno-stack-arg-probe -Wframe-larger-than=2048 -Werror -O2
 *
 * Imports only kernel32.dll symbols. All runtime buffers live in a
 * VirtualAlloc arena so no stack frame approaches the 4 KiB guard page.
 */

#include <stddef.h>
#include <stdint.h>

typedef int64_t i64;

/*
 * Pure MSVC command-line parser. Compiled on both Windows (into k_rt_win.o)
 * and Linux (for host unit tests).
 *
 * Parses `cmd` according to MSVC argv rules:
 *   - Arguments are separated by ASCII spaces (' ') or tabs ('\t') outside quotes.
 *   - Double quotes toggle quoted mode; consecutive `""` inside quotes emits a
 *     literal '"' (MSVC 2008+ rule).
 *   - 2n backslashes followed by '"' emits n backslashes and treats '"' as a
 *     delimiter/toggle.
 *   - 2n+1 backslashes followed by '"' emits n backslashes and a literal '"'.
 *   - Backslashes not followed by '"' are emitted literally.
 *   - Empty quoted arguments (`""`) produce an empty string entry.
 *
 * Writes each argument NUL-terminated into `out`, storing its byte offset in
 * `offsets[i]`. Returns the argument count (>= 0) on success, or -1 if `out`
 * or `offsets` is too small or invalid.
 */
i64 k_rt_parse_cmdline(const char *cmd, char *out, i64 cap, i64 *offsets, i64 max_args) {
    if (cmd == NULL) {
        return 0;
    }
    if (cap < 0 || max_args < 0) {
        return -1;
    }
    if ((cap > 0 && out == NULL) || (max_args > 0 && offsets == NULL)) {
        return -1;
    }

    const char *p = cmd;
    i64 argc = 0;
    i64 out_pos = 0;

    for (;;) {
        while (*p == ' ' || *p == '\t') {
            p++;
        }
        if (*p == '\0') {
            break;
        }

        if (argc >= max_args) {
            return -1;
        }
        offsets[argc] = out_pos;
        argc++;

        int in_quote = 0;
        while (*p != '\0') {
            if (!in_quote && (*p == ' ' || *p == '\t')) {
                break;
            }

            i64 bs = 0;
            while (*p == '\\') {
                bs++;
                p++;
            }

            if (*p == '"') {
                i64 emit_bs = bs / 2;
                if (out_pos + emit_bs > cap) {
                    return -1;
                }
                for (i64 k = 0; k < emit_bs; k++) {
                    out[out_pos++] = '\\';
                }

                if ((bs & 1) != 0) {
                    if (out_pos >= cap) {
                        return -1;
                    }
                    out[out_pos++] = '"';
                    p++;
                } else {
                    p++;
                    if (in_quote && *p == '"') {
                        if (out_pos >= cap) {
                            return -1;
                        }
                        out[out_pos++] = '"';
                        p++;
                    } else {
                        in_quote = !in_quote;
                    }
                }
            } else {
                if (bs > 0) {
                    if (out_pos + bs > cap) {
                        return -1;
                    }
                    for (i64 k = 0; k < bs; k++) {
                        out[out_pos++] = '\\';
                    }
                } else {
                    if (out_pos >= cap) {
                        return -1;
                    }
                    out[out_pos++] = *p++;
                }
            }
        }

        if (out_pos >= cap) {
            return -1;
        }
        out[out_pos++] = '\0';
    }

    return argc;
}

#ifdef _WIN32

#define K_RT_DLLIMPORT __declspec(dllimport)

K_RT_DLLIMPORT const char *GetCommandLineA(void);
K_RT_DLLIMPORT void *GetStdHandle(uint32_t nStdHandle);
K_RT_DLLIMPORT int32_t WriteFile(
    void *hFile,
    const void *lpBuffer,
    uint32_t nNumberOfBytesToWrite,
    uint32_t *lpNumberOfBytesWritten,
    void *lpOverlapped);
K_RT_DLLIMPORT int32_t ReadFile(
    void *hFile,
    void *lpBuffer,
    uint32_t nNumberOfBytesToRead,
    uint32_t *lpNumberOfBytesRead,
    void *lpOverlapped);
K_RT_DLLIMPORT void *CreateFileA(
    const char *lpFileName,
    uint32_t dwDesiredAccess,
    uint32_t dwShareMode,
    void *lpSecurityAttributes,
    uint32_t dwCreationDisposition,
    uint32_t dwFlagsAndAttributes,
    void *hTemplateFile);
K_RT_DLLIMPORT int32_t GetFileSizeEx(void *hFile, int64_t *lpFileSize);
K_RT_DLLIMPORT int32_t CloseHandle(void *hObject);
K_RT_DLLIMPORT void *VirtualAlloc(
    void *lpAddress,
    size_t dwSize,
    uint32_t flAllocationType,
    uint32_t flProtect);
K_RT_DLLIMPORT void ExitProcess(uint32_t uExitCode);

extern i64 main(void);

#define K_STD_OUTPUT_HANDLE    ((uint32_t)-11)
#define K_STD_ERROR_HANDLE     ((uint32_t)-12)
#define K_INVALID_HANDLE_VALUE ((void *)(intptr_t)-1)

#define K_GENERIC_READ         0x80000000U
#define K_GENERIC_WRITE        0x40000000U
#define K_FILE_SHARE_READ      0x00000001U
#define K_CREATE_ALWAYS        2U
#define K_OPEN_EXISTING        3U
#define K_FILE_ATTRIBUTE_NORMAL 0x00000080U

#define K_MEM_COMMIT           0x00001000U
#define K_MEM_RESERVE          0x00002000U
#define K_PAGE_READWRITE       0x04U

#define K_MAX_IO_CHUNK         0x7fffffffU

#define K_RT_CMD_BUF_CAP       65536
#define K_RT_MAX_ARGS          4096
#define K_RT_PATH_BUF_CAP      32768
#define K_RT_INTERNAL_ARENA_SIZE \
    ((size_t)(K_RT_CMD_BUF_CAP + (K_RT_MAX_ARGS * (i64)sizeof(i64)) + K_RT_PATH_BUF_CAP))

static char *g_argv_buf = NULL;
static i64 *g_argv_offsets = NULL;
static char *g_path_buf = NULL;
static i64 g_argc = 0;

static int g_user_reserved = 0;

/* Freestanding memory primitives required by GCC codegen. */
__attribute__((optimize("no-tree-loop-distribute-patterns")))
void *memcpy(void *dst, const void *src, size_t n) {
    unsigned char *d = (unsigned char *)dst;
    const unsigned char *s = (const unsigned char *)src;
    for (size_t i = 0; i < n; i++) {
        d[i] = s[i];
    }
    return dst;
}

__attribute__((optimize("no-tree-loop-distribute-patterns")))
void *memset(void *dst, int val, size_t n) {
    unsigned char *d = (unsigned char *)dst;
    unsigned char c = (unsigned char)val;
    for (size_t i = 0; i < n; i++) {
        d[i] = c;
    }
    return dst;
}

__attribute__((optimize("no-tree-loop-distribute-patterns")))
void *memmove(void *dst, const void *src, size_t n) {
    unsigned char *d = (unsigned char *)dst;
    const unsigned char *s = (const unsigned char *)src;
    if (d == s || n == 0) {
        return dst;
    }
    if (d < s) {
        for (size_t i = 0; i < n; i++) {
            d[i] = s[i];
        }
    } else {
        for (size_t i = n; i > 0; i--) {
            d[i - 1] = s[i - 1];
        }
    }
    return dst;
}

void k_rt_exit(i64 code) {
    ExitProcess((uint32_t)code);
    for (;;) {
    }
}

i64 k_rt_write(i64 fd, i64 buf, i64 len) {
    if (len < 0 || (len > 0 && buf == 0)) {
        return -22;
    }
    uint32_t std_id;
    if (fd == 1) {
        std_id = K_STD_OUTPUT_HANDLE;
    } else if (fd == 2) {
        std_id = K_STD_ERROR_HANDLE;
    } else {
        return -9;
    }

    void *h = GetStdHandle(std_id);
    if (h == NULL || h == K_INVALID_HANDLE_VALUE) {
        return -9;
    }
    if (len == 0) {
        return 0;
    }

    const unsigned char *p = (const unsigned char *)(uintptr_t)buf;
    i64 total = 0;
    while (total < len) {
        i64 rem = len - total;
        uint32_t chunk = (rem > (i64)K_MAX_IO_CHUNK) ? K_MAX_IO_CHUNK : (uint32_t)rem;
        uint32_t wrote = 0;
        if (!WriteFile(h, p + total, chunk, &wrote, NULL) || wrote == 0) {
            return -5;
        }
        total += (i64)wrote;
    }
    return total;
}

void k_rt_panic(i64 msg_ptr, i64 msg_len) {
    if (msg_ptr != 0 && msg_len > 0) {
        (void)k_rt_write(2, msg_ptr, msg_len);
    }
    k_rt_exit(101);
}

static void k_rt_panic_lit(const char *msg, i64 len) {
    k_rt_panic((i64)(uintptr_t)msg, len);
}

i64 k_rt_reserve(i64 bytes) {
    if (g_user_reserved) {
        static const char msg[] = "k_rt: k_rt_reserve called more than once\n";
        k_rt_panic_lit(msg, (i64)(sizeof(msg) - 1));
    }
    if (bytes <= 0) {
        static const char msg[] = "k_rt: k_rt_reserve size must be positive\n";
        k_rt_panic_lit(msg, (i64)(sizeof(msg) - 1));
    }
    void *ptr = VirtualAlloc(NULL, (size_t)bytes, K_MEM_COMMIT | K_MEM_RESERVE, K_PAGE_READWRITE);
    if (ptr == NULL) {
        static const char msg[] = "k_rt: k_rt_reserve VirtualAlloc failed\n";
        k_rt_panic_lit(msg, (i64)(sizeof(msg) - 1));
    }
    g_user_reserved = 1;
    return (i64)(uintptr_t)ptr;
}

i64 k_rt_argc(void) {
    return g_argc;
}

i64 k_rt_argv(i64 index, i64 buf, i64 cap) {
    if (index < 0 || index >= g_argc || cap < 0 || g_argv_buf == NULL || g_argv_offsets == NULL) {
        return -1;
    }
    const char *src = g_argv_buf + g_argv_offsets[index];
    i64 len = 0;
    while (src[len] != '\0') {
        len++;
    }
    if (len > cap) {
        return -1;
    }
    if (len > 0) {
        if (buf == 0) {
            return -1;
        }
        memcpy((void *)(uintptr_t)buf, src, (size_t)len);
    }
    return len;
}

static i64 k_rt_copy_path(i64 path_ptr, i64 path_len) {
    if (g_path_buf == NULL) {
        return -12;
    }
    if (path_ptr == 0 || path_len <= 0) {
        return -22;
    }
    if (path_len >= K_RT_PATH_BUF_CAP) {
        return -36;
    }
    const char *src = (const char *)(uintptr_t)path_ptr;
    for (i64 i = 0; i < path_len; i++) {
        if (src[i] == '\0') {
            return -22;
        }
        g_path_buf[i] = src[i];
    }
    g_path_buf[path_len] = '\0';
    return 0;
}

i64 k_rt_read_file(i64 path_ptr, i64 path_len, i64 buf, i64 cap) {
    if (cap < 0 || (cap > 0 && buf == 0)) {
        return -22;
    }
    i64 rc = k_rt_copy_path(path_ptr, path_len);
    if (rc < 0) {
        return rc;
    }

    void *h = CreateFileA(
        g_path_buf,
        K_GENERIC_READ,
        K_FILE_SHARE_READ,
        NULL,
        K_OPEN_EXISTING,
        K_FILE_ATTRIBUTE_NORMAL,
        NULL);
    if (h == K_INVALID_HANDLE_VALUE) {
        return -2;
    }

    int64_t file_size = 0;
    if (!GetFileSizeEx(h, &file_size) || file_size < 0) {
        CloseHandle(h);
        return -5;
    }
    if (file_size > cap) {
        CloseHandle(h);
        return -27;
    }

    unsigned char *dst = (unsigned char *)(uintptr_t)buf;
    i64 total = 0;
    while (total < file_size) {
        i64 rem = file_size - total;
        uint32_t chunk = (rem > (i64)K_MAX_IO_CHUNK) ? K_MAX_IO_CHUNK : (uint32_t)rem;
        uint32_t got = 0;
        if (!ReadFile(h, dst + total, chunk, &got, NULL)) {
            CloseHandle(h);
            return -5;
        }
        if (got == 0) {
            break;
        }
        total += (i64)got;
    }

    CloseHandle(h);
    return total;
}

i64 k_rt_write_file(i64 path_ptr, i64 path_len, i64 buf, i64 len) {
    if (len < 0 || (len > 0 && buf == 0)) {
        return -22;
    }
    i64 rc = k_rt_copy_path(path_ptr, path_len);
    if (rc < 0) {
        return rc;
    }

    void *h = CreateFileA(
        g_path_buf,
        K_GENERIC_WRITE,
        0,
        NULL,
        K_CREATE_ALWAYS,
        K_FILE_ATTRIBUTE_NORMAL,
        NULL);
    if (h == K_INVALID_HANDLE_VALUE) {
        return -5;
    }

    const unsigned char *src = (const unsigned char *)(uintptr_t)buf;
    i64 total = 0;
    while (total < len) {
        i64 rem = len - total;
        uint32_t chunk = (rem > (i64)K_MAX_IO_CHUNK) ? K_MAX_IO_CHUNK : (uint32_t)rem;
        uint32_t wrote = 0;
        if (!WriteFile(h, src + total, chunk, &wrote, NULL) || wrote == 0) {
            CloseHandle(h);
            return -5;
        }
        total += (i64)wrote;
    }

    if (!CloseHandle(h)) {
        return -5;
    }
    return 0;
}

void k_rt_entry(void) {
    unsigned char *arena = (unsigned char *)VirtualAlloc(
        NULL,
        K_RT_INTERNAL_ARENA_SIZE,
        K_MEM_COMMIT | K_MEM_RESERVE,
        K_PAGE_READWRITE);
    if (arena == NULL) {
        static const char msg[] = "k_rt: startup VirtualAlloc failed\n";
        k_rt_panic_lit(msg, (i64)(sizeof(msg) - 1));
    }

    g_argv_buf = (char *)arena;
    g_argv_offsets = (i64 *)(arena + K_RT_CMD_BUF_CAP);
    g_path_buf = (char *)(arena + K_RT_CMD_BUF_CAP + (K_RT_MAX_ARGS * (i64)sizeof(i64)));

    const char *cmd = GetCommandLineA();
    i64 argc = k_rt_parse_cmdline(cmd, g_argv_buf, K_RT_CMD_BUF_CAP, g_argv_offsets, K_RT_MAX_ARGS);
    if (argc < 0) {
        static const char msg[] = "k_rt: command line too long\n";
        k_rt_panic_lit(msg, (i64)(sizeof(msg) - 1));
    }
    g_argc = argc;

    i64 code = main();
    k_rt_exit(code);
}

#endif /* _WIN32 */
