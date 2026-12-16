.intel_syntax noprefix

/*
 * Hand-written Win64-ABI assembly for the ms_abi harness test.
 * Assembled as ELF with `as --64`.
 *
 * Calls C `__attribute__((ms_abi))` callbacks with 5 arguments (4 register
 * args in rcx, rdx, r8, r9 + 1 stack arg above 32 bytes of shadow space) at
 * both even and odd expression stack depths, without touching Win64
 * callee-saved registers rdi, rsi, rbx.
 */

.section .text

.globl win64_caller
.type win64_caller, @function
win64_caller:
    push rbp
    mov rbp, rsp

    /* Call 1: even stack depth (depth = 0). area = 32 + 8 = 40, pad = 8 -> sub 48. */
    sub rsp, 48
    mov qword ptr [rsp + 32], 55
    mov rcx, 11
    mov rdx, 22
    mov r8, 33
    mov r9, 44
    call msabi_callback
    add rsp, 48
    cmp rax, 165
    jne .Lfail_call1

    /* Call 2: odd stack depth (depth = 1). area = 32 + 8 = 40, pad = 0 -> sub 40. */
    push 0x12345678
    sub rsp, 40
    mov qword ptr [rsp + 32], -500
    mov rcx, 100
    mov rdx, 200
    mov r8, 300
    mov r9, 400
    call msabi_callback_odd
    add rsp, 40
    pop r10
    cmp r10, 0x12345678
    jne .Lfail_stack
    cmp rax, 500
    jne .Lfail_call2

    /* Call 3: non-leaf ms_abi callback that bridges into SysV code. */
    sub rsp, 48
    mov qword ptr [rsp + 32], 50
    mov rcx, 10
    mov rdx, 20
    mov r8, 30
    mov r9, 40
    call msabi_sysv_bridge_cb
    add rsp, 48
    cmp rax, 150
    jne .Lfail_call3

    xor eax, eax
    mov rsp, rbp
    pop rbp
    ret

.Lfail_call1:
    mov rax, 1
    mov rsp, rbp
    pop rbp
    ret

.Lfail_stack:
    mov rax, 2
    mov rsp, rbp
    pop rbp
    ret

.Lfail_call2:
    mov rax, 3
    mov rsp, rbp
    pop rbp
    ret

.Lfail_call3:
    mov rax, 4
    mov rsp, rbp
    pop rbp
    ret
.size win64_caller, . - win64_caller

/*
 * SysV-callable trampoline: i64 run_win64_preserved(uint64_t *out_regs)
 * Loads known sentinels into rdi, rsi, rbx, calls win64_caller with Win64
 * stack alignment + 32-byte shadow space, and captures post-call rdi, rsi, rbx.
 */
.globl run_win64_preserved
.type run_win64_preserved, @function
run_win64_preserved:
    push rbx
    push r12
    sub rsp, 40

    mov r12, rdi
    mov rdi, 0x1122334455667788
    mov rsi, 0x2233445566778899
    mov rbx, 0x33445566778899aa

    call win64_caller

    mov [r12 + 0], rdi
    mov [r12 + 8], rsi
    mov [r12 + 16], rbx

    add rsp, 40
    pop r12
    pop rbx
    ret
.size run_win64_preserved, . - run_win64_preserved

.section .note.GNU-stack,"",@progbits
