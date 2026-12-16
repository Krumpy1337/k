use std::collections::VecDeque;

use super::types::{is_signed, Instruction, IrFunction, IrType};
use crate::parser::{BinaryOperator, Block, Expression, Program, Statement};

pub(super) fn fold_constants(program: &Program) -> Program {
    let mut folded = program.clone();
    for function in &mut folded.functions {
        fold_block(&mut function.body);
    }
    folded
}

fn fold_block(block: &mut Block) {
    for statement in &mut block.statements {
        match statement {
            Statement::Declare { .. } => {}
            Statement::Let { value, .. }
            | Statement::Assign { value, .. }
            | Statement::Expression {
                expression: value, ..
            } => fold_expression(value),
            Statement::Return { value, .. } => {
                if let Some(value) = value {
                    fold_expression(value);
                }
            }
            Statement::If {
                condition,
                then_branch,
                else_branch,
                ..
            } => {
                fold_expression(condition);
                fold_block(then_branch);
                if let Some(else_branch) = else_branch {
                    fold_block(else_branch);
                }
            }
            Statement::While {
                condition, body, ..
            } => {
                fold_expression(condition);
                fold_block(body);
            }
            Statement::Block(body) => fold_block(body),
        }
    }
}

fn fold_expression(expression: &mut Expression) {
    match expression {
        Expression::Binary {
            left,
            operator,
            right,
            span,
        } => {
            fold_expression(left);
            fold_expression(right);
            if let Some(value) = fold_literal_binary(left, *operator, right) {
                *expression = Expression::Integer {
                    value: value.to_string(),
                    span: *span,
                };
            }
        }
        Expression::Unary { operand, .. } => fold_expression(operand),
        Expression::Call {
            callee, arguments, ..
        } => {
            fold_expression(callee);
            for argument in arguments {
                fold_expression(argument);
            }
        }
        Expression::Index { base, index, .. } => {
            fold_expression(base);
            fold_expression(index);
        }
        Expression::Cast { operand, .. } => fold_expression(operand),
        Expression::Integer { .. }
        | Expression::Character { .. }
        | Expression::String { .. }
        | Expression::Boolean { .. }
        | Expression::Name { .. }
        | Expression::Field { .. } => {}
    }
}

fn fold_literal_binary(
    left: &Expression,
    operator: BinaryOperator,
    right: &Expression,
) -> Option<i64> {
    let (
        Expression::Integer {
            value: left_value, ..
        },
        Expression::Integer {
            value: right_value, ..
        },
    ) = (left, right)
    else {
        return None;
    };
    let left_value = left_value.parse::<i64>().ok()?;
    let right_value = right_value.parse::<i64>().ok()?;
    match operator {
        BinaryOperator::Add => Some(left_value.wrapping_add(right_value)),
        BinaryOperator::Subtract => Some(left_value.wrapping_sub(right_value)),
        BinaryOperator::Multiply => Some(left_value.wrapping_mul(right_value)),
        BinaryOperator::Divide if right_value != 0 => Some(left_value.wrapping_div(right_value)),
        BinaryOperator::BitwiseAnd => Some(left_value & right_value),
        BinaryOperator::BitwiseOr => Some(left_value | right_value),
        BinaryOperator::BitwiseXor => Some(left_value ^ right_value),
        BinaryOperator::ShiftLeft if (0..64).contains(&right_value) => {
            Some(left_value.wrapping_shl(right_value as u32))
        }
        BinaryOperator::ShiftRight if (0..64).contains(&right_value) => {
            Some(left_value.wrapping_shr(right_value as u32))
        }
        _ => None,
    }
}

pub(super) fn optimize_function(function: &mut IrFunction) {
    for block in &mut function.blocks {
        fold_instruction_constants(&mut block.instructions);
    }
    prune_unreachable_blocks(function);
}

fn fold_instruction_constants(instructions: &mut Vec<Instruction>) {
    let mut folded = Vec::with_capacity(instructions.len());
    for instruction in instructions.drain(..) {
        let Instruction::Binary { operator, ty } = instruction else {
            folded.push(instruction);
            continue;
        };
        let operands = match folded.as_slice() {
            [.., Instruction::Constant(left), Instruction::Constant(right)] => {
                Some((*left, *right))
            }
            _ => None,
        };
        let Some((left, right)) = operands else {
            folded.push(Instruction::Binary { operator, ty });
            continue;
        };
        if let Some(value) = constant_binary(operator, &ty, left, right) {
            folded.truncate(folded.len() - 2);
            folded.push(Instruction::Constant(value));
        } else {
            folded.push(Instruction::Binary { operator, ty });
        }
    }
    *instructions = folded;
}

