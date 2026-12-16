use crate::target::Target;

/// Assembler directives and sections the generator emits for one target.
#[derive(Debug, Eq, PartialEq)]
pub struct Format {
    /// Text that opens every assembly file.
    pub header: &'static str,
    /// Whether each function symbol gets a `.type NAME, @function` line.
    pub function_type_directive: bool,
    /// Directive that switches to the read-only data section.
    pub rodata_section: &'static str,
    /// Process entry point emitted when the program defines `main`.
    pub entry_stub: Option<&'static str>,
}

const HEADER: &str = ".intel_syntax noprefix\n.text\n";

const LINUX_START: &str = ".globl _start\n.type _start, @function\n_start:\n  call main\n  mov rdi, rax\n  mov rax, 60\n  syscall\n\n";

const ELF_LINUX: Format = Format {
    header: HEADER,
    function_type_directive: true,
    rodata_section: ".section .rodata",
    entry_stub: Some(LINUX_START),
};

const ELF_KRUMPYOS: Format = Format {
    header: HEADER,
    function_type_directive: true,
    rodata_section: ".section .rodata",
    entry_stub: None,
};

impl Format {
    pub fn for_target(target: Target) -> Option<&'static Format> {
        match target {
            Target::X86_64SystemV => Some(&ELF_LINUX),
            Target::X86_64KrumpyOs => Some(&ELF_KRUMPYOS),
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
