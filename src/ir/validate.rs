use super::types::{Instruction, IrFunction, TypedProgram};
pub use crate::parser::MAX_NESTING_DEPTH;
use crate::parser::{Block, Expression, Program, Statement};
use crate::sema::SemanticError;

pub fn validate(program: &TypedProgram) -> Result<(), Vec<String>> {
    let mut errors = Vec::new();
    for (func_name, function) in &program.functions {
        validate_function(func_name, function, &mut errors);
    }
    if errors.is_empty() {
        Ok(())
    } else {
        Err(errors)
    }
}

fn validate_function(func_name: &str, function: &IrFunction, errors: &mut Vec<String>) {
    if function.blocks.is_empty() {
        errors.push(format!("function `{func_name}` has no basic blocks"));
        return;
    }
    if function.blocks[0].id != 0 {
        errors.push(format!("function `{func_name}` entry block must have id 0"));
    }
    for (index, block) in function.blocks.iter().enumerate() {
        if block.id != index {
            errors.push(format!(
                "function `{func_name}` block at index {index} has mismatched id {}",
                block.id
            ));
        }
        if block.instructions.is_empty() {
            errors.push(format!(
                "function `{func_name}` block {} has no instructions",
                block.id
            ));
            continue;
        }
        let last_idx = block.instructions.len() - 1;
        for (inst_idx, instruction) in block.instructions.iter().enumerate() {
            if instruction.is_terminator() && inst_idx < last_idx {
                errors.push(format!(
                    "function `{func_name}` block {} has instructions after terminator at instruction {inst_idx}",
                    block.id
                ));
            }
            validate_instruction(func_name, function, block.id, instruction, errors);
        }
        if !block.instructions[last_idx].is_terminator() {
            errors.push(format!(
                "function `{func_name}` block {} does not end with a terminator",
                block.id
            ));
        }
    }
}

fn validate_instruction(
    func_name: &str,
    function: &IrFunction,
    block: usize,
    instruction: &Instruction,
    errors: &mut Vec<String>,
) {
    let block_count = function.blocks.len();
    match instruction {
        Instruction::Jump { target } if *target >= block_count => errors.push(format!(
            "function `{func_name}` block {block} jumps to invalid target block {target} (total blocks: {block_count})"
        )),
        Instruction::Branch {
            then_block,
            else_block,
        } => {
            if *then_block >= block_count {
                errors.push(format!(
                    "function `{func_name}` block {block} branches to invalid then block {then_block} (total blocks: {block_count})"
                ));
            }
            if *else_block >= block_count {
                errors.push(format!(
                    "function `{func_name}` block {block} branches to invalid else block {else_block} (total blocks: {block_count})"
                ));
            }
        }
        Instruction::LoadLocal { name, .. }
        | Instruction::StoreLocal { name, .. }
        | Instruction::AddressLocal { name, .. }
            if !function.locals.iter().any(|l| l.name == *name) =>
        {
            errors.push(format!(
                "function `{func_name}` references unknown local `{name}`",
            ));
        }
        Instruction::FieldAddress { offset, .. } if *offset < 0 => errors.push(format!(
            "function `{func_name}` has negative field offset {offset}",
        )),
        Instruction::Scale { bytes } if *bytes <= 0 => errors.push(format!(
            "function `{func_name}` has invalid scale factor {bytes}",
        )),
        Instruction::Call { arguments, .. } if *arguments > 6 => errors.push(format!(
            "function `{func_name}` calls function with {arguments} arguments (max 6 supported)",
        )),
        _ => {}
    }
}

enum Nested<'a> {
    Block(&'a Block),
    Expression(&'a Expression),
}

/// Reject a program nested deeper than [`MAX_NESTING_DEPTH`].
pub fn check_nesting_depth(program: &Program) -> Result<(), SemanticError> {
    let mut pending: Vec<(Nested<'_>, usize)> = program
        .functions
        .iter()
        .map(|function| (Nested::Block(&function.body), 1))
        .collect();
    while let Some((node, depth)) = pending.pop() {
        let span = match node {
            Nested::Block(block) => block.span,
            Nested::Expression(expression) => expression.span(),
        };
        if depth > MAX_NESTING_DEPTH {
            return Err(SemanticError {
                span,
                message: format!("nesting depth exceeds the limit of {MAX_NESTING_DEPTH}"),
            });
        }
        let mut push = |child| pending.push((child, depth + 1));
        match node {
            Nested::Block(block) => block
                .statements
                .iter()
                .for_each(|statement| statement_children(statement, &mut push)),
            Nested::Expression(expression) => expression_children(expression, &mut push),
        }
    }
    Ok(())
}

fn statement_children<'a>(statement: &'a Statement, push: &mut impl FnMut(Nested<'a>)) {
    match statement {
        Statement::Declare { .. } => {}
        Statement::Let { value, .. }
        | Statement::Expression {
            expression: value, ..
        } => push(Nested::Expression(value)),
        Statement::Assign { target, value, .. } => {
            push(Nested::Expression(target));
            push(Nested::Expression(value));
        }
        Statement::Return { value, .. } => value
            .iter()
            .for_each(|value| push(Nested::Expression(value))),
        Statement::If {
            condition,
            then_branch,
            else_branch,
            ..
        } => {
            push(Nested::Expression(condition));
            push(Nested::Block(then_branch));
            else_branch
                .iter()
                .for_each(|branch| push(Nested::Block(branch)));
        }
        Statement::While {
            condition, body, ..
        } => {
            push(Nested::Expression(condition));
            push(Nested::Block(body));
        }
        Statement::Block(block) => push(Nested::Block(block)),
    }
}

fn expression_children<'a>(expression: &'a Expression, push: &mut impl FnMut(Nested<'a>)) {
    match expression {
        Expression::Unary { operand, .. } | Expression::Cast { operand, .. } => {
            push(Nested::Expression(operand))
        }
        Expression::Field { base, .. } => push(Nested::Expression(base)),
        Expression::Binary { left, right, .. } => {
            push(Nested::Expression(left));
            push(Nested::Expression(right));
        }
        Expression::Index { base, index, .. } => {
            push(Nested::Expression(base));
            push(Nested::Expression(index));
        }
        Expression::Call {
            callee, arguments, ..
        } => {
            push(Nested::Expression(callee));
            arguments
                .iter()
                .for_each(|argument| push(Nested::Expression(argument)));
        }
        Expression::Integer { .. }
        | Expression::Character { .. }
        | Expression::String { .. }
        | Expression::Boolean { .. }
        | Expression::Name { .. } => {}
    }
}
