.intel_syntax noprefix

/*
 * Win64-ABI end-to-end test for k_rt_msabi_shim.c.
 * Assembled as ELF with `as --64`, then `objcopy --redefine-sym main=k_main`,
 * then linked against k_rt_msabi_shim.c.
 *
 * Exercises k_rt_reserve, k_rt_argc, k_rt_argv, k_rt_write_file,
 * k_rt_read_file, and k_rt_write under Win64 ABI (rcx, rdx, r8, r9 + 32-byte
 * shadow space).
 */

.section .rodata
file_payload:
    .ascii "win64-shim-ok\n"
.equ file_payload_len, . - file_payload

.section .bss
.align 16
path_buf:
    .skip 256
read_buf:
    .skip 256

.section .text

.globl main
main:
    push rbp
    mov rbp, rsp
    /* 16 bytes locals ([rbp-16..rbp-1]) + 32 bytes shadow space ([rsp..rsp+31]). */
    sub rsp, 48

    mov rcx, 65536
    call k_rt_reserve
    test rax, rax
    jz .Lfail_reserve
    mov byte ptr [rax + 65535], 0x5a
    cmp byte ptr [rax + 65535], 0x5a
    jne .Lfail_reserve

    /* Expect argc == 2 (argv[1] is temp file path) */
    call k_rt_argc
    cmp rax, 2
    jne .Lfail_argc

    /* len = k_rt_argv(1, path_buf, 256) */
    mov rcx, 1
    lea rdx, [rip + path_buf]
    mov r8, 256
    call k_rt_argv
    test rax, rax
    jle .Lfail_argv
    mov [rbp - 8], rax

    /* k_rt_write_file(path_buf, path_len, file_payload, file_payload_len) */
    lea rcx, [rip + path_buf]
    mov rdx, [rbp - 8]
    lea r8, [rip + file_payload]
    mov r9, file_payload_len
    call k_rt_write_file
    test rax, rax
    jne .Lfail_write_file

    /* n = k_rt_read_file(path_buf, path_len, read_buf, 256) */
    lea rcx, [rip + path_buf]
    mov rdx, [rbp - 8]
    lea r8, [rip + read_buf]
    mov r9, 256
    call k_rt_read_file
    cmp rax, file_payload_len
    jne .Lfail_read_file

    /* k_rt_write(1, read_buf, n) */
    mov rcx, 1
    lea rdx, [rip + read_buf]
    mov r8, rax
    call k_rt_write
    cmp rax, file_payload_len
    jne .Lfail_write

    mov rax, 7
    mov rsp, rbp
    pop rbp
    ret

.Lfail_reserve:
    mov rax, 10
    mov rsp, rbp
    pop rbp
    ret
.Lfail_argc:
    mov rax, 11
    mov rsp, rbp
    pop rbp
    ret
.Lfail_argv:
    mov rax, 12
    mov rsp, rbp
    pop rbp
    ret
.Lfail_write_file:
    mov rax, 13
    mov rsp, rbp
    pop rbp
    ret
.Lfail_read_file:
    mov rax, 14
    mov rsp, rbp
    pop rbp
    ret
.Lfail_write:
    mov rax, 15
    mov rsp, rbp
    pop rbp
    ret

.section .note.GNU-stack,"",@progbits
