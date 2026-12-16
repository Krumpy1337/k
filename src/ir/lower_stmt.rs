use std::collections::BTreeMap;

use super::lower_expr::is_void_expression;
use super::types::{
    expression_type, ir_type, BasicBlock, Instruction, IrFunction, IrType, Local, StructLayout,
};
use crate::parser::{Block, Expression, Function, Statement, UnaryOperator};

pub(super) fn lower_function(
    function: &Function,
    structs: &BTreeMap<String, StructLayout>,
    fn_returns: &BTreeMap<String, IrType>,
) -> (String, IrFunction) {
    let mut locals = function
        .parameters
        .iter()
        .map(|parameter| Local {
            name: parameter.name.clone(),
            ty: ir_type(&parameter.ty),
        })
        .collect::<Vec<_>>();
    collect_locals(&function.body, structs, fn_returns, &mut locals);

    let mut builder = FunctionBuilder {
        blocks: vec![BasicBlock {
            id: 0,
            instructions: Vec::new(),
        }],
        locals: &locals,
        structs,
        fn_returns,
    };
    let end = builder.block(0, &function.body);
    if !builder.terminated(end) {
        builder.push(end, Instruction::Return { has_value: false });
    }
    let blocks = builder.blocks;

    (
        function.name.clone(),
        IrFunction {
            return_type: ir_type(&function.return_type),
            parameters: function.parameters.iter().map(|p| ir_type(&p.ty)).collect(),
            locals,
            blocks,
        },
    )
}

fn collect_locals(
    block: &Block,
    structs: &BTreeMap<String, StructLayout>,
    fn_returns: &BTreeMap<String, IrType>,
    locals: &mut Vec<Local>,
) {
    for statement in &block.statements {
        match statement {
            Statement::Declare { ty, name, .. } => locals.push(Local {
                name: name.clone(),
                ty: ir_type(ty),
            }),
            Statement::Let { name, value, .. } => locals.push(Local {
                name: name.clone(),
                ty: expression_type_with_locals(value, structs, fn_returns, locals),
            }),
            Statement::If {
                then_branch,
                else_branch,
                ..
            } => {
                collect_locals(then_branch, structs, fn_returns, locals);
                if let Some(else_branch) = else_branch {
                    collect_locals(else_branch, structs, fn_returns, locals);
                }
            }
            Statement::While { body, .. } | Statement::Block(body) => {
                collect_locals(body, structs, fn_returns, locals);
            }
            Statement::Assign { .. } | Statement::Return { .. } | Statement::Expression { .. } => {}
        }
    }
}

fn expression_type_with_locals(
    expression: &Expression,
    structs: &BTreeMap<String, StructLayout>,
    fn_returns: &BTreeMap<String, IrType>,
    locals: &[Local],
) -> IrType {
    match expression {
        Expression::Name { value, .. } => locals
            .iter()
            .find(|local| local.name == *value)
            .map(|local| local.ty.clone())
            .unwrap_or(IrType::Int),
        Expression::Call { callee, .. } => match callee.as_ref() {
            Expression::Name { value, .. } => fn_returns.get(value).cloned().unwrap_or(IrType::Int),
            _ => IrType::Int,
        },
        Expression::Field { base, field, .. } => {
            let base_ty = expression_type_with_locals(base, structs, fn_returns, locals);
            let struct_name = match base_ty {
                IrType::Struct(name) => Some(name),
                IrType::Pointer(inner, _) => match *inner {
                    IrType::Struct(name) => Some(name),
                    _ => None,
                },
                _ => None,
            };
            struct_name
                .and_then(|name| structs.get(&name))
                .and_then(|layout| layout.fields.get(field))
                .map(|field| field.ty.clone())
                .unwrap_or(IrType::Int)
        }
        Expression::Unary {
            operator: UnaryOperator::Dereference,
            operand,
            ..
        } => match expression_type_with_locals(operand, structs, fn_returns, locals) {
            IrType::Pointer(inner, _) => *inner,
            _ => IrType::Int,
        },
        Expression::Index { base, .. } => {
            match expression_type_with_locals(base, structs, fn_returns, locals) {
                IrType::Pointer(inner, _) => *inner,
                _ => IrType::Int,
            }
        }
        Expression::Unary { operand, .. } => {
            expression_type_with_locals(operand, structs, fn_returns, locals)
        }
        Expression::Binary { left, .. } => {
            expression_type_with_locals(left, structs, fn_returns, locals)
        }
        Expression::Cast { ty, .. } => ir_type(ty),
        _ => expression_type(expression),
    }
}

