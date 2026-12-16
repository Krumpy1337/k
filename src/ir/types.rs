use std::collections::BTreeMap;

use crate::parser::{BinaryOperator, Expression, Type, UnaryOperator};

#[derive(Clone, Debug, Eq, PartialEq)]
pub enum IrType {
    Void,
    Int,
    Char,
    U8,
    U16,
    U32,
    U64,
    I32,
    I64,
    Bool,
    /// A pointer to `IrType`. The `bool` marks a `volatile`-qualified
    /// pointee: `Load`/`Store`/dereference instructions through it are
    /// tagged `volatile` and must never be reordered, merged, or elided.
    Pointer(Box<IrType>, bool),
    Struct(String),
}

#[derive(Clone, Debug, Eq, PartialEq)]
pub struct Local {
    pub name: String,
    pub ty: IrType,
}

#[derive(Clone, Debug, Eq, PartialEq)]
pub enum Instruction {
    Constant(i64),
    StringLiteral(Vec<u8>),
    LoadLocal {
        name: String,
        ty: IrType,
    },
    StoreLocal {
        name: String,
        ty: IrType,
    },
    AddressLocal {
        name: String,
        ty: IrType,
    },
    AddressFunction {
        name: String,
    },
    FieldAddress {
        offset: i64,
        ty: IrType,
    },
    Load {
        ty: IrType,
        volatile: bool,
    },
    Store {
        ty: IrType,
        volatile: bool,
    },
    Scale {
        bytes: i64,
    },
    Unary {
        operator: UnaryOperator,
        ty: IrType,
        volatile: bool,
    },
    Binary {
        operator: BinaryOperator,
        ty: IrType,
    },
    Call {
        name: String,
        arguments: usize,
        ty: IrType,
    },
    PrintString(Vec<u8>),
    OutB,
    InB,
    Cli,
    Sti,
    Hlt,
    Pause,
    ReadCr0,
    WriteCr0,
    ReadCr2,
    ReadCr3,
    WriteCr3,
    ReadCr4,
    WriteCr4,
    Lidt,
    Sidt,
    Invlpg,
    Rdmsr,
    Wrmsr,
    Cast(IrType),
    Pop,
    Branch {
        then_block: usize,
        else_block: usize,
    },
    Jump {
        target: usize,
    },
    Return {
        has_value: bool,
    },
}

impl Instruction {
    pub fn is_terminator(&self) -> bool {
        matches!(
            self,
            Instruction::Return { .. } | Instruction::Jump { .. } | Instruction::Branch { .. }
        )
    }
}

#[derive(Clone, Debug, Eq, PartialEq)]
pub struct BasicBlock {
    pub id: usize,
    pub instructions: Vec<Instruction>,
}

#[derive(Clone, Debug)]
pub struct TypedProgram {
    pub structs: BTreeMap<String, StructLayout>,
    pub functions: Vec<(String, IrFunction)>,
}

impl TypedProgram {
    pub fn function(&self, name: &str) -> Option<&IrFunction> {
        self.functions
            .iter()
            .find(|(func_name, _)| func_name == name)
            .map(|(_, func)| func)
    }
}

#[derive(Clone, Debug, Eq, PartialEq)]
pub struct StructLayout {
    pub size: i64,
    pub align: i64,
    pub fields: BTreeMap<String, StructFieldLayout>,
}

#[derive(Clone, Debug, Eq, PartialEq)]
pub struct StructFieldLayout {
    pub offset: i64,
    pub ty: IrType,
}

#[derive(Clone, Debug)]
pub struct IrFunction {
    pub return_type: IrType,
    pub parameters: Vec<IrType>,
    pub locals: Vec<Local>,
    pub blocks: Vec<BasicBlock>,
}

pub(crate) fn is_signed(ty: &IrType) -> bool {
    matches!(ty, IrType::Int | IrType::I32 | IrType::I64)
}

pub(super) fn ir_type(ty: &Type) -> IrType {
    match ty {
        Type::Void => IrType::Void,
        Type::Int => IrType::Int,
        Type::Char => IrType::Char,
        Type::U8 => IrType::U8,
        Type::U16 => IrType::U16,
        Type::U32 => IrType::U32,
        Type::U64 => IrType::U64,
        Type::I32 => IrType::I32,
        Type::I64 => IrType::I64,
        Type::Bool => IrType::Bool,
        Type::Pointer(inner, volatile) => IrType::Pointer(Box::new(ir_type(inner)), *volatile),
        Type::Struct(name) => IrType::Struct(name.clone()),
    }
}

pub(super) fn pointee_size(ty: &IrType) -> i64 {
    match ty {
        IrType::Pointer(inner, _) => pointee_size(inner),
        IrType::Char | IrType::U8 | IrType::Bool => 1,
        IrType::U16 => 2,
        IrType::U32 | IrType::I32 => 4,
        IrType::U64 | IrType::I64 | IrType::Int | IrType::Void | IrType::Struct(_) => 8,
    }
}

pub(super) fn expression_type(expression: &Expression) -> IrType {
    match expression {
        Expression::Integer { .. } => IrType::Int,
        Expression::Character { .. } => IrType::Char,
        Expression::String { .. } => IrType::Pointer(Box::new(IrType::Char), false),
        Expression::Boolean { .. } => IrType::Bool,
        Expression::Name { .. } => IrType::Int,
        Expression::Unary {
            operator: UnaryOperator::AddressOf,
            operand,
            ..
        } => IrType::Pointer(Box::new(expression_type(operand)), false),
        Expression::Unary { operand, .. } => expression_type(operand),
        Expression::Binary { left, .. } => expression_type(left),
        Expression::Cast { ty, .. } => ir_type(ty),
        Expression::Call { .. } | Expression::Index { .. } | Expression::Field { .. } => {
            IrType::Int
        }
    }
}
