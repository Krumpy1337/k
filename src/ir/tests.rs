use super::{lower, Instruction, IrType};
use crate::parser::{parse, BinaryOperator};

#[test]
fn lowers_expressions_to_explicit_instructions() {
    let program = parse("int main() { let value = 2 + 3; return value; }").unwrap();
    let ir = lower(&program).unwrap();
    let instructions = &ir.function("main").unwrap().blocks[0].instructions;
    assert!(instructions
        .iter()
        .any(|instruction| matches!(instruction, Instruction::Constant(5))));
    assert_eq!(ir.function("main").unwrap().locals[0].ty, IrType::Int);
}

#[test]
fn folds_ir_constants_after_lowering() {
    let program = parse("int main() { return 2 + 3 * 4; }").unwrap();
    let ir = lower(&program).unwrap();
    let instructions = &ir.function("main").unwrap().blocks[0].instructions;
    assert!(instructions
        .iter()
        .any(|instruction| matches!(instruction, Instruction::Constant(14))));
    assert!(!instructions.iter().any(|instruction| matches!(
        instruction,
        Instruction::Binary {
            operator: BinaryOperator::Multiply,
            ..
        }
    )));
}

#[test]
fn krumpyos_intrinsics_lower_without_stack_pops() {
    let program = parse("void idle() { cli(); sti(); hlt(); pause(); }").unwrap();
    let ir = lower(&program).unwrap();
    let instructions = &ir.function("idle").unwrap().blocks[0].instructions;
    assert_eq!(
        instructions,
        &[
            Instruction::Cli,
            Instruction::Sti,
            Instruction::Hlt,
            Instruction::Pause,
            Instruction::Return { has_value: false }
        ]
    );
}

#[test]
fn terminates_nested_loop_continuation_at_function_end() {
    let program = parse(
        "void fill(u64* pages) { let outer = 0; while (outer < 4) { let inner = 0; while (inner < 512) { pages[inner] = (u64)0; inner = inner + 1; } outer = outer + 1; } }",
    )
    .unwrap();
    let ir = lower(&program).unwrap();
    let function = ir.function("fill").unwrap();
    assert!(function.blocks.iter().all(|block| {
        matches!(
            block.instructions.last(),
            Some(
                Instruction::Return { .. } | Instruction::Jump { .. } | Instruction::Branch { .. }
            )
        )
    }));
}

#[test]
fn marks_volatile_pointer_dereference_and_store_instructions() {
    let program = parse(
        "void poke(volatile u16* port) { *port = (u16)1; } u16 peek(volatile u16* port) { return *port; }",
    )
    .unwrap();
    let ir = lower(&program).unwrap();
    let poke = &ir.function("poke").unwrap().blocks[0].instructions;
    assert!(poke
        .iter()
        .any(|instruction| matches!(instruction, Instruction::Store { volatile: true, .. })));
    let peek = &ir.function("peek").unwrap().blocks[0].instructions;
    assert!(peek
        .iter()
        .any(|instruction| matches!(instruction, Instruction::Unary { volatile: true, .. })));
}

#[test]
fn marks_volatile_indexed_load_and_store_instructions() {
    let program = parse(
        "void write(volatile u16* buffer, int index) { buffer[index] = (u16)1; } u16 read(volatile u16* buffer, int index) { return buffer[index]; }",
    )
    .unwrap();
    let ir = lower(&program).unwrap();
    let write = &ir.function("write").unwrap().blocks[0].instructions;
    assert!(write
        .iter()
        .any(|instruction| matches!(instruction, Instruction::Store { volatile: true, .. })));
    let read = &ir.function("read").unwrap().blocks[0].instructions;
    assert!(read
        .iter()
        .any(|instruction| matches!(instruction, Instruction::Load { volatile: true, .. })));
}

#[test]
fn does_not_mark_plain_pointer_accesses_as_volatile() {
    let program = parse("void write(u16* buffer, int index) { buffer[index] = (u16)1; }").unwrap();
    let ir = lower(&program).unwrap();
    let write = &ir.function("write").unwrap().blocks[0].instructions;
    assert!(write.iter().any(|instruction| matches!(
        instruction,
        Instruction::Store {
            volatile: false,
            ..
        }
    )));
    assert!(!write
        .iter()
        .any(|instruction| matches!(instruction, Instruction::Store { volatile: true, .. })));
}

