use super::lower_stmt::FunctionBuilder;
use super::types::{expression_type, ir_type, pointee_size, Instruction, IrType, Local};
use crate::parser::{BinaryOperator, Expression, UnaryOperator};

impl FunctionBuilder<'_> {
    pub(super) fn expression(&mut self, id: usize, expression: &Expression) {
        match expression {
            Expression::Integer { value, .. } => {
                if let Ok(value) = value.parse() {
                    self.push(id, Instruction::Constant(value));
                }
            }
            Expression::Character { value, .. } => {
                self.push(id, Instruction::Constant(i64::from(*value)));
            }
            Expression::String { value, .. } => {
                self.push(id, Instruction::StringLiteral(value.clone()));
            }
            Expression::Boolean { value, .. } => {
                self.push(id, Instruction::Constant(i64::from(*value)));
            }
            Expression::Name { value, .. } => self.name(id, value),
            Expression::Unary {
                operator, operand, ..
            } => self.unary(id, *operator, operand, expression),
            Expression::Binary {
                left,
                operator,
                right,
                ..
            } => {
                let ty = self.expression_type(left);
                self.expression(id, left);
                self.expression(id, right);
                let operator = *operator;
                self.push(id, Instruction::Binary { operator, ty });
            }
            Expression::Call {
                callee, arguments, ..
            } => self.call(id, callee, arguments, expression),
            Expression::Index { base, index, .. } => {
                self.index_address(id, base, index, expression);
                let ty = self.expression_type(expression);
                let volatile = self.is_volatile_pointer(base);
                self.push(id, Instruction::Load { ty, volatile });
            }
            Expression::Field { base, .. } => {
                self.field_address(id, base, expression);
                let ty = self.expression_type(expression);
                self.push(
                    id,
                    Instruction::Load {
                        ty,
                        volatile: false,
                    },
                );
            }
            Expression::Cast { ty, operand, .. } => {
                self.expression(id, operand);
                self.push(id, Instruction::Cast(ir_type(ty)));
            }
        }
    }

    fn name(&mut self, id: usize, value: &str) {
        let name = value.to_owned();
        let instruction = match self.local(value) {
            Some(local) => Instruction::LoadLocal {
                name,
                ty: local.ty.clone(),
            },
            None => Instruction::AddressFunction { name },
        };
        self.push(id, instruction);
    }

    fn unary(
        &mut self,
        id: usize,
        operator: UnaryOperator,
        operand: &Expression,
        expression: &Expression,
    ) {
        if matches!(operator, UnaryOperator::AddressOf) {
            self.lvalue(id, operand);
            return;
        }
        self.expression(id, operand);
        let volatile =
            matches!(operator, UnaryOperator::Dereference) && self.is_volatile_pointer(operand);
        let ty = self.expression_type(expression);
        self.push(
            id,
            Instruction::Unary {
                operator,
                ty,
                volatile,
            },
        );
    }

    fn call(
        &mut self,
        id: usize,
        callee: &Expression,
        arguments: &[Expression],
        expression: &Expression,
    ) {
        let callee_name = match callee {
            Expression::Name { value, .. } => Some(value),
            _ => None,
        };
        if let Some(name) = callee_name {
            if let [Expression::String { value, .. }] = arguments {
                if name == "print" {
                    self.push(id, Instruction::PrintString(value.clone()));
                    return;
                }
            }
            if let Some(instruction) = intrinsic(name, arguments.len()) {
                for argument in arguments {
                    self.expression(id, argument);
                }
                self.push(id, instruction);
                return;
            }
        }
        for argument in arguments {
            self.expression(id, argument);
        }
        if let Some(name) = callee_name {
            let ty = self.expression_type(expression);
            self.push(
                id,
                Instruction::Call {
                    name: name.clone(),
                    arguments: arguments.len(),
                    ty,
                },
            );
        }
    }

    pub(super) fn lvalue(&mut self, id: usize, expression: &Expression) {
        match expression {
            Expression::Name { value, .. } => {
                if let Some(local) = self.local(value) {
                    let ty = IrType::Pointer(Box::new(local.ty.clone()), false);
                    let name = value.clone();
                    self.push(id, Instruction::AddressLocal { name, ty });
                }
            }
            Expression::Unary {
                operator: UnaryOperator::Dereference,
                operand,
                ..
            } => self.expression(id, operand),
            Expression::Index { base, index, .. } => {
                self.index_address(id, base, index, expression)
            }
            Expression::Field { base, .. } => self.field_address(id, base, expression),
            _ => {}
        }
    }

    fn index_address(
        &mut self,
        id: usize,
        base: &Expression,
        index: &Expression,
        element: &Expression,
    ) {
        self.expression(id, base);
        self.expression(id, index);
        let bytes = pointee_size(&self.expression_type(base));
        self.push(id, Instruction::Scale { bytes });
        let ty = IrType::Pointer(Box::new(self.expression_type(element)), false);
        self.push(
            id,
            Instruction::Binary {
                operator: BinaryOperator::Add,
                ty,
            },
        );
    }

    fn field_address(&mut self, id: usize, base: &Expression, field: &Expression) {
        let Expression::Field {
            base: field_base,
            field: field_name,
            ..
        } = field
        else {
            return;
        };
        let Some(struct_name) = struct_name(self.expression_type(field_base)) else {
            return;
        };
        let Some(field_layout) = self
            .structs
            .get(&struct_name)
            .and_then(|layout| layout.fields.get(field_name))
            .cloned()
        else {
            return;
        };
        match self.expression_type(base) {
            IrType::Struct(_) => self.lvalue(id, base),
            _ => self.expression(id, base),
        }
        self.push(
            id,
            Instruction::FieldAddress {
                offset: field_layout.offset,
                ty: IrType::Pointer(Box::new(field_layout.ty), false),
            },
        );
    }

    pub(super) fn local(&self, name: &str) -> Option<&Local> {
        self.locals.iter().find(|local| local.name == name)
    }

    fn is_volatile_pointer(&self, pointer_expression: &Expression) -> bool {
        matches!(
            self.expression_type(pointer_expression),
            IrType::Pointer(_, true)
        )
    }

    pub(super) fn is_volatile_lvalue(&self, target: &Expression) -> bool {
        match target {
            Expression::Unary {
                operator: UnaryOperator::Dereference,
                operand,
                ..
            } => self.is_volatile_pointer(operand),
            Expression::Index { base, .. } => self.is_volatile_pointer(base),
            _ => false,
        }
    }

    pub(super) fn expression_type(&self, expression: &Expression) -> IrType {
        match expression {
            Expression::Name { value, .. } => self
                .local(value)
                .map(|local| local.ty.clone())
                .unwrap_or(IrType::Int),
            Expression::Call { callee, .. } => match callee.as_ref() {
                Expression::Name { value, .. } => {
                    self.fn_returns.get(value).cloned().unwrap_or(IrType::Int)
                }
                _ => IrType::Int,
            },
            Expression::Field { base, field, .. } => struct_name(self.expression_type(base))
                .and_then(|name| self.structs.get(&name))
                .and_then(|layout| layout.fields.get(field))
                .map(|field| field.ty.clone())
                .unwrap_or(IrType::Int),
            Expression::Index { base, .. } => pointee(self.expression_type(base)),
            Expression::Unary {
                operator: UnaryOperator::Dereference,
                operand,
                ..
            } => pointee(self.expression_type(operand)),
            Expression::Unary { operand, .. } => self.expression_type(operand),
            Expression::Binary { left, .. } => self.expression_type(left),
            Expression::Cast { ty, .. } => ir_type(ty),
            _ => expression_type(expression),
        }
    }
}

