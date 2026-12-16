use super::{emit, emit_for_target};
use crate::parser::parse;
use crate::target::Target;

#[test]
fn emits_from_ir_for_arithmetic_and_return() {
    let program = parse("int main() { let answer = 40 + 2; return answer; }").unwrap();
    let assembly = emit(&program).unwrap();
    assert!(assembly.contains("push 42"));
    assert!(assembly.contains("mov QWORD PTR [rbp-8], rax"));
}

#[test]
fn emits_ir_control_flow_and_memory() {
    let program =
        parse("int read(int* ptr) { while (true) { ptr[1] = 7; return *ptr; } return 0; }")
            .unwrap();
    let assembly = emit(&program).unwrap();
    assert!(assembly.contains("imul rax, 8"));
    assert!(assembly.contains("mov QWORD PTR [rdi], rax"));
    assert!(assembly.contains("jmp .Lblock_"));
}

#[test]
fn emits_string_data_and_byte_pointer_indexing() {
    let program = parse("char* text() { return \"hi\"; }").unwrap();
    let assembly = emit(&program).unwrap();
    assert!(assembly.contains(".section .rodata"));
    assert!(assembly.contains(".byte 104, 105, 0"));
    assert!(assembly.contains("lea rax, .Lstring_"));
}

#[test]
fn emits_linux_start_wrapper_for_main() {
    let program = parse("int main() { return 0; }").unwrap();
    let assembly = emit(&program).unwrap();
    assert!(assembly.contains(".globl _start"));
    assert!(assembly.contains("call main"));
    assert!(assembly.contains("mov rax, 60"));
}

#[test]
fn emits_kernel_interrupt_intrinsics_only_for_krumpyos() {
    let program = parse("void main() { cli(); sti(); pause(); hlt(); }").unwrap();
    let assembly = emit_for_target(&program, Target::X86_64KrumpyOs).unwrap();
    assert!(assembly.contains("  cli\n"));
    assert!(assembly.contains("  sti\n"));
    assert!(assembly.contains("  pause\n"));
    assert!(assembly.contains("  hlt\n"));

    let error = emit_for_target(&program, Target::X86_64SystemV).unwrap_err();
    assert!(error
        .to_string()
        .contains("privileged interrupt intrinsics"));
}

#[test]
fn scales_char_pointers_by_one() {
    let program = parse("char read(char* ptr) { return ptr[1]; }").unwrap();
    let assembly = emit(&program).unwrap();
    assert!(assembly.contains("imul rax, 1"));
}

#[test]
fn emits_struct_field_offsets_for_reads_and_writes() {
    let program = parse(
        "struct Token { int kind; int start; } int read(struct Token* token) { token.start = 42; return token.start; }",
    )
    .unwrap();
    let assembly = emit(&program).unwrap();
    assert!(assembly.contains("add rax, 8"));
    assert!(assembly.contains("mov QWORD PTR [rdi], rax"));
}

#[test]
fn emits_fixed_width_local_accesses() {
    let program = parse("u8 read(u8 value) { let copy = value; return copy; }").unwrap();
    let assembly = emit(&program).unwrap();
    assert!(assembly.contains("movzx eax, BYTE PTR [rbp-16]"));
    assert!(assembly.contains("mov BYTE PTR [rbp-8], al"));
}

#[test]
fn emits_fixed_width_pointer_accesses() {
    let program = parse("u16 read(u16* ptr) { return ptr[1]; }").unwrap();
    let assembly = emit(&program).unwrap();
    assert!(assembly.contains("imul rax, 2"));
    assert!(assembly.contains("movzx eax, WORD PTR [rax]"));
}

#[test]
fn reserves_the_complete_size_of_local_structs() {
    let program = parse(
        "struct Token { char kind; int start; int end; } int main() { struct Token token; return 0; }",
    )
    .unwrap();
    let assembly = emit(&program).unwrap();
    assert!(assembly.contains("sub rsp, 24"));
}

#[test]
fn emits_signed_and_unsigned_comparisons_and_operations() {
    let signed_prog = parse("bool cmp(i64 a, i64 b) { return a < b; } i64 div(i64 a, i64 b) { return a / b; } i64 shr(i64 a, i64 b) { return a >> b; }").unwrap();
    let signed_asm = emit(&signed_prog).unwrap();
    assert!(signed_asm.contains("setl al"));
    assert!(signed_asm.contains("idiv rdi"));
    assert!(signed_asm.contains("sar rax, cl"));

    let unsigned_prog = parse("bool cmp(u64 a, u64 b) { return a < b; } u64 div(u64 a, u64 b) { return a / b; } u64 shr(u64 a, u64 b) { return a >> b; }").unwrap();
    let unsigned_asm = emit(&unsigned_prog).unwrap();
    assert!(unsigned_asm.contains("setb al"));
    assert!(unsigned_asm.contains("xor rdx, rdx"));
    assert!(unsigned_asm.contains("div rdi"));
    assert!(unsigned_asm.contains("shr rax, cl"));
}

