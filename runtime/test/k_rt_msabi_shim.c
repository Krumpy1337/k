/*
 * ms_abi shim for running Win64-ABI K objects natively on Linux.
 *
 * Win64-ABI K objects are assembled as ELF with `as --64`, and their `main`
 * symbol is renamed with `objcopy --redefine-sym main=k_main`. This file
 * provides the C `main` entry point and `__attribute__((ms_abi))` wrappers
 * for every k_rt_* runtime function, forwarding to Linux syscalls/POSIX.
 */

#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>

typedef int64_t i64;

extern i64 __attribute__((ms_abi)) k_main(void);

static int g_argc = 0;
static char **g_argv = NULL;

static int g_reserved = 0;

void __attribute__((ms_abi)) k_rt_exit(i64 code) {
    _exit((int)code);
}

i64 __attribute__((ms_abi)) k_rt_write(i64 fd, i64 buf, i64 len) {
    if (len < 0 || (len > 0 && buf == 0)) {
        return -EINVAL;
    }
    if (len == 0) {
        return 0;
    }
    const unsigned char *p = (const unsigned char *)(uintptr_t)buf;
    i64 total = 0;
    while (total < len) {
        ssize_t n = write((int)fd, p + total, (size_t)(len - total));
        if (n < 0) {
            if (errno == EINTR) {
                continue;
            }
            return -errno;
        }
        if (n == 0) {
            break;
        }
        total += (i64)n;
    }
    return total;
}

void __attribute__((ms_abi)) k_rt_panic(i64 msg_ptr, i64 msg_len) {
    if (msg_ptr != 0 && msg_len > 0) {
        (void)k_rt_write(2, msg_ptr, msg_len);
    }
    k_rt_exit(101);
}

i64 __attribute__((ms_abi)) k_rt_reserve(i64 bytes) {
    if (g_reserved) {
        static const char msg[] = "k_rt: k_rt_reserve called more than once\n";
        k_rt_panic((i64)(uintptr_t)msg, (i64)(sizeof(msg) - 1));
    }
    if (bytes <= 0) {
        static const char msg[] = "k_rt: k_rt_reserve size must be positive\n";
        k_rt_panic((i64)(uintptr_t)msg, (i64)(sizeof(msg) - 1));
    }
    void *ptr = mmap(NULL, (size_t)bytes, PROT_READ | PROT_WRITE,
                     MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (ptr == MAP_FAILED) {
        static const char msg[] = "k_rt: k_rt_reserve mmap failed\n";
        k_rt_panic((i64)(uintptr_t)msg, (i64)(sizeof(msg) - 1));
    }
    g_reserved = 1;
    return (i64)(uintptr_t)ptr;
}

i64 __attribute__((ms_abi)) k_rt_argc(void) {
    return (i64)g_argc;
}

i64 __attribute__((ms_abi)) k_rt_argv(i64 index, i64 buf, i64 cap) {
    if (index < 0 || index >= (i64)g_argc || cap < 0 || g_argv == NULL) {
        return -1;
    }
    const char *s = g_argv[index];
    if (s == NULL) {
        return -1;
    }
    size_t len = strlen(s);
    if ((i64)len > cap) {
        return -1;
    }
    if (len > 0) {
        if (buf == 0) {
            return -1;
        }
        memcpy((void *)(uintptr_t)buf, s, len);
    }
    return (i64)len;
}

static i64 copy_path_cstr(i64 path_ptr, i64 path_len, char *dst, size_t dst_cap) {
    if (path_ptr == 0 || path_len <= 0) {
        return -EINVAL;
    }
    if ((size_t)path_len >= dst_cap) {
        return -ENAMETOOLONG;
    }
    const char *src = (const char *)(uintptr_t)path_ptr;
    for (i64 i = 0; i < path_len; i++) {
        if (src[i] == '\0') {
            return -EINVAL;
        }
        dst[i] = src[i];
    }
    dst[path_len] = '\0';
    return 0;
}

i64 __attribute__((ms_abi)) k_rt_read_file(i64 path_ptr, i64 path_len, i64 buf, i64 cap) {
    if (cap < 0 || (cap > 0 && buf == 0)) {
        return -EINVAL;
    }
    char path[4096];
    i64 rc = copy_path_cstr(path_ptr, path_len, path, sizeof(path));
    if (rc < 0) {
        return rc;
    }

    int fd = open(path, O_RDONLY);
    if (fd < 0) {
        return -errno;
    }

    unsigned char *dst = (unsigned char *)(uintptr_t)buf;
    i64 total = 0;
    while (total < cap) {
        ssize_t n = read(fd, dst + total, (size_t)(cap - total));
        if (n < 0) {
            if (errno == EINTR) {
                continue;
            }
            int err = errno;
            close(fd);
            return -err;
        }
        if (n == 0) {
            close(fd);
            return total;
        }
        total += (i64)n;
    }

    unsigned char probe = 0;
    for (;;) {
        ssize_t n = read(fd, &probe, 1);
        if (n < 0) {
            if (errno == EINTR) {
                continue;
            }
            int err = errno;
            close(fd);
            return -err;
        }
        close(fd);
        if (n > 0) {
            return -EFBIG;
        }
        return total;
    }
}

i64 __attribute__((ms_abi)) k_rt_write_file(i64 path_ptr, i64 path_len, i64 buf, i64 len) {
    if (len < 0 || (len > 0 && buf == 0)) {
        return -EINVAL;
    }
    char path[4096];
    i64 rc = copy_path_cstr(path_ptr, path_len, path, sizeof(path));
    if (rc < 0) {
        return rc;
    }

    int fd = open(path, O_WRONLY | O_CREAT | O_TRUNC, 0644);
    if (fd < 0) {
        return -errno;
    }

    const unsigned char *src = (const unsigned char *)(uintptr_t)buf;
    i64 total = 0;
    while (total < len) {
        ssize_t n = write(fd, src + total, (size_t)(len - total));
        if (n < 0) {
            if (errno == EINTR) {
                continue;
            }
            int err = errno;
            close(fd);
            return -err;
        }
        if (n == 0) {
            close(fd);
            return -EIO;
        }
        total += (i64)n;
    }

    if (close(fd) < 0) {
        return -errno;
    }
    return 0;
}

int main(int argc, char **argv) {
    g_argc = argc;
    g_argv = argv;
    i64 rc = k_main();
    return (int)rc;
}
