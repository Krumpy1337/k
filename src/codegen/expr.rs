use super::{CodegenError, Generator};
use crate::ir::{is_signed, IrType};
use crate::parser::{BinaryOperator, UnaryOperator};

struct MemoryAccess {
    width: &'static str,
    load_register: &'static str,
    store_register: &'static str,
    load_extension: &'static str,
}

const fn access(
    width: &'static str,
    load_register: &'static str,
    store_register: &'static str,
    load_extension: &'static str,
) -> MemoryAccess {
    MemoryAccess {
        width,
        load_register,
        store_register,
        load_extension,
    }
}

fn memory_access(ty: &IrType) -> MemoryAccess {
    match ty {
        IrType::Char | IrType::U8 | IrType::Bool => access("BYTE", "eax", "al", "movzx"),
        IrType::U16 => access("WORD", "eax", "ax", "movzx"),
        IrType::U32 => access("DWORD", "eax", "eax", "mov"),
        IrType::I32 => access("DWORD", "rax", "eax", "movsxd"),
        IrType::U64
        | IrType::I64
        | IrType::Int
        | IrType::Pointer(_, _)
        | IrType::Struct(_)
        | IrType::Void => access("QWORD", "rax", "rax", "mov"),
    }
}

fn emit_load(output: &mut String, address: &str, ty: &IrType) {
    let MemoryAccess {
        width,
        load_register,
        load_extension,
        ..
    } = memory_access(ty);
    output.push_str(&format!(
        "  {load_extension} {load_register}, {width} PTR {address}\n  push rax\n"
    ));
}

pub(super) fn emit_store(output: &mut String, address: &str, ty: &IrType) {
    let MemoryAccess {
        width,
        store_register,
        ..
    } = memory_access(ty);
    output.push_str(&format!("  mov {width} PTR {address}, {store_register}\n"));
}

fn condition_code(operator: BinaryOperator, signed: bool) -> &'static str {
    match (operator, signed) {
        (BinaryOperator::Equal, _) => "e",
        (BinaryOperator::NotEqual, _) => "ne",
        (BinaryOperator::Less, true) => "l",
        (BinaryOperator::LessEqual, true) => "le",
        (BinaryOperator::Greater, true) => "g",
        (BinaryOperator::GreaterEqual, true) => "ge",
        (BinaryOperator::Less, false) => "b",
        (BinaryOperator::LessEqual, false) => "be",
        (BinaryOperator::Greater, false) => "a",
        (BinaryOperator::GreaterEqual, false) => "ae",
        _ => unreachable!("only comparisons have condition codes"),
    }
}

impl Generator {
    pub(super) fn constant(&mut self, value: i64) {
        if i32::try_from(value).is_ok() {
            self.output.push_str(&format!("  push {value}\n"));
        } else {
            self.output
                .push_str(&format!("  mov rax, {value}\n  push rax\n"));
        }
    }

    pub(super) fn address_function(&mut self, name: &str) {
        self.output
            .push_str(&format!("  lea rax, {name}[rip]\n  push rax\n"));
    }

    pub(super) fn load_local(&mut self, slot: i32, ty: &IrType) {
        emit_load(&mut self.output, &format!("[rbp-{slot}]"), ty);
    }

    pub(super) fn store_local(&mut self, slot: i32, ty: &IrType) {
        self.output.push_str("  pop rax\n");
        emit_store(&mut self.output, &format!("[rbp-{slot}]"), ty);
    }

    pub(super) fn address_local(&mut self, slot: i32) {
        self.output
            .push_str(&format!("  lea rax, [rbp-{slot}]\n  push rax\n"));
    }

    pub(super) fn field_address(&mut self, offset: i64) {
        self.output.push_str("  pop rax\n");
        if offset != 0 {
            self.output.push_str(&format!("  add rax, {offset}\n"));
        }
        self.output.push_str("  push rax\n");
    }

    pub(super) fn load(&mut self, ty: &IrType, volatile: bool) {
        self.output.push_str("  pop rax\n");
        if volatile {
            self.output.push_str("  ; volatile load\n");
        }
        emit_load(&mut self.output, "[rax]", ty);
    }

    pub(super) fn scale(&mut self, bytes: i64) {
        self.output
            .push_str(&format!("  pop rax\n  imul rax, {bytes}\n  push rax\n"));
    }

    pub(super) fn store(&mut self, ty: &IrType, volatile: bool) {
        let scratch = self.abi.scratch;
        self.output
            .push_str(&format!("  pop rax\n  pop {scratch}\n"));
        if volatile {
            self.output.push_str("  ; volatile store\n");
        }
        emit_store(&mut self.output, &format!("[{scratch}]"), ty);
    }

    pub(super) fn unary(
        &mut self,
        operator: UnaryOperator,
        ty: &IrType,
        volatile: bool,
    ) -> Result<(), CodegenError> {
        match operator {
            UnaryOperator::Negate => self.output.push_str("  pop rax\n  neg rax\n  push rax\n"),
            UnaryOperator::BitwiseNot => self.output.push_str("  pop rax\n  not rax\n  push rax\n"),
            UnaryOperator::Dereference => self.load(ty, volatile),
            UnaryOperator::AddressOf => {
                return Err(CodegenError::new(
                    "address-of must be lowered as an address",
                ))
            }
        }
        Ok(())
    }

    pub(super) fn binary(&mut self, operator: BinaryOperator, ty: &IrType) {
        let s = self.abi.scratch;
        let signed = is_signed(ty);
        let body = match operator {
            BinaryOperator::Add => format!("  add rax, {s}\n"),
            BinaryOperator::Subtract => format!("  sub rax, {s}\n"),
            BinaryOperator::Multiply => format!("  imul rax, {s}\n"),
            BinaryOperator::Divide if signed => format!("  cqo\n  idiv {s}\n"),
            BinaryOperator::Divide => format!("  xor rdx, rdx\n  div {s}\n"),
            BinaryOperator::BitwiseAnd => format!("  and rax, {s}\n"),
            BinaryOperator::BitwiseOr => format!("  or rax, {s}\n"),
            BinaryOperator::BitwiseXor => format!("  xor rax, {s}\n"),
            BinaryOperator::ShiftLeft => format!("  mov rcx, {s}\n  shl rax, cl\n"),
            BinaryOperator::ShiftRight if signed => format!("  mov rcx, {s}\n  sar rax, cl\n"),
            BinaryOperator::ShiftRight => format!("  mov rcx, {s}\n  shr rax, cl\n"),
            comparison => format!(
                "  cmp rax, {s}\n  set{} al\n  movzx rax, al\n",
                condition_code(comparison, signed)
            ),
        };
        self.output
            .push_str(&format!("  pop {s}\n  pop rax\n{body}  push rax\n"));
    }

    pub(super) fn cast(&mut self, ty: &IrType) {
        let extension = match ty {
            IrType::Char | IrType::U8 | IrType::Bool => "  movzx eax, al\n",
            IrType::U16 => "  movzx eax, ax\n",
            IrType::U32 => "  mov eax, eax\n",
            IrType::I32 => "  movsxd rax, eax\n",
            IrType::U64
            | IrType::I64
            | IrType::Int
            | IrType::Pointer(_, _)
            | IrType::Struct(_)
            | IrType::Void => "",
        };
        self.output
            .push_str(&format!("  pop rax\n{extension}  push rax\n"));
    }
}
