.intel_syntax noprefix

/*
 * Freestanding Linux x86-64 runtime for the K compiler.
 * SysV AMD64 ABI, raw Linux syscalls only, no libc.
 */

.equ SYS_READ,       0
.equ SYS_WRITE,      1
.equ SYS_CLOSE,      3
.equ SYS_MMAP,       9
.equ SYS_EXIT_GROUP, 231
.equ SYS_OPENAT,     257

.equ AT_FDCWD,       -100
.equ O_RDONLY,       0
.equ O_WRONLY_CREAT_TRUNC, 0x241
.equ FILE_MODE_0644, 0x1a4

.equ PROT_RW,        3
.equ MAP_PRIV_ANON,  0x22

.equ EINTR_NEG,      -4
.equ EIO_NEG,        -5
.equ EINVAL_NEG,     -22
.equ EFBIG_NEG,      -27
.equ ENAMETOOLONG_NEG, -36

.equ PATH_BUF_CAP,   4096

.section .bss
.align 8
k_rt_saved_argc:
    .quad 0
k_rt_saved_argv:
    .quad 0
k_rt_reserved:
    .byte 0
.align 16
k_rt_path_buf:
    .skip PATH_BUF_CAP

.section .rodata
msg_reserve_twice:
    .ascii "k_rt: k_rt_reserve called more than once\n"
.equ msg_reserve_twice_len, . - msg_reserve_twice

msg_reserve_bad:
    .ascii "k_rt: k_rt_reserve size must be positive\n"
.equ msg_reserve_bad_len, . - msg_reserve_bad

msg_reserve_fail:
    .ascii "k_rt: k_rt_reserve mmap failed\n"
.equ msg_reserve_fail_len, . - msg_reserve_fail

.section .text

/* Process entry point: saves argc/argv, aligns stack to 16, calls main. */
.globl _start
.type _start, @function
_start:
    xor rbp, rbp
    mov rax, [rsp]
    mov [rip + k_rt_saved_argc], rax
    lea rax, [rsp + 8]
    mov [rip + k_rt_saved_argv], rax
    and rsp, -16
    call main
    mov rdi, rax
    call k_rt_exit
    ud2
.size _start, . - _start

/* void k_rt_exit(i64 code) */
.globl k_rt_exit
.type k_rt_exit, @function
k_rt_exit:
    mov eax, SYS_EXIT_GROUP
    syscall
    ud2
.size k_rt_exit, . - k_rt_exit

/* i64 k_rt_write(i64 fd, i64 buf, i64 len) */
.globl k_rt_write
.type k_rt_write, @function
k_rt_write:
    test rdx, rdx
    jl .Lwrite_einval
    je .Lwrite_zero
    test rsi, rsi
    je .Lwrite_einval

    push rbx
    push r12
    push r13
    push r14

    mov r12, rdi
    mov r13, rsi
    mov r14, rdx
    xor rbx, rbx

.Lwrite_loop:
    cmp rbx, r14
    jge .Lwrite_done
    mov eax, SYS_WRITE
    mov rdi, r12
    lea rsi, [r13 + rbx]
    mov rdx, r14
    sub rdx, rbx
    syscall
    cmp rax, EINTR_NEG
    je .Lwrite_loop
    test rax, rax
    jl .Lwrite_err
    je .Lwrite_done
    add rbx, rax
    jmp .Lwrite_loop

.Lwrite_done:
    mov rax, rbx
.Lwrite_err:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

.Lwrite_zero:
    xor eax, eax
    ret

.Lwrite_einval:
    mov rax, EINVAL_NEG
    ret
.size k_rt_write, . - k_rt_write

/* void k_rt_panic(i64 msg_ptr, i64 msg_len) */
.globl k_rt_panic
.type k_rt_panic, @function
k_rt_panic:
    sub rsp, 8
    test rdi, rdi
    je .Lpanic_exit
    test rsi, rsi
    jle .Lpanic_exit
    mov rdx, rsi
    mov rsi, rdi
    mov edi, 2
    call k_rt_write
.Lpanic_exit:
    mov edi, 101
    call k_rt_exit
    ud2
