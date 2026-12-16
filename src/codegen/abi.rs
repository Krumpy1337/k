use crate::target::Target;

/// Registers and stack rules the generator follows for one target.
#[derive(Debug, Eq, PartialEq)]
pub struct Abi {
    /// Registers that carry the first arguments, in order.
    pub arg_registers: &'static [&'static str],
    /// Space the caller reserves above the return address for the callee.
    pub shadow_bytes: i32,
    /// Volatile register holding the right operand of binary operators and
    /// the address of stores; `rax` is always the accumulator.
    pub scratch: &'static str,
    /// Smallest rounded frame the target rejects. Win64 has no `__chkstk`, so
    /// a frame must stay inside the one guard page.
    pub frame_limit: Option<i32>,
}

const SYSTEM_V: Abi = Abi {
    arg_registers: &["rdi", "rsi", "rdx", "rcx", "r8", "r9"],
    shadow_bytes: 0,
    scratch: "rdi",
    frame_limit: None,
};

const WIN64: Abi = Abi {
    arg_registers: &["rcx", "rdx", "r8", "r9"],
    shadow_bytes: 32,
    scratch: "r10",
    frame_limit: Some(4096),
};

impl Abi {
    pub fn for_target(target: Target) -> Option<&'static Abi> {
        match target {
            Target::X86_64SystemV | Target::X86_64KrumpyOs => Some(&SYSTEM_V),
            Target::X86_64Windows => Some(&WIN64),
            Target::Aarch64KrumpyOs => None,
        }
    }

    pub fn reg_arg_count(&self) -> usize {
        self.arg_registers.len()
    }

    /// Arguments of an `arguments`-argument call that travel on the stack.
    pub fn stack_arg_count(&self, arguments: usize) -> usize {
        arguments.saturating_sub(self.reg_arg_count())
    }
}
