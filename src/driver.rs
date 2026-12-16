//! Host-independent compiler orchestration.

use std::fmt;

use crate::{codegen, parser, sema, target::Target};

#[derive(Clone, Debug, Eq, PartialEq)]
pub enum CompileError {
    Parse(parser::ParseError),
    Semantic(Vec<sema::SemanticError>),
    Codegen(codegen::CodegenError),
    UnsupportedTarget(Target),
}

impl fmt::Display for CompileError {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Parse(error) => error.fmt(formatter),
            Self::Semantic(errors) => {
                for (index, error) in errors.iter().enumerate() {
                    if index != 0 {
                        writeln!(formatter)?;
                    }
                    error.fmt(formatter)?;
                }
                Ok(())
            }
            Self::Codegen(error) => error.fmt(formatter),
            Self::UnsupportedTarget(target) => {
                write!(formatter, "target `{}` is not implemented", target.name())
            }
        }
    }
}

/// Compile one complete K source buffer into deterministic target assembly.
pub fn compile_source(source: &str) -> Result<String, CompileError> {
    compile_source_for_target(source, Target::default())
}

/// Compile one complete K source buffer for an explicit target.
pub fn compile_source_for_target(source: &str, target: Target) -> Result<String, CompileError> {
    compile_sources_for_target(&[source], target)
}

/// Compile multiple K source buffers together into deterministic target assembly.
pub fn compile_sources(sources: &[&str]) -> Result<String, CompileError> {
    compile_sources_for_target(sources, Target::default())
}

/// Compile multiple K source buffers together for an explicit target.
pub fn compile_sources_for_target(
    sources: &[&str],
    target: Target,
) -> Result<String, CompileError> {
    if !target.is_implemented() {
        return Err(CompileError::UnsupportedTarget(target));
    }
    let mut parsed_programs = Vec::with_capacity(sources.len());
    for source in sources {
        let program = parser::parse(source).map_err(CompileError::Parse)?;
        parsed_programs.push(program);
    }
    let combined = combine_programs(&parsed_programs)?;
    sema::check(&combined).map_err(CompileError::Semantic)?;
    codegen::emit_for_target(&combined, target).map_err(CompileError::Codegen)
}

/// Combine multiple parsed K programs into a single compilation unit in deterministic order.
pub fn combine_programs(programs: &[parser::Program]) -> Result<parser::Program, CompileError> {
    if programs.is_empty() {
        return Ok(parser::Program {
            structs: Vec::new(),
            extern_functions: Vec::new(),
            functions: Vec::new(),
            span: crate::lexer::Span::new(0, 0),
        });
    }
    if programs.len() == 1 {
        return Ok(programs[0].clone());
    }

    let mut structs: Vec<parser::StructDefinition> = Vec::new();
    let mut extern_functions = Vec::new();
    let mut extern_names = std::collections::HashSet::new();
    let mut functions = Vec::new();
    let mut function_names = std::collections::HashSet::new();

    for program in programs {
        let from_earlier_files = structs.len();
        for (index, struct_def) in program.structs.iter().enumerate() {
            let repeated_in_file = program.structs[..index]
                .iter()
                .any(|earlier| earlier.name == struct_def.name);
            match structs[..from_earlier_files]
                .iter()
                .find(|seen| seen.name == struct_def.name)
            {
                None => structs.push(struct_def.clone()),
                Some(seen) if same_fields(seen, struct_def) && !repeated_in_file => {}
                Some(seen) if same_fields(seen, struct_def) => structs.push(struct_def.clone()),
                Some(_) => {
                    return Err(CompileError::Semantic(vec![sema::SemanticError {
                        span: struct_def.span,
                        message: format!(
                            "struct `{}` is redeclared with different fields in multi-file compilation",
                            struct_def.name
                        ),
                    }]));
                }
            }
        }

        for func in &program.functions {
            if !function_names.insert(func.name.clone()) {
                return Err(CompileError::Semantic(vec![sema::SemanticError {
                    span: func.span,
                    message: format!(
                        "duplicate function `{}` in multi-file compilation",
                        func.name
                    ),
                }]));
            }
            functions.push(func.clone());
        }

        for extern_func in &program.extern_functions {
            if !extern_names.contains(&extern_func.name) {
                extern_names.insert(extern_func.name.clone());
                extern_functions.push(extern_func.clone());
            }
        }
    }

    // Filter out extern declarations if a concrete definition is provided
    extern_functions.retain(|ext| !function_names.contains(&ext.name));

    let span = crate::lexer::Span::new(
        programs.first().unwrap().span.start,
        programs.last().unwrap().span.end,
    );

    Ok(parser::Program {
        structs,
        extern_functions,
        functions,
        span,
    })
}

fn same_fields(left: &parser::StructDefinition, right: &parser::StructDefinition) -> bool {
    left.fields.len() == right.fields.len()
        && left
            .fields
            .iter()
            .zip(&right.fields)
            .all(|(a, b)| a.name == b.name && a.ty == b.ty)
}

#[cfg(test)]
mod tests {
    use super::{compile_source, compile_source_for_target, CompileError};
    use crate::target::Target;

    #[test]
    fn compiles_source_without_filesystem_access() {
        let assembly = compile_source("int main() { return 42; }").unwrap();
        assert!(assembly.contains(".globl main"));
    }