.size k_rt_panic, . - k_rt_panic

/* i64 k_rt_reserve(i64 bytes): returns the arena base */
.globl k_rt_reserve
.type k_rt_reserve, @function
k_rt_reserve:
    push rbx
    cmp byte ptr [rip + k_rt_reserved], 0
    jne .Lreserve_twice
    test rdi, rdi
    jle .Lreserve_bad_size

    mov rbx, rdi
    mov eax, SYS_MMAP
    xor edi, edi
    mov rsi, rbx
    mov edx, PROT_RW
    mov r10d, MAP_PRIV_ANON
    mov r8, -1
    xor r9d, r9d
    syscall
    cmp rax, -4095
    jae .Lreserve_mmap_fail

    mov byte ptr [rip + k_rt_reserved], 1
    pop rbx
    ret

.Lreserve_twice:
    lea rdi, [rip + msg_reserve_twice]
    mov esi, msg_reserve_twice_len
    call k_rt_panic
    ud2

.Lreserve_bad_size:
    lea rdi, [rip + msg_reserve_bad]
    mov esi, msg_reserve_bad_len
    call k_rt_panic
    ud2

.Lreserve_mmap_fail:
    lea rdi, [rip + msg_reserve_fail]
    mov esi, msg_reserve_fail_len
    call k_rt_panic
    ud2
.size k_rt_reserve, . - k_rt_reserve

/* i64 k_rt_argc(void) */
.globl k_rt_argc
.type k_rt_argc, @function
k_rt_argc:
    mov rax, [rip + k_rt_saved_argc]
    ret
.size k_rt_argc, . - k_rt_argc

/* i64 k_rt_argv(i64 index, i64 buf, i64 cap) */
.globl k_rt_argv
.type k_rt_argv, @function
k_rt_argv:
    test rdi, rdi
    jl .Largv_err
    cmp rdi, [rip + k_rt_saved_argc]
    jge .Largv_err
    test rdx, rdx
    jl .Largv_err

    mov rax, [rip + k_rt_saved_argv]
    test rax, rax
    je .Largv_err
    mov r8, [rax + rdi * 8]
    test r8, r8
    je .Largv_err

    xor rcx, rcx
.Largv_len_loop:
    cmp byte ptr [r8 + rcx], 0
    je .Largv_len_done
    inc rcx
    jmp .Largv_len_loop

.Largv_len_done:
    cmp rcx, rdx
    jg .Largv_err
    test rcx, rcx
    je .Largv_copy_done
    test rsi, rsi
    je .Largv_err

    xor r9, r9
.Largv_copy_loop:
    mov al, byte ptr [r8 + r9]
    mov byte ptr [rsi + r9], al
    inc r9
    cmp r9, rcx
    jb .Largv_copy_loop

.Largv_copy_done:
    mov rax, rcx
    ret

.Largv_err:
    mov rax, -1
    ret
.size k_rt_argv, . - k_rt_argv

/* Internal helper: copy (rdi=path_ptr, rsi=path_len) into k_rt_path_buf with NUL. */
.type k_rt_copy_path, @function
k_rt_copy_path:
    test rdi, rdi
    je .Lcp_einval
    test rsi, rsi
    jle .Lcp_einval
    cmp rsi, PATH_BUF_CAP
    jge .Lcp_enametoolong

    lea r8, [rip + k_rt_path_buf]
    xor rcx, rcx
.Lcp_loop:
    mov al, byte ptr [rdi + rcx]
    test al, al
    je .Lcp_einval
    mov byte ptr [r8 + rcx], al
    inc rcx
    cmp rcx, rsi
    jb .Lcp_loop

    mov byte ptr [r8 + rcx], 0
    xor eax, eax
    ret

.Lcp_einval:
    mov rax, EINVAL_NEG
    ret

.Lcp_enametoolong:
    mov rax, ENAMETOOLONG_NEG
    ret
.size k_rt_copy_path, . - k_rt_copy_path

