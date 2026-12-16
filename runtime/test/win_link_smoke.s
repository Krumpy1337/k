.intel_syntax noprefix

/*
 * Minimal Win64 object used to verify that k_rt_win.o links cleanly into a
 * freestanding Win64 PE executable with only -lkernel32 (no CRT).
 */

.section .rdata,"dr"
smoke_msg:
    .ascii "ok\n"
.equ smoke_msg_len, . - smoke_msg

.section .text
.globl main
main:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    mov rcx, 4096
    call k_rt_reserve

    mov rcx, 1
    lea rdx, [rip + smoke_msg]
    mov r8, smoke_msg_len
    call k_rt_write

    xor eax, eax
    mov rsp, rbp
    pop rbp
    ret