pub(super) struct FunctionBuilder<'locals> {
    pub(super) blocks: Vec<BasicBlock>,
    pub(super) locals: &'locals [Local],
    pub(super) structs: &'locals BTreeMap<String, StructLayout>,
    pub(super) fn_returns: &'locals BTreeMap<String, IrType>,
}

impl FunctionBuilder<'_> {
    fn block(&mut self, mut id: usize, block: &Block) -> usize {
        for statement in &block.statements {
            id = self.statement(id, statement);
        }
        id
    }

    fn statement(&mut self, id: usize, statement: &Statement) -> usize {
        match statement {
            Statement::Let { name, value, .. } => {
                self.expression(id, value);
                if let Some(local) = self.local(name) {
                    let ty = local.ty.clone();
                    let name = name.clone();
                    self.push(id, Instruction::StoreLocal { name, ty });
                }
            }
            Statement::Declare { .. } => {}
            Statement::Assign { target, value, .. } => {
                self.lvalue(id, target);
                self.expression(id, value);
                let ty = self.expression_type(value);
                let volatile = self.is_volatile_lvalue(target);
                self.push(id, Instruction::Store { ty, volatile });
            }
            Statement::Return { value, .. } => {
                if let Some(value) = value {
                    self.expression(id, value);
                }
                let has_value = value.is_some();
                self.push(id, Instruction::Return { has_value });
            }
            Statement::Expression { expression, .. } => {
                self.expression(id, expression);
                if !is_void_expression(expression) {
                    self.push(id, Instruction::Pop);
                }
            }
            Statement::Block(block) => return self.block(id, block),
            Statement::If {
                condition,
                then_branch,
                else_branch,
                ..
            } => return self.if_statement(id, condition, then_branch, else_branch.as_ref()),
            Statement::While {
                condition, body, ..
            } => return self.while_statement(id, condition, body),
        }
        id
    }

    fn if_statement(
        &mut self,
        id: usize,
        condition: &Expression,
        then_branch: &Block,
        else_branch: Option<&Block>,
    ) -> usize {
        self.expression(id, condition);
        let then_id = self.new_block();
        let else_id = self.new_block();
        let end_id = self.new_block();
        self.push(
            id,
            Instruction::Branch {
                then_block: then_id,
                else_block: else_id,
            },
        );
        let then_end = self.block(then_id, then_branch);
        self.jump_unless_terminated(then_end, end_id);
        match else_branch {
            Some(else_branch) => {
                let else_end = self.block(else_id, else_branch);
                self.jump_unless_terminated(else_end, end_id);
            }
            None => self.push(else_id, Instruction::Jump { target: end_id }),
        }
        end_id
    }

    fn while_statement(&mut self, id: usize, condition: &Expression, body: &Block) -> usize {
        let condition_id = self.new_block();
        let body_id = self.new_block();
        let end_id = self.new_block();
        self.push(
            id,
            Instruction::Jump {
                target: condition_id,
            },
        );
        self.expression(condition_id, condition);
        self.push(
            condition_id,
            Instruction::Branch {
                then_block: body_id,
                else_block: end_id,
            },
        );
        let body_end = self.block(body_id, body);
        self.jump_unless_terminated(body_end, condition_id);
        end_id
    }

    fn jump_unless_terminated(&mut self, id: usize, target: usize) {
        if !self.terminated(id) {
            self.push(id, Instruction::Jump { target });
        }
    }

    pub(super) fn push(&mut self, id: usize, instruction: Instruction) {
        self.blocks[id].instructions.push(instruction);
    }

    fn new_block(&mut self) -> usize {
        let id = self.blocks.len();
        self.blocks.push(BasicBlock {
            id,
            instructions: Vec::new(),
        });
        id
    }

    fn terminated(&self, id: usize) -> bool {
        self.blocks[id]
            .instructions
            .last()
            .is_some_and(Instruction::is_terminator)
    }
}