/* i64 k_rt_read_file(i64 path_ptr, i64 path_len, i64 buf, i64 cap) */
.globl k_rt_read_file
.type k_rt_read_file, @function
k_rt_read_file:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 16

    test rcx, rcx
    jl .Lrf_einval
    je .Lrf_args_ok
    test rdx, rdx
    je .Lrf_einval

.Lrf_args_ok:
    mov r13, rdx
    mov r14, rcx

    call k_rt_copy_path
    test rax, rax
    jl .Lrf_ret

    mov eax, SYS_OPENAT
    mov rdi, AT_FDCWD
    lea rsi, [rip + k_rt_path_buf]
    xor edx, edx
    xor r10d, r10d
    syscall
    test rax, rax
    jl .Lrf_ret

    mov r12, rax
    xor r15, r15

.Lrf_loop:
    cmp r15, r14
    jge .Lrf_probe
    xor eax, eax
    mov rdi, r12
    lea rsi, [r13 + r15]
    mov rdx, r14
    sub rdx, r15
    syscall
    cmp rax, EINTR_NEG
    je .Lrf_loop
    test rax, rax
    jl .Lrf_err_close
    je .Lrf_eof
    add r15, rax
    jmp .Lrf_loop

.Lrf_probe:
    xor eax, eax
    mov rdi, r12
    mov rsi, rsp
    mov edx, 1
    syscall
    cmp rax, EINTR_NEG
    je .Lrf_probe
    test rax, rax
    jl .Lrf_err_close
    je .Lrf_eof
    mov rax, EFBIG_NEG
    jmp .Lrf_err_close

.Lrf_eof:
    mov rbx, r15
    mov eax, SYS_CLOSE
    mov rdi, r12
    syscall
    mov rax, rbx
    jmp .Lrf_ret

.Lrf_err_close:
    mov rbx, rax
    mov eax, SYS_CLOSE
    mov rdi, r12
    syscall
    mov rax, rbx
    jmp .Lrf_ret

.Lrf_einval:
    mov rax, EINVAL_NEG

.Lrf_ret:
    add rsp, 16
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.size k_rt_read_file, . - k_rt_read_file

/* i64 k_rt_write_file(i64 path_ptr, i64 path_len, i64 buf, i64 len) */
.globl k_rt_write_file
.type k_rt_write_file, @function
k_rt_write_file:
    push rbx
    push r12
    push r13
    push r14
    push r15

    test rcx, rcx
    jl .Lwf_einval
    je .Lwf_args_ok
    test rdx, rdx
    je .Lwf_einval

.Lwf_args_ok:
    mov r13, rdx
    mov r14, rcx

    call k_rt_copy_path
    test rax, rax
    jl .Lwf_ret

    mov eax, SYS_OPENAT
    mov rdi, AT_FDCWD
    lea rsi, [rip + k_rt_path_buf]
    mov edx, O_WRONLY_CREAT_TRUNC
    mov r10d, FILE_MODE_0644
    syscall
    test rax, rax
    jl .Lwf_ret

    mov r12, rax
    xor r15, r15

.Lwf_loop:
    cmp r15, r14
    jge .Lwf_done
    mov eax, SYS_WRITE
    mov rdi, r12
    lea rsi, [r13 + r15]
    mov rdx, r14
    sub rdx, r15
    syscall
    cmp rax, EINTR_NEG
    je .Lwf_loop
    test rax, rax
    jl .Lwf_err_close
    je .Lwf_eio
    add r15, rax
    jmp .Lwf_loop

.Lwf_eio:
    mov rax, EIO_NEG
    jmp .Lwf_err_close

.Lwf_done:
    mov eax, SYS_CLOSE
    mov rdi, r12
    syscall
    test rax, rax
    jl .Lwf_ret
    xor eax, eax
    jmp .Lwf_ret

.Lwf_err_close:
    mov rbx, rax
    mov eax, SYS_CLOSE
    mov rdi, r12
    syscall
    mov rax, rbx
    jmp .Lwf_ret

.Lwf_einval:
    mov rax, EINVAL_NEG

.Lwf_ret:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.size k_rt_write_file, . - k_rt_write_file

.section .note.GNU-stack,"",@progbits
