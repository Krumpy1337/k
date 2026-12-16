use super::{CodegenError, Generator};

impl Generator {
    pub(super) fn call(&mut self, name: &str, arguments: usize) -> Result<(), CodegenError> {
        if arguments > self.abi.reg_arg_count() {
            return Err(CodegenError::new(
                "calls with more than six arguments are not supported",
            ));
        }
        for register in self.abi.arg_registers[..arguments].iter().rev() {
            self.output.push_str(&format!("  pop {register}\n"));
        }
        self.output
            .push_str(&format!("  call {name}\n  push rax\n"));
        Ok(())
    }
}