pub(super) fn constant_binary(
    operator: BinaryOperator,
    ty: &IrType,
    left: i64,
    right: i64,
) -> Option<i64> {
    let signed = is_signed(ty);
    match operator {
        BinaryOperator::Add => Some(left.wrapping_add(right)),
        BinaryOperator::Subtract => Some(left.wrapping_sub(right)),
        BinaryOperator::Multiply => Some(left.wrapping_mul(right)),
        BinaryOperator::Divide => {
            if right == 0 {
                None
            } else if signed {
                Some(left.wrapping_div(right))
            } else {
                Some(((left as u64) / (right as u64)) as i64)
            }
        }
        BinaryOperator::BitwiseAnd => Some(left & right),
        BinaryOperator::BitwiseOr => Some(left | right),
        BinaryOperator::BitwiseXor => Some(left ^ right),
        BinaryOperator::ShiftLeft if (0..64).contains(&right) => {
            Some(left.wrapping_shl(right as u32))
        }
        BinaryOperator::ShiftRight if (0..64).contains(&right) => {
            if signed {
                Some(left.wrapping_shr(right as u32))
            } else {
                Some(((left as u64).wrapping_shr(right as u32)) as i64)
            }
        }
        BinaryOperator::ShiftLeft | BinaryOperator::ShiftRight => None,
        comparison => Some(i64::from(constant_compare(comparison, signed, left, right))),
    }
}

fn constant_compare(operator: BinaryOperator, signed: bool, left: i64, right: i64) -> bool {
    let ordering = if signed {
        left.cmp(&right)
    } else {
        (left as u64).cmp(&(right as u64))
    };
    match operator {
        BinaryOperator::Equal => left == right,
        BinaryOperator::NotEqual => left != right,
        BinaryOperator::Less => ordering.is_lt(),
        BinaryOperator::LessEqual => ordering.is_le(),
        BinaryOperator::Greater => ordering.is_gt(),
        BinaryOperator::GreaterEqual => ordering.is_ge(),
        _ => unreachable!("arithmetic operators are folded by constant_binary"),
    }
}

fn prune_unreachable_blocks(function: &mut IrFunction) {
    let reachable = reachable_blocks(function);
    let mut remap = vec![usize::MAX; function.blocks.len()];
    let mut blocks = Vec::new();
    for (old_id, block) in function.blocks.iter().enumerate() {
        if reachable[old_id] {
            remap[old_id] = blocks.len();
            blocks.push(block.clone());
        }
    }
    for (id, block) in blocks.iter_mut().enumerate() {
        block.id = id;
        for instruction in &mut block.instructions {
            match instruction {
                Instruction::Branch {
                    then_block,
                    else_block,
                } => {
                    *then_block = remap[*then_block];
                    *else_block = remap[*else_block];
                }
                Instruction::Jump { target } => *target = remap[*target],
                _ => {}
            }
        }
    }
    function.blocks = blocks;
}

fn reachable_blocks(function: &IrFunction) -> Vec<bool> {
    let mut reachable = vec![false; function.blocks.len()];
    let mut pending = VecDeque::from([0]);
    while let Some(id) = pending.pop_front() {
        if id >= function.blocks.len() || reachable[id] {
            continue;
        }
        reachable[id] = true;
        let instructions = &function.blocks[id].instructions;
        for instruction in instructions {
            match instruction {
                Instruction::Branch {
                    then_block,
                    else_block,
                } => {
                    pending.push_back(*then_block);
                    pending.push_back(*else_block);
                }
                Instruction::Jump { target } => pending.push_back(*target),
                _ => {}
            }
        }
        let falls_through = instructions
            .last()
            .is_some_and(|instruction| !instruction.is_terminator());
        if falls_through && id + 1 < function.blocks.len() {
            pending.push_back(id + 1);
        }
    }
    reachable
}