fn struct_name(ty: IrType) -> Option<String> {
    match ty {
        IrType::Struct(name) => Some(name),
        IrType::Pointer(inner, _) => match *inner {
            IrType::Struct(name) => Some(name),
            _ => None,
        },
        _ => None,
    }
}

fn pointee(ty: IrType) -> IrType {
    match ty {
        IrType::Pointer(inner, _) => *inner,
        _ => IrType::Int,
    }
}

fn intrinsic(name: &str, arity: usize) -> Option<Instruction> {
    let (instruction, expected) = match name {
        "outb" => (Instruction::OutB, 2),
        "inb" => (Instruction::InB, 1),
        "write_cr0" => (Instruction::WriteCr0, 1),
        "write_cr3" => (Instruction::WriteCr3, 1),
        "write_cr4" => (Instruction::WriteCr4, 1),
        "lidt" => (Instruction::Lidt, 1),
        "sidt" => (Instruction::Sidt, 1),
        "invlpg" => (Instruction::Invlpg, 1),
        "rdmsr" => (Instruction::Rdmsr, 1),
        "wrmsr" => (Instruction::Wrmsr, 2),
        "cli" => (Instruction::Cli, 0),
        "sti" => (Instruction::Sti, 0),
        "hlt" => (Instruction::Hlt, 0),
        "pause" => (Instruction::Pause, 0),
        "read_cr0" => (Instruction::ReadCr0, 0),
        "read_cr2" => (Instruction::ReadCr2, 0),
        "read_cr3" => (Instruction::ReadCr3, 0),
        "read_cr4" => (Instruction::ReadCr4, 0),
        _ => return None,
    };
    (arity == expected).then_some(instruction)
}

pub(super) fn is_void_expression(expression: &Expression) -> bool {
    matches!(
        expression,
        Expression::Call { callee, .. }
            if matches!(callee.as_ref(), Expression::Name { value, .. }
                if matches!(
                    value.as_str(),
                    "print"
                        | "outb"
                        | "cli"
                        | "sti"
                        | "hlt"
                        | "pause"
                        | "write_cr0"
                        | "write_cr3"
                        | "write_cr4"
                        | "lidt"
                        | "sidt"
                        | "invlpg"
                        | "wrmsr"
                ))
    )
}
