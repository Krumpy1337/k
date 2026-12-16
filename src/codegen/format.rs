use crate::target::Target;

/// Assembler directives and sections the generator emits for one target.
#[derive(Debug, Eq, PartialEq)]
pub struct Format {
    /// Text that opens every assembly file.
    pub header: &'static str,
    /// Whether each function symbol gets a `.type NAME, @function` line.
    pub function_type_directive: bool,
    /// Directive that switches to the section holding string literals.
    pub data_section: &'static str,
}

const HEADER: &str = ".intel_syntax noprefix\n.text\n";

const ELF: Format = Format {
    header: HEADER,
    function_type_directive: true,
    data_section: ".section .rodata",
};

/// Directives that both ELF `as` and the mingw PE `as` accept unchanged.
const PORTABLE: Format = Format {
    header: HEADER,
    function_type_directive: false,
    data_section: ".data",
};

impl Format {
    pub fn for_target(target: Target) -> Option<&'static Format> {
        match target {
            Target::X86_64SystemV | Target::X86_64KrumpyOs => Some(&ELF),
            Target::X86_64Windows => Some(&PORTABLE),
            Target::Aarch64KrumpyOs => None,
        }
    }

    pub(super) fn function_label(&self, name: &str) -> String {
        if self.function_type_directive {
            format!(".globl {name}\n.type {name}, @function\n{name}:\n")
        } else {
            format!(".globl {name}\n{name}:\n")
        }
    }
}
