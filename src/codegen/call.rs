use super::Generator;
use crate::ir::{BasicBlock, Instruction};
use crate::target::Target;

/// Static operand-stack facts for one block, used to keep `rsp` 16-byte
/// aligned at every call. Every block starts with an empty operand stack.
pub(super) struct CallPlan {
    /// Values pushed before each instruction runs, not counting pads.
    depth: Vec<usize>,
    /// For each instruction, the calls whose argument evaluation starts there,
    /// outermost first.
    starts: Vec<Vec<usize>>,
}

/// Operands an instruction pops and values it pushes.
fn stack_effect(instruction: &Instruction) -> (usize, usize) {
    match instruction {
        Instruction::Constant(_)
        | Instruction::AddressFunction { .. }
        | Instruction::StringLiteral(_)
        | Instruction::LoadLocal { .. }
        | Instruction::AddressLocal { .. }
        | Instruction::ReadCr0
        | Instruction::ReadCr2
        | Instruction::ReadCr3
        | Instruction::ReadCr4 => (0, 1),
        Instruction::FieldAddress { .. }
        | Instruction::Load { .. }
        | Instruction::Scale { .. }
        | Instruction::Unary { .. }
        | Instruction::Cast(_)
        | Instruction::InB
        | Instruction::Rdmsr => (1, 1),
        Instruction::Binary { .. } => (2, 1),
        Instruction::Call { arguments, .. } => (*arguments, 1),
        Instruction::StoreLocal { .. }
        | Instruction::Pop
        | Instruction::Branch { .. }
        | Instruction::WriteCr0
        | Instruction::WriteCr3
        | Instruction::WriteCr4
        | Instruction::Lidt
        | Instruction::Sidt
        | Instruction::Invlpg => (1, 0),
        Instruction::Return { has_value } => (usize::from(*has_value), 0),
        Instruction::Store { .. } | Instruction::OutB | Instruction::Wrmsr => (2, 0),
        Instruction::PrintString(_)
        | Instruction::Cli
        | Instruction::Sti
        | Instruction::Hlt
        | Instruction::Pause
        | Instruction::Jump { .. } => (0, 0),
    }
}

impl Generator {
    /// Operands a call site takes from the operand stack and the arguments
    /// it passes to the callee, or `None` when the instruction is no call.
    fn call_site(&self, instruction: &Instruction) -> Option<(usize, usize)> {
        match instruction {
            Instruction::Call { arguments, .. } => Some((*arguments, *arguments)),
            Instruction::PrintString(_) if self.target == Target::X86_64Windows => Some((0, 3)),
            _ => None,
        }
    }

    pub(super) fn plan_calls(&self, block: &BasicBlock) -> CallPlan {
        let mut depth = Vec::with_capacity(block.instructions.len());
        let mut starts = vec![Vec::new(); block.instructions.len()];
        let mut current = 0usize;
        for (index, instruction) in block.instructions.iter().enumerate() {
            depth.push(current);
            if let Some((operands, _)) = self.call_site(instruction) {
                let base = current - operands;
                let start = (0..=index).rev().find(|&at| depth[at] == base).unwrap_or(0);
                starts[start].insert(0, index);
            }
            let (pops, pushes) = stack_effect(instruction);
            current = current - pops + pushes;
        }
        CallPlan { depth, starts }
    }

    /// Emit the alignment pads for calls whose arguments start at `index`.
    /// A call is padded when the values already pushed plus its stack
    /// arguments are odd; `pads` records the padded calls still pending.
    pub(super) fn pad_calls(
        &mut self,
        plan: &CallPlan,
        block: &BasicBlock,
        index: usize,
        pads: &mut Vec<usize>,
    ) {
        for &call in &plan.starts[index] {
            let Some((_, arguments)) = self.call_site(&block.instructions[call]) else {
                continue;
            };
            let pushed = plan.depth[index] + pads.len();
            if (pushed + self.abi.stack_arg_count(arguments)) % 2 == 1 {
                self.output.push_str("  sub rsp, 8\n");
                pads.push(call);
            }
        }
    }

    /// Call `name` with its `arguments` on top of the operand stack, the last
    /// argument topmost. Stack arguments are reversed in place so the first
    /// one sits lowest, register arguments are popped, and the arguments,
    /// shadow space and pad are released together after the call.
    pub(super) fn call(&mut self, name: &str, arguments: usize, padded: bool) {
        let registers = self.abi.arg_registers;
        let on_stack = self.abi.stack_arg_count(arguments);
        if on_stack == 0 {
            for register in registers[..arguments].iter().rev() {
                self.output.push_str(&format!("  pop {register}\n"));
            }
        } else {
            self.reverse_arguments(arguments);
            for register in registers {
                self.output.push_str(&format!("  pop {register}\n"));
            }
        }
        let shadow = self.abi.shadow_bytes;
        if shadow != 0 {
            self.output.push_str(&format!("  sub rsp, {shadow}\n"));
        }
        self.output.push_str(&format!("  call {name}\n"));
        let release = 8 * (on_stack as i32 + i32::from(padded)) + shadow;
        if release != 0 {
            self.output.push_str(&format!("  add rsp, {release}\n"));
        }
    }

    fn reverse_arguments(&mut self, arguments: usize) {
        let scratch = self.abi.scratch;
        for low in 0..arguments / 2 {
            let high = arguments - 1 - low;
            self.output.push_str(&format!(
                "  mov rax, QWORD PTR [rsp+{}]\n  mov {scratch}, QWORD PTR [rsp+{}]\n  mov QWORD PTR [rsp+{}], {scratch}\n  mov QWORD PTR [rsp+{}], rax\n",
                8 * low,
                8 * high,
                8 * low,
                8 * high
            ));
        }
    }
}
