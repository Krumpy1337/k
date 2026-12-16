//! Typed, stack-based intermediate representation.

#![deny(clippy::too_many_lines)]

mod layout;
mod lower_expr;
mod lower_stmt;
mod optimize;
mod types;
mod validate;

pub use layout::{ir_alignment, ir_size};
pub(crate) use types::is_signed;
pub use types::{
    BasicBlock, Instruction, IrFunction, IrType, Local, StructFieldLayout, StructLayout,
    TypedProgram,
};
pub use validate::{check_nesting_depth, validate, MAX_NESTING_DEPTH};

use crate::parser::Program;
use crate::sema;

pub fn lower(program: &Program) -> Result<TypedProgram, Vec<sema::SemanticError>> {
    check_nesting_depth(program).map_err(|error| vec![error])?;
    sema::check(program)?;
    let source = optimize::fold_constants(program);
    let structs = layout::build_struct_layouts(&source);
    let mut fn_returns = std::collections::BTreeMap::new();
    for ext in &source.extern_functions {
        fn_returns.insert(ext.name.clone(), types::ir_type(&ext.return_type));
    }
    for function in &source.functions {
        fn_returns.insert(function.name.clone(), types::ir_type(&function.return_type));
    }
    let functions = source
        .functions
        .iter()
        .map(|function| lower_stmt::lower_function(function, &structs, &fn_returns))
        .map(|(name, mut function)| {
            optimize::optimize_function(&mut function);
            (name, function)
        })
        .collect();
    let typed = TypedProgram { structs, functions };
    if let Err(validation_errors) = validate(&typed) {
        return Err(validation_errors
            .into_iter()
            .map(|message| sema::SemanticError {
                span: program.span,
                message,
            })
            .collect());
    }
    Ok(typed)
}

#[cfg(test)]
mod tests;
