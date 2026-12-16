use super::{CodegenError, Generator};
use crate::ir::Instruction;
use crate::target::Target;

const PRIVILEGED: &str = "privileged interrupt intrinsics (cli, sti, hlt, and pause) are only available on the freestanding krumpyos target";

struct KernelIntrinsic {
    unavailable: &'static str,
    assembly: &'static str,
}

fn krumpyos_intrinsic(instruction: &Instruction) -> Option<KernelIntrinsic> {
    let (unavailable, assembly) = match instruction {
        Instruction::OutB => (
            "outb is only available on the freestanding krumpyos target",
            "  pop rax\n  pop rdx\n  out dx, al\n",
        ),
        Instruction::InB => (
            "inb is only available on the freestanding krumpyos target",
            "  pop rdx\n  in al, dx\n  movzx eax, al\n  push rax\n",
        ),
        Instruction::ReadCr0 => ("read_cr0 is only available on krumpyos target", "  mov rax, cr0\n  push rax\n"),
        Instruction::WriteCr0 => ("write_cr0 is only available on krumpyos target", "  pop rax\n  mov cr0, rax\n"),
        Instruction::ReadCr2 => ("read_cr2 is only available on krumpyos target", "  mov rax, cr2\n  push rax\n"),
        Instruction::ReadCr3 => ("read_cr3 is only available on krumpyos target", "  mov rax, cr3\n  push rax\n"),
        Instruction::WriteCr3 => ("write_cr3 is only available on krumpyos target", "  pop rax\n  mov cr3, rax\n"),
        Instruction::ReadCr4 => ("read_cr4 is only available on krumpyos target", "  mov rax, cr4\n  push rax\n"),
        Instruction::WriteCr4 => ("write_cr4 is only available on krumpyos target", "  pop rax\n  mov cr4, rax\n"),
        Instruction::Lidt => ("lidt is only available on krumpyos target", "  pop rax\n  lidt [rax]\n"),
        Instruction::Sidt => ("sidt is only available on krumpyos target", "  pop rax\n  sidt [rax]\n"),
        Instruction::Invlpg => ("invlpg is only available on krumpyos target", "  pop rax\n  invlpg [rax]\n"),
        Instruction::Rdmsr => (
            "rdmsr is only available on krumpyos target",
            "  pop rcx\n  rdmsr\n  shl rdx, 32\n  or rax, rdx\n  push rax\n",
        ),
        Instruction::Wrmsr => (
            "wrmsr is only available on krumpyos target",
            "  pop rax\n  pop rdx\n  mov rcx, rax\n  mov rax, rdx\n  mov rdx, rdx\n  shr rdx, 32\n  wrmsr\n",
        ),
        Instruction::Cli => (PRIVILEGED, "  cli\n"),
        Instruction::Sti => (PRIVILEGED, "  sti\n"),
        Instruction::Hlt => (PRIVILEGED, "  hlt\n"),
        Instruction::Pause => (PRIVILEGED, "  pause\n"),
        _ => return None,
    };
    Some(KernelIntrinsic {
        unavailable,
        assembly,
    })
}

impl Generator {
    pub(super) fn intrinsic(&mut self, instruction: &Instruction) -> Result<(), CodegenError> {
        let KernelIntrinsic {
            unavailable,
            assembly,
        } = krumpyos_intrinsic(instruction)
            .ok_or_else(|| CodegenError::new("instruction is not an intrinsic"))?;
        if self.target != Target::X86_64KrumpyOs {
            return Err(CodegenError::new(unavailable));
        }
        self.output.push_str(assembly);
        Ok(())
    }

    /// Write `value` to stdout: a raw `write` system call on Linux, and
    /// `k_rt_write(1, ptr, len)` through the normal call path on Windows.
    pub(super) fn print(&mut self, value: &[u8], padded: bool) -> Result<(), CodegenError> {
        match self.target {
            Target::X86_64SystemV => {
                let label = self.data_bytes(value.iter());
                self.output.push_str(&format!(
                    "  mov rax, 1\n  mov rdi, 1\n  lea rsi, {label}[rip]\n  mov rdx, {}\n  syscall\n",
                    value.len()
                ));
            }
            Target::X86_64Windows => {
                let label = self.data_bytes(value.iter());
                self.output.push_str(&format!(
                    "  push 1\n  lea rax, {label}[rip]\n  push rax\n  push {}\n",
                    value.len()
                ));
                self.call("k_rt_write", 3, padded);
            }
            Target::X86_64KrumpyOs | Target::Aarch64KrumpyOs => {
                return Err(CodegenError::new(
                    "print is only available on the hosted Linux and Windows targets",
                ))
            }
        }
        Ok(())
    }
}
