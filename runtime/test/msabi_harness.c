/*
 * C harness for the Win64 ms_abi test.
 *
 * Provides:
 *   - msabi_callback / msabi_callback_odd: leaf __attribute__((ms_abi))
 *     callbacks that read entry rsp via inline asm, check rsp % 16 == 8 on
 *     entry, and verify all 5 arguments (4 register args + 1 stack arg).
 *   - msabi_sysv_bridge_cb: non-leaf __attribute__((ms_abi)) callback that
 *     calls a SysV helper clobbering rdi/rsi, proving ms_abi preserves them.
 *   - main: invokes run_win64_preserved and asserts rdi, rsi, rbx preservation
 *     and all callback checks.
 */

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

typedef int64_t i64;

#define SENTINEL_RDI 0x1122334455667788ULL
#define SENTINEL_RSI 0x2233445566778899ULL
#define SENTINEL_RBX 0x33445566778899aaULL

extern i64 run_win64_preserved(uint64_t *out_regs);

static volatile int g_call_count = 0;
static volatile uintptr_t g_last_rsp_even = 0;
static volatile uintptr_t g_last_rsp_odd = 0;

/*
 * Pure leaf ms_abi callback (zero prologue, no callee-saved spills) so
 * `movq %rsp, %0` observes the exact entry rsp (must satisfy rsp % 16 == 8).
 */
__attribute__((ms_abi, noinline, optimize("O2", "omit-frame-pointer")))
i64 msabi_callback(i64 a1, i64 a2, i64 a3, i64 a4, i64 a5) {
    uintptr_t sp;
    __asm__ volatile("movq %%rsp, %0" : "=r"(sp));

    g_last_rsp_even = sp;
    g_call_count++;

    if ((sp & 15U) != 8U) {
        return -1;
    }
    if (a1 != 11 || a2 != 22 || a3 != 33 || a4 != 44 || a5 != 55) {
        return -2;
    }
    return a1 + a2 + a3 + a4 + a5;
}

__attribute__((ms_abi, noinline, optimize("O2", "omit-frame-pointer")))
i64 msabi_callback_odd(i64 a1, i64 a2, i64 a3, i64 a4, i64 a5) {
    uintptr_t sp;
    __asm__ volatile("movq %%rsp, %0" : "=r"(sp));

    g_last_rsp_odd = sp;
    g_call_count++;

    if ((sp & 15U) != 8U) {
        return -1;
    }
    if (a1 != 100 || a2 != 200 || a3 != 300 || a4 != 400 || a5 != -500) {
        return -3;
    }
    return a1 + a2 + a3 + a4 + a5;
}

__attribute__((noinline))
static i64 sysv_clobber_helper(i64 a1, i64 a2, i64 a3, i64 a4, i64 a5) {
    /* Deliberately overwrite SysV volatile registers rdi and rsi. */
    i64 sum = a1 + a2 + a3 + a4 + a5;
    __asm__ volatile(
        "movq $0xdeadbeefdeadbeef, %%rdi\n\t"
        "movq $0xcafebabecafebabe, %%rsi\n\t"
        :
        :
        : "rdi", "rsi");
    return sum;
}

__attribute__((ms_abi, noinline))
i64 msabi_sysv_bridge_cb(i64 a1, i64 a2, i64 a3, i64 a4, i64 a5) {
    if (a1 != 10 || a2 != 20 || a3 != 30 || a4 != 40 || a5 != 50) {
        return -10;
    }
    return sysv_clobber_helper(a1, a2, a3, a4, a5);
}

int main(void) {
    uint64_t out_regs[3] = {0, 0, 0};
    i64 rc = run_win64_preserved(out_regs);

    if (rc != 0) {
        fprintf(stderr, "msabi_harness: win64_caller failed with rc=%ld\n", (long)rc);
        return 1;
    }
    if (g_call_count != 2) {
        fprintf(stderr, "msabi_harness: expected 2 callback calls, got %d\n", g_call_count);
        return 1;
    }
    if ((g_last_rsp_even & 15U) != 8U) {
        fprintf(stderr, "msabi_harness: even-depth entry rsp=0x%lx not 8 mod 16\n",
                (unsigned long)g_last_rsp_even);
        return 1;
    }
    if ((g_last_rsp_odd & 15U) != 8U) {
        fprintf(stderr, "msabi_harness: odd-depth entry rsp=0x%lx not 8 mod 16\n",
                (unsigned long)g_last_rsp_odd);
        return 1;
    }
    if (out_regs[0] != SENTINEL_RDI) {
        fprintf(stderr, "msabi_harness: rdi clobbered: got 0x%016lx, expected 0x%016llx\n",
                (unsigned long)out_regs[0], (unsigned long long)SENTINEL_RDI);
        return 1;
    }
    if (out_regs[1] != SENTINEL_RSI) {
        fprintf(stderr, "msabi_harness: rsi clobbered: got 0x%016lx, expected 0x%016llx\n",
                (unsigned long)out_regs[1], (unsigned long long)SENTINEL_RSI);
        return 1;
    }
    if (out_regs[2] != SENTINEL_RBX) {
        fprintf(stderr, "msabi_harness: rbx clobbered: got 0x%016lx, expected 0x%016llx\n",
                (unsigned long)out_regs[2], (unsigned long long)SENTINEL_RBX);
        return 1;
    }

    return 0;
}
