use crate::target::Target;

/// Registers and stack rules the generator follows for one target.
#[derive(Debug, Eq, PartialEq)]
pub struct Abi {
    /// Registers that carry the first arguments, in order.
    pub arg_registers: &'static [&'static str],
    pub shadow_bytes: i32,
    /// Volatile register holding the right operand of binary operators and
    /// the address of stores; `rax` is always the accumulator.
    pub scratch: &'static str,
}

const SYSTEM_V: Abi = Abi {
    arg_registers: &["rdi", "rsi", "rdx", "rcx", "r8", "r9"],
    shadow_bytes: 0,
    scratch: "rdi",
};

impl Abi {
    pub fn for_target(target: Target) -> Option<&'static Abi> {
        match target {
            Target::X86_64SystemV | Target::X86_64KrumpyOs => Some(&SYSTEM_V),
            Target::Aarch64KrumpyOs => None,
        }
    }

    pub fn reg_arg_count(&self) -> usize {
        self.arg_registers.len()
    }
}
