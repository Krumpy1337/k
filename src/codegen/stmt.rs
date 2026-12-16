use super::frame::Frame;
use super::{CodegenError, Generator};
use crate::ir::{BasicBlock, Instruction};

impl Generator {
    pub(super) fn block(&mut self, block: &BasicBlock, frame: &Frame) -> Result<(), CodegenError> {
        let plan = self.plan_calls(block);
        let mut pads = Vec::new();
        for (index, instruction) in block.instructions.iter().enumerate() {
            self.pad_calls(&plan, block, index, &mut pads);
            let padded = pads.last() == Some(&index);
            if padded {
                pads.pop();
            }
            self.instruction(instruction, frame, padded)?;
        }
        Ok(())
    }

    fn instruction(
        &mut self,
        instruction: &Instruction,
        frame: &Frame,
        padded: bool,
    ) -> Result<(), CodegenError> {
        match instruction {
            Instruction::Constant(value) => self.constant(*value),
            Instruction::AddressFunction { name } => self.address_function(name),
            Instruction::StringLiteral(value) => self.string_literal(value),
            Instruction::LoadLocal { name, ty } => self.load_local(frame.slot(name)?, ty),
            Instruction::StoreLocal { name, ty } => self.store_local(frame.slot(name)?, ty),
            Instruction::AddressLocal { name, .. } => self.address_local(frame.slot(name)?),
            Instruction::FieldAddress { offset, .. } => self.field_address(*offset),
            Instruction::Load { ty, volatile } => self.load(ty, *volatile),
            Instruction::Scale { bytes } => self.scale(*bytes),
            Instruction::Store { ty, volatile } => self.store(ty, *volatile),
            Instruction::Unary {
                operator,
                ty,
                volatile,
            } => return self.unary(*operator, ty, *volatile),
            Instruction::Binary { operator, ty } => self.binary(*operator, ty),
            Instruction::Cast(ty) => self.cast(ty),
            Instruction::Call {
                name, arguments, ..
            } => {
                self.call(name, *arguments, padded);
                self.output.push_str("  push rax\n");
            }
            Instruction::PrintString(value) => return self.print(value, padded),
            Instruction::Pop => self.output.push_str("  add rsp, 8\n"),
            Instruction::Branch {
                then_block,
                else_block,
            } => self.output.push_str(&format!(
                "  pop rax\n  test rax, rax\n  jne {}\n  jmp {}\n",
                frame.labels[*then_block], frame.labels[*else_block]
            )),
            Instruction::Jump { target } => self
                .output
                .push_str(&format!("  jmp {}\n", frame.labels[*target])),
            Instruction::Return { has_value } => {
                let value = if *has_value { "pop rax" } else { "mov rax, 0" };
                self.output
                    .push_str(&format!("  {value}\n  jmp {}\n", frame.return_label));
            }
            Instruction::OutB
            | Instruction::InB
            | Instruction::Cli
            | Instruction::Sti
            | Instruction::Hlt
            | Instruction::Pause
            | Instruction::ReadCr0
            | Instruction::WriteCr0
            | Instruction::ReadCr2
            | Instruction::ReadCr3
            | Instruction::WriteCr3
            | Instruction::ReadCr4
            | Instruction::WriteCr4
            | Instruction::Lidt
            | Instruction::Sidt
            | Instruction::Invlpg
            | Instruction::Rdmsr
            | Instruction::Wrmsr => return self.intrinsic(instruction),
        }
        Ok(())
    }
}
