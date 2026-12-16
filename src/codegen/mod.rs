//! x86-64 code generation from K's typed IR.

#![deny(clippy::too_many_lines)]

mod abi;
mod call;
mod data;
mod expr;
mod format;
mod frame;
mod intrinsics;
mod stmt;

use std::collections::BTreeMap;
use std::fmt;

pub use abi::Abi;
pub use format::Format;

use crate::ir::TypedProgram;
use crate::parser::Program;
use crate::target::Target;

#[derive(Clone, Debug, Eq, PartialEq)]
pub struct CodegenError {
    pub message: String,
}

impl CodegenError {
    fn new(message: &str) -> Self {
        Self {
            message: message.to_owned(),
        }
    }
}

impl fmt::Display for CodegenError {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(formatter, "code generation error: {}", self.message)
    }
}

pub fn emit(program: &Program) -> Result<String, CodegenError> {
    emit_for_target(program, Target::default())
}

pub fn emit_for_target(program: &Program, target: Target) -> Result<String, CodegenError> {
    let typed = crate::ir::lower(program).map_err(|errors| CodegenError {
        message: errors
            .into_iter()
            .map(|error| error.to_string())
            .collect::<Vec<_>>()
            .join("\n"),
    })?;
    emit_typed_for_target(&typed, target)
}

pub fn emit_typed(program: &TypedProgram) -> Result<String, CodegenError> {
    emit_typed_for_target(program, Target::default())
}

pub fn emit_typed_for_target(
    program: &TypedProgram,
    target: Target,
) -> Result<String, CodegenError> {
    let (Some(abi), Some(format)) = (Abi::for_target(target), Format::for_target(target)) else {
        return Err(CodegenError {
            message: format!("target `{}` is not implemented", target.name()),
        });
    };
    let mut generator = Generator {
        output: String::from(format.header),
        rodata: String::new(),
        label: 0,
        struct_sizes: program
            .structs
            .iter()
            .map(|(name, layout)| (name.clone(), layout.size))
            .collect(),
        target,
        abi,
        format,
    };
    for (name, function) in &program.functions {
        generator.function(name, function)?;
    }
    if let Some(entry_stub) = format.entry_stub {
        if program.functions.iter().any(|(name, _)| name == "main") {
            generator.output.push_str(entry_stub);
        }
    }
    if generator.rodata.is_empty() {
        Ok(generator.output)
    } else {
        Ok(format!(
            "{}\n{}\n{}",
            generator.output, format.rodata_section, generator.rodata
        ))
    }
}

struct Generator {
    output: String,
    rodata: String,
    label: usize,
    struct_sizes: BTreeMap<String, i64>,
    target: Target,
    abi: &'static Abi,
    format: &'static Format,
}

impl Generator {
    fn fresh_label(&mut self, prefix: &str) -> String {
        let label = format!(".L{prefix}_{}", self.label);
        self.label += 1;
        label
    }
}

#[cfg(test)]
mod tests;