#[test]
fn krumpyos_intrinsics_emit_expected_instructions() {
    let program = parse(
        "void write_serial(u16 port, u8 value) { cli(); outb(port, value); sti(); pause(); hlt(); } u8 read_serial(u16 port) { return inb(port); }",
    )
    .unwrap();
    let assembly = emit_for_target(&program, Target::X86_64KrumpyOs).unwrap();
    assert!(assembly.contains("cli"));
    assert!(assembly.contains("out dx, al"));
    assert!(assembly.contains("sti"));
    assert!(assembly.contains("pause"));
    assert!(assembly.contains("hlt"));
    assert!(assembly.contains("in al, dx"));
}

#[test]
fn krumpyos_intrinsics_are_rejected_on_hosted_targets() {
    let program = parse("void write_serial(u16 port, u8 value) { outb(port, value); }").unwrap();
    let error = emit_for_target(&program, Target::X86_64SystemV).unwrap_err();
    assert!(error.message.contains("krumpyos"));

    let program = parse("u8 read_serial(u16 port) { return inb(port); }").unwrap();
    let error = emit_for_target(&program, Target::X86_64SystemV).unwrap_err();
    assert!(error.message.contains("krumpyos"));

    let program = parse("void idle() { cli(); }").unwrap();
    let error = emit_for_target(&program, Target::X86_64SystemV).unwrap_err();
    assert!(error.message.contains("krumpyos"));

    let program = parse("void idle() { sti(); }").unwrap();
    let error = emit_for_target(&program, Target::X86_64SystemV).unwrap_err();
    assert!(error.message.contains("krumpyos"));

    let program = parse("void idle() { hlt(); }").unwrap();
    let error = emit_for_target(&program, Target::X86_64SystemV).unwrap_err();
    assert!(error.message.contains("krumpyos"));

    let program = parse("void idle() { pause(); }").unwrap();
    let error = emit_for_target(&program, Target::X86_64SystemV).unwrap_err();
    assert!(error.message.contains("krumpyos"));
}

#[test]
fn emits_no_instructions_for_same_width_pointer_integer_casts() {
    let program = parse("u32* mmio(u64 address) { return (u32*)address; }").unwrap();
    let assembly = emit(&program).unwrap();
    // The value is already a full 64-bit quantity; casting between
    // pointers and 64-bit integers is a pure type-system operation with
    // no runtime cost.
    assert!(!assembly.contains("movzx"));
    assert!(!assembly.contains("movsxd"));
}

#[test]
fn emits_truncation_for_narrowing_casts() {
    let program = parse("u8 truncate(u64 value) { return (u8)value; }").unwrap();
    let assembly = emit(&program).unwrap();
    assert!(assembly.contains("movzx eax, al"));
}

#[test]
fn emits_sign_extension_for_narrowing_i32_casts() {
    let program = parse("i32 truncate(u64 value) { return (i32)value; }").unwrap();
    let assembly = emit(&program).unwrap();
    assert!(assembly.contains("movsxd rax, eax"));
}

#[test]
fn marks_volatile_dereference_loads_and_stores_in_assembly() {
    let program = parse(
        "void poke(volatile u16* port) { *port = (u16)1; } u16 peek(volatile u16* port) { return *port; }",
    )
    .unwrap();
    let assembly = emit(&program).unwrap();
    assert!(assembly.contains("; volatile store"));
    assert!(assembly.contains("; volatile load"));
}

#[test]
fn marks_volatile_indexed_loads_and_stores_in_assembly() {
    let program = parse(
        "void write(volatile u16* buffer, int index) { buffer[index] = (u16)1; } u16 read(volatile u16* buffer, int index) { return buffer[index]; }",
    )
    .unwrap();
    let assembly = emit(&program).unwrap();
    assert!(assembly.contains("; volatile store"));
    assert!(assembly.contains("; volatile load"));
}

#[test]
fn does_not_mark_plain_pointer_accesses_as_volatile_in_assembly() {
    let program = parse("u16 read(u16* ptr) { return ptr[1]; }").unwrap();
    let assembly = emit(&program).unwrap();
    assert!(!assembly.contains("volatile"));
}
