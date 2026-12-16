.intel_syntax noprefix

/*
 * Comprehensive Linux API test linked directly against runtime/build/libk_rt.a.
 * Modes selected via argv[1]:
 *   "normal"         -> tests k_rt_reserve, k_rt_argc, k_rt_argv (valid & errors),
 *                       k_rt_write_file, k_rt_read_file (valid, cap too small, missing),
 *                       k_rt_write(1, ...); argv[2] is a temp file path. Returns 0.
 *   "double-reserve" -> calls k_rt_reserve twice (must panic to stderr and exit 101).
 *   "panic"          -> calls k_rt_panic("boom!\n", 6) (must write stderr and exit 101).
 *   "exit42"         -> calls k_rt_exit(42) (must exit 42).
 */

.section .rodata
file_data:
    .ascii "linux-rt-roundtrip!"
.equ file_data_len, . - file_data

missing_path:
    .ascii "/nonexistent_k_rt_test_path_xyz"
.equ missing_path_len, . - missing_path

panic_msg:
    .ascii "boom!\n"
.equ panic_msg_len, . - panic_msg

.section .bss
.align 16
mode_buf:
    .skip 64
path_buf:
    .skip 256
read_buf:
    .skip 256
small_buf:
    .skip 4

.section .text
.globl main
.type main, @function
main:
    push rbp
    mov rbp, rsp
    push r12
    push r13

    /* Check argc >= 2 */
    call k_rt_argc
    cmp rax, 2
    jl .Lfail_1

    /* Copy argv[1] into mode_buf */
    mov rdi, 1
    lea rsi, [rip + mode_buf]
    mov rdx, 64
    call k_rt_argv
    test rax, rax
    jle .Lfail_2

    /* Dispatch on first byte of mode: 'd'=double-reserve, 'p'=panic, 'e'=exit42, 'n'=normal */
    lea r8, [rip + mode_buf]
    movzx eax, byte ptr [r8]
    cmp al, 'd'
    je .Lmode_double_reserve
    cmp al, 'p'
    je .Lmode_panic
    cmp al, 'e'
    je .Lmode_exit42
    cmp al, 'n'
    jne .Lfail_3

    /* --- Normal mode --- */
    mov rdi, 65536
    call k_rt_reserve
    test rax, rax
    jz .Lfail_13
    mov byte ptr [rax + 65535], 0x5a
    cmp byte ptr [rax + 65535], 0x5a
    jne .Lfail_13

    /* 2. k_rt_argv error checks: negative index, out-of-range index, cap too small */
    mov rdi, -1
    lea rsi, [rip + small_buf]
    mov rdx, 4
    call k_rt_argv
    cmp rax, -1
    jne .Lfail_4

    mov rdi, 99
    lea rsi, [rip + small_buf]
    mov rdx, 4
    call k_rt_argv
    cmp rax, -1
    jne .Lfail_5

    /* argv[1] is "normal" (len 6); cap=4 must return -1 */
    mov rdi, 1
    lea rsi, [rip + small_buf]
    mov rdx, 4
    call k_rt_argv
    cmp rax, -1
    jne .Lfail_6

    /* 3. Read argv[2] (temp file path) */
    mov rdi, 2
    lea rsi, [rip + path_buf]
    mov rdx, 256
    call k_rt_argv
    test rax, rax
    jle .Lfail_7
    mov r12, rax

    /* 4. k_rt_write_file(path, path_len, file_data, file_data_len) == 0 */
    lea rdi, [rip + path_buf]
    mov rsi, r12
    lea rdx, [rip + file_data]
    mov rcx, file_data_len
    call k_rt_write_file
    test rax, rax
    jne .Lfail_8

    /* 5. k_rt_read_file with cap too small (4 < 19) returns negative error */
    lea rdi, [rip + path_buf]
    mov rsi, r12
    lea rdx, [rip + small_buf]
    mov rcx, 4
    call k_rt_read_file
    test rax, rax
    jge .Lfail_9

    /* 6. k_rt_read_file on missing file returns negative error */
    lea rdi, [rip + missing_path]
    mov rsi, missing_path_len
    lea rdx, [rip + read_buf]
    mov rcx, 256
    call k_rt_read_file
    test rax, rax
    jge .Lfail_10

    /* 7. k_rt_read_file exact fit (cap == file_data_len) returns file_data_len */
    lea rdi, [rip + path_buf]
    mov rsi, r12
    lea rdx, [rip + read_buf]
    mov rcx, file_data_len
    call k_rt_read_file
    cmp rax, file_data_len
    jne .Lfail_11
    mov r13, rax

    /* 8. Write read bytes to stdout via k_rt_write */
    mov rdi, 1
    lea rsi, [rip + read_buf]
    mov rdx, r13
    call k_rt_write
    cmp rax, file_data_len
    jne .Lfail_12

    xor eax, eax
    jmp .Ldone

.Lmode_double_reserve:
    mov rdi, 4096
    call k_rt_reserve
    mov rdi, 4096
    call k_rt_reserve
    mov rax, 99
    jmp .Ldone

.Lmode_panic:
    lea rdi, [rip + panic_msg]
    mov rsi, panic_msg_len
    call k_rt_panic
    mov rax, 98
    jmp .Ldone

.Lmode_exit42:
    mov rdi, 42
    call k_rt_exit
    mov rax, 97
    jmp .Ldone

.Lfail_1:  mov rax, 1;  jmp .Ldone
.Lfail_2:  mov rax, 2;  jmp .Ldone
.Lfail_3:  mov rax, 3;  jmp .Ldone
.Lfail_4:  mov rax, 4;  jmp .Ldone
.Lfail_5:  mov rax, 5;  jmp .Ldone
.Lfail_6:  mov rax, 6;  jmp .Ldone
.Lfail_7:  mov rax, 7;  jmp .Ldone
.Lfail_8:  mov rax, 8;  jmp .Ldone
.Lfail_9:  mov rax, 9;  jmp .Ldone
.Lfail_10: mov rax, 10; jmp .Ldone
.Lfail_11: mov rax, 11; jmp .Ldone
.Lfail_12: mov rax, 12; jmp .Ldone
.Lfail_13: mov rax, 13; jmp .Ldone

.Ldone:
    pop r13
    pop r12
    mov rsp, rbp
    pop rbp
    ret
.size main, . - main

.section .note.GNU-stack,"",@progbits