    #[test]
    fn compiles_arithmetic_program_through_the_complete_pipeline() {
        let source = "int main() { let answer = 20 + 22; return answer; }";
        let assembly = compile_source_for_target(source, Target::X86_64KrumpyOs).unwrap();

        let constant = assembly
            .find("  push 42\n")
            .expect("constant folding should emit the arithmetic result");
        let store = assembly
            .find("  mov QWORD PTR [rbp-8], rax\n")
            .expect("the let binding should store its value");
        let load = assembly
            .find("  mov rax, QWORD PTR [rbp-8]\n")
            .expect("the return should load the local value");
        let return_value = assembly[load..]
            .find("  pop rax\n")
            .map(|offset| load + offset)
            .expect("the return should consume the stack value");

        assert!(constant < store);
        assert!(store < load);
        assert!(load < return_value);
        assert!(!assembly.contains(".globl _start"));
    }

    #[test]
    fn returns_structured_diagnostics() {
        let error = compile_source("int main() { return missing; }").unwrap_err();
        assert!(matches!(error, CompileError::Semantic(_)));
        assert!(error.to_string().contains("undefined name"));
    }

    #[test]
    fn rejects_unimplemented_targets_before_codegen() {
        let error = compile_source_for_target("int main() { return 0; }", Target::Aarch64KrumpyOs)
            .unwrap_err();
        assert!(matches!(
            error,
            CompileError::UnsupportedTarget(Target::Aarch64KrumpyOs)
        ));
    }

    #[test]
    fn compiles_the_shared_lexer_conformance_fixture() {
        let source = include_str!("../compiler/lexer_conformance.k");
        let assembly = compile_source(source).expect("lexer conformance fixture should compile");
        assert!(assembly.contains(".globl main"));
    }

    #[test]
    fn compiles_the_k_hello_world_program() {
        let source = include_str!("../compiler/hello.k");
        let assembly = compile_source(source).expect("hello world should compile");
        assert!(assembly.contains("mov rax, 1"));
        assert!(assembly.contains(".byte 72, 101, 108, 108, 111"));
    }

    #[test]
    fn compiles_multi_file_program_reproducibly() {
        let file1 = "struct Point { int x; int y; } extern int get_y(struct Point* p); int get_x(struct Point* p) { return p.x; }";
        let file2 = "struct Point { int x; int y; } int get_y(struct Point* p) { return p.y; } int main() { struct Point pt; pt.x = 10; pt.y = 20; return get_x(&pt) + get_y(&pt); }";
        let assembly =
            super::compile_sources(&[file1, file2]).expect("multi-file compilation should succeed");
        assert!(assembly.contains(".globl get_x"));
        assert!(assembly.contains(".globl get_y"));
        assert!(assembly.contains(".globl main"));
    }

    #[test]
    fn rejects_conflicting_struct_redeclaration_across_files() {
        let file1 = "struct Point { int x; int y; } int main() { return 0; }";
        let file2 = "struct Point { int x; u8 y; }";
        let error = super::compile_sources(&[file1, file2]).unwrap_err();
        assert!(matches!(error, CompileError::Semantic(_)));
        assert_eq!(
            error.to_string(),
            "type error at 0..29: struct `Point` is redeclared with different fields in multi-file compilation"
        );
    }

    #[test]
    fn rejects_identical_struct_repeated_in_one_file_with_or_without_other_files() {
        let repeated = "struct P { int a; } struct P { int a; } int main() { return 0; }";
        let other = "int helper() { return 1; }";
        let alone = super::compile_sources(&[repeated]).unwrap_err();
        let combined = super::compile_sources(&[repeated, other]).unwrap_err();
        assert!(alone.to_string().contains("duplicate struct `P`"));
        assert_eq!(alone, combined);
    }

    #[test]
    fn rejects_identical_struct_repeated_in_a_later_file() {
        let first = "struct P { int a; } int main() { return 0; }";
        let second = "struct P { int a; } struct P { int a; }";
        let error = super::compile_sources(&[first, second]).unwrap_err();
        assert!(error.to_string().contains("duplicate struct `P`"));
    }

    #[test]
    fn rejects_long_operator_chains_without_overflowing_the_stack() {
        let terms = vec!["1"; 100_000].join(" + ");
        let error = compile_source(&format!("int main() {{ return {terms}; }}")).unwrap_err();
        assert!(matches!(error, CompileError::Parse(_)));
        assert!(error
            .to_string()
            .contains("nesting depth exceeds the limit"));
    }

    #[test]
    fn compiles_compiler_modules_via_multi_file() {
        let manifest = include_str!("../compiler/sources.txt");
        let files: Vec<String> = manifest
            .lines()
            .map(str::trim)
            .filter(|line| !line.is_empty())
            .map(|rel| std::fs::read_to_string(rel).expect("compiler source listed in sources.txt"))
            .collect();
        let refs: Vec<&str> = files.iter().map(String::as_str).collect();
        let assembly =
            super::compile_sources(&refs).expect("multi-file compiler should compile");
        assert!(assembly.contains(".globl lex_file"));
        assert!(assembly.contains(".globl cli_run"));
        assert!(assembly.contains(".globl main"));
    }
}