#[test]
fn records_ordered_struct_field_offsets_with_natural_alignment_and_padding() {
    let program = parse(
        "struct Token { char kind; int start; int end; } int read(struct Token* token) { return token.start; }",
    )
    .unwrap();
    let ir = lower(&program).unwrap();
    let layout = &ir.structs["Token"];
    assert_eq!(layout.align, 8);
    assert_eq!(layout.size, 24);
    assert_eq!(layout.fields["kind"].offset, 0);
    assert_eq!(layout.fields["start"].offset, 8);
    assert_eq!(layout.fields["end"].offset, 16);
}

#[test]
fn records_fixed_width_struct_field_sizes_and_padding() {
    let program = parse(
        "struct Header { u8 kind; u16 length; u32 checksum; u64 address; } int main() { return 0; }",
    )
    .unwrap();
    let ir = lower(&program).unwrap();
    let layout = &ir.structs["Header"];
    assert_eq!(layout.align, 8);
    assert_eq!(layout.size, 16);
    assert_eq!(layout.fields["kind"].offset, 0);
    assert_eq!(layout.fields["length"].offset, 2);
    assert_eq!(layout.fields["checksum"].offset, 4);
    assert_eq!(layout.fields["address"].offset, 8);
}

#[test]
fn validates_ir_structure_and_control_flow() {
    let program =
        parse("int main() { let x = 1; if (x > 0) { return 42; } else { return 0; } }").unwrap();
    let ir = lower(&program).unwrap();
    assert!(super::validate(&ir).is_ok());
}

#[test]
fn folds_signed_and_unsigned_operations_appropriately() {
    assert_eq!(
        super::optimize::constant_binary(BinaryOperator::Divide, &IrType::Int, -10, 2),
        Some(-5)
    );
    assert_eq!(
        super::optimize::constant_binary(BinaryOperator::Divide, &IrType::U64, -10, 2),
        Some(((-10i64 as u64) / 2) as i64)
    );
    assert_eq!(
        super::optimize::constant_binary(BinaryOperator::Less, &IrType::Int, -1, 1),
        Some(1)
    );
    assert_eq!(
        super::optimize::constant_binary(BinaryOperator::Less, &IrType::U64, -1, 1),
        Some(0)
    );
}

/// The function body and the innermost operand around the negations.
const ENCLOSING_LEVELS: usize = 2;

fn returning_nested_negations(depth: usize) -> crate::parser::Program {
    use crate::lexer::Span;
    use crate::parser::{Block, Expression, Function, Program, Statement, Type, UnaryOperator};
    let span = Span::new(0, 0);
    let mut value = Expression::Integer {
        value: "1".into(),
        span,
    };
    for _ in 0..depth {
        value = Expression::Unary {
            operator: UnaryOperator::Negate,
            operand: Box::new(value),
            span,
        };
    }
    let body = Block {
        statements: vec![Statement::Return {
            value: Some(value),
            span,
        }],
        span,
    };
    Program {
        structs: Vec::new(),
        extern_functions: Vec::new(),
        functions: vec![Function {
            return_type: Type::Int,
            name: "main".into(),
            parameters: Vec::new(),
            body,
            span,
        }],
        span,
    }
}

#[test]
fn lowers_programs_nested_up_to_the_depth_limit() {
    // The body block is level 1 and the returned expression starts at level 2.
    let program = returning_nested_negations(super::MAX_NESTING_DEPTH - ENCLOSING_LEVELS);
    assert!(lower(&program).is_ok());
}

#[test]
fn rejects_programs_nested_past_the_depth_limit() {
    let program = returning_nested_negations(super::MAX_NESTING_DEPTH - ENCLOSING_LEVELS + 1);
    let errors = lower(&program).unwrap_err();
    assert_eq!(errors.len(), 1);
    assert_eq!(
        errors[0].message,
        format!(
            "nesting depth exceeds the limit of {}",
            super::MAX_NESTING_DEPTH
        )
    );
}
