.intel_syntax noprefix

/*
 * Linux end-to-end smoke test:
 * Calls k_rt_write(1, msg, len) and returns 3.
 * Linked with `ld --build-id=none` against runtime/build/libk_rt.a.
 */

.section .rodata
hello_msg:
    .ascii "hello from k_rt\n"
.equ hello_msg_len, . - hello_msg

.section .text
.globl main
.type main, @function
main:
    push rbp
    mov rbp, rsp

    mov rdi, 1
    lea rsi, [rip + hello_msg]
    mov rdx, hello_msg_len
    call k_rt_write

    mov rax, 3
    mov rsp, rbp
    pop rbp
    ret
.size main, . - main

.section .note.GNU-stack,"",@progbits
