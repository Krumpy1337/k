use std::collections::{HashMap, HashSet, VecDeque};
use std::fmt;
use std::path::Path;

use crate::driver::{combine_programs, CompileError};
use crate::lexer::Span;
use crate::parser::{self, BinaryOperator, Block, Expression, Function, Statement, Type};

const MAX_BODY_LINES: usize = 60;
const MAX_BLOCK_DEPTH: usize = 3;
const RESERVE: &str = "k_rt_reserve";
const LIMITS_FILE: &str = "limits.k";
const NON_VOID_BUILTINS: [&str; 6] = [
    "inb", "read_cr0", "read_cr2", "read_cr3", "read_cr4", "rdmsr",
];

pub struct SourceFile {
    pub path: String,
    pub source: String,
}

#[derive(Debug, Eq, Ord, PartialEq, PartialOrd)]
pub struct Violation {
    pub path: String,
    pub line: usize,
    pub message: String,
}

impl fmt::Display for Violation {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(
            formatter,
            "{}:{}: error: {}",
            self.path, self.line, self.message
        )
    }
}

/// Parse and check `files` as one program, then return every rule violation sorted by path, then line.
pub fn lint(files: &[SourceFile]) -> Result<Vec<Violation>, CompileError> {
    let programs = files
        .iter()
        .map(|file| parser::parse(&file.source).map_err(CompileError::Parse))
        .collect::<Result<Vec<_>, _>>()?;
    let combined = combine_programs(&programs)?;
    crate::sema::check(&combined).map_err(CompileError::Semantic)?;

    let mut non_void = combined
        .functions
        .iter()
        .filter(|function| function.return_type != Type::Void)
        .map(|function| function.name.as_str())
        .chain(
            combined
                .extern_functions
                .iter()
                .filter(|function| function.return_type != Type::Void)
                .map(|function| function.name.as_str()),
        )
        .collect::<HashSet<_>>();
    non_void.extend(NON_VOID_BUILTINS);
    let limits = files
        .iter()
        .zip(&programs)
        .filter(|(file, _)| Path::new(&file.path).file_name() == Some(LIMITS_FILE.as_ref()))
        .flat_map(|(_, program)| program.functions.iter().map(|f| f.name.as_str()))
        .collect::<HashSet<_>>();

    let mut violations = Vec::new();
    let mut graph = Vec::new();
    for (file, program) in files.iter().zip(&programs) {
        for function in &program.functions {
            let mut checker = FunctionLint {
                file,
                function,
                non_void: &non_void,
                limits: &limits,
                callees: Vec::new(),
                too_deep: false,
                violations: Vec::new(),
            };
            checker.run();
            violations.append(&mut checker.violations);
            graph.push((file, function, checker.callees));
        }
    }
    report_cycles(&graph, &mut violations);
    violations.sort();
    Ok(violations)
}

struct FunctionLint<'a> {
    file: &'a SourceFile,
    function: &'a Function,
    non_void: &'a HashSet<&'a str>,
    limits: &'a HashSet<&'a str>,
    callees: Vec<&'a str>,
    too_deep: bool,
    violations: Vec<Violation>,
}

impl<'a> FunctionLint<'a> {
    fn run(&mut self) {
        let body = &self.function.body;
        let lines = line_of(&self.file.source, body.span.end - 1)
            - line_of(&self.file.source, body.span.start)
            + 1;
        if lines > MAX_BODY_LINES {
            self.report(
                self.function.span,
                format!(
                    "function `{}` body is {lines} lines, over the limit of {MAX_BODY_LINES}; split it into helper functions",
                    self.function.name
                ),
            );
        }
        self.block(body, 0);
    }

    fn report(&mut self, span: Span, message: String) {
        self.violations.push(Violation {
            path: self.file.path.clone(),
            line: line_of(&self.file.source, span.start),
            message,
        });
    }

    fn block(&mut self, block: &'a Block, depth: usize) {
        if depth > MAX_BLOCK_DEPTH && !self.too_deep {
            self.too_deep = true;
            self.report(
                block.span,
                format!(
                    "block nesting depth {depth} exceeds {MAX_BLOCK_DEPTH}; move the inner block into a helper function"
                ),
            );
        }
        for (index, statement) in block.statements.iter().enumerate() {
            self.statement(statement, block.statements.get(index + 1), depth);
        }
    }

    fn statement(&mut self, statement: &'a Statement, next: Option<&Statement>, depth: usize) {
        match statement {
            Statement::Let { value, .. } => self.expression(value),
            Statement::Declare { .. } => {}
            Statement::Assign { target, value, .. } => {
                self.expression(target);
                self.expression(value);
            }
            Statement::Return { value, .. } => {
                if let Some(value) = value {
                    self.expression(value);
                }
            }
            Statement::If {
                condition,
                then_branch,
                else_branch,
                ..
            } => {
                self.expression(condition);
                self.block(then_branch, depth + 1);
                if let Some(else_branch) = else_branch {
                    self.block(else_branch, depth + 1);
                }
            }
            Statement::While {
                condition,
                body,
                span,
            } => {
                self.expression(condition);
                self.fuel_loop(condition, body, *span, next);
                self.block(body, depth + 1);
            }
            Statement::Block(block) => self.block(block, depth + 1),
            Statement::Expression { expression, span } => {
                if let Some(name) = called_name(expression) {
                    if self.non_void.contains(name) {
                        self.report(
                            *span,
                            format!(
                                "result of non-void call `{name}` is discarded; bind it with `let` and check it"
                            ),
                        );
                    }
                }
                self.expression(expression);
            }
        }
    }

    fn expression(&mut self, expression: &'a Expression) {
        match expression {
            Expression::Integer { .. }
            | Expression::Character { .. }
            | Expression::String { .. }
            | Expression::Boolean { .. }
            | Expression::Name { .. } => {}
            Expression::Unary { operand, .. } | Expression::Cast { operand, .. } => {
                self.expression(operand)
            }
            Expression::Binary { left, right, .. } => {
                self.expression(left);
                self.expression(right);
            }
            Expression::Index { base, index, .. } => {
                self.expression(base);
                self.expression(index);
            }
            Expression::Field { base, .. } => self.expression(base),
            Expression::Call {
                callee,
                arguments,
                span,
            } => {
                if let Expression::Name { value, .. } = callee.as_ref() {
                    self.call(value, *span);
                }
                self.expression(callee);
                for argument in arguments {
                    self.expression(argument);
                }
            }
        }
    }

    fn call(&mut self, name: &'a str, span: Span) {
        if !self.callees.contains(&name) {
            self.callees.push(name);
        }
        if name == RESERVE && self.function.name != "main" {
            self.report(
                span,
                format!(
                    "`{RESERVE}` is called from `{}`; call it once from `main` and pass the base down",
                    self.function.name
                ),
            );
        }
    }

    fn fuel_loop(
        &mut self,
        condition: &Expression,
        body: &Block,
        span: Span,
        next: Option<&Statement>,
    ) {
        let Expression::Binary {
            left,
            operator: BinaryOperator::Less,
            right,
            ..
        } = condition
        else {
            self.report(span, "fuel loop condition must be `<counter> < <bound>`; rewrite the loop as a fuel loop".to_string());
            return;
        };
        let Expression::Name { value: counter, .. } = left.as_ref() else {
            self.report(span, "fuel loop condition must compare a counter variable: `<counter> < <bound>`; rewrite the loop as a fuel loop".to_string());
            return;
        };
        if !self.is_bound(right) {
            self.report(span, "fuel loop bound must be a parameter, a limits.k call, or a `.len`/`.cap` field; move the constant into a limits.k function".to_string());
        }
        if !body
            .statements
            .first()
            .is_some_and(|first| is_increment(first, counter))
        {
            self.report(
                span,
                format!(
                    "fuel loop must start with `{counter} = {counter} + 1;`; make the increment the first statement"
                ),
            );
        }
        if !body.statements.get(1).is_some_and(is_early_return) {
            self.report(span, "fuel loop's second statement must be `if (<done>) { return ...; }`; put the real exit test there".to_string());
        }
        if !next.is_some_and(is_report) {
            self.report(span, "fuel loop must be followed by a call that reports the exhausted step limit; add the fuel-exhausted diagnostic after the loop".to_string());
        }
    }

    fn is_bound(&self, bound: &Expression) -> bool {
        match bound {
            Expression::Name { value, .. } => self
                .function
                .parameters
                .iter()
                .any(|parameter| &parameter.name == value),
            Expression::Field { field, .. } => field == "len" || field == "cap",
            _ => called_name(bound).is_some_and(|name| self.limits.contains(name)),
        }
    }
}

fn called_name(expression: &Expression) -> Option<&str> {
    let Expression::Call { callee, .. } = expression else {
        return None;
    };
    match callee.as_ref() {
        Expression::Name { value, .. } => Some(value),
        _ => None,
    }
}

fn is_increment(statement: &Statement, counter: &str) -> bool {
    let Statement::Assign { target, value, .. } = statement else {
        return false;
    };
    let Expression::Binary {
        left,
        operator: BinaryOperator::Add,
        right,
        ..
    } = value
    else {
        return false;
    };
    is_name(target, counter)
        && is_name(left, counter)
        && matches!(right.as_ref(), Expression::Integer { value, .. } if value == "1")
}

fn is_name(expression: &Expression, name: &str) -> bool {
    matches!(expression, Expression::Name { value, .. } if value == name)
}

fn is_early_return(statement: &Statement) -> bool {
    matches!(
        statement,
        Statement::If { then_branch, else_branch: None, .. }
            if matches!(then_branch.statements.last(), Some(Statement::Return { .. }))
    )
}

fn is_report(statement: &Statement) -> bool {
    match statement {
        Statement::Expression { expression, .. } => called_name(expression).is_some(),
        Statement::Return {
            value: Some(value), ..
        } => called_name(value).is_some(),
        _ => false,
    }
}

fn report_cycles(graph: &[(&SourceFile, &Function, Vec<&str>)], violations: &mut Vec<Violation>) {
    let edges = graph
        .iter()
        .map(|(_, function, callees)| (function.name.as_str(), callees.as_slice()))
        .collect::<HashMap<_, _>>();
    let mut reported = HashSet::new();
    for (file, function, _) in graph {
        let Some(cycle) = shortest_cycle(&edges, function.name.as_str()) else {
            continue;
        };
        let mut members = cycle[1..].to_vec();
        members.sort_unstable();
        if !reported.insert(members) {
            continue;
        }
        violations.push(Violation {
            path: file.path.clone(),
            line: line_of(&file.source, function.span.start),
            message: format!(
                "call graph cycle {}; replace the recursion with an explicit work stack",
                cycle.join(" -> ")
            ),
        });
    }
}

fn shortest_cycle<'a>(
    edges: &HashMap<&'a str, &[&'a str]>,
    start: &'a str,
) -> Option<Vec<&'a str>> {
    let mut parent = HashMap::new();
    let mut queue = VecDeque::from([start]);
    while let Some(node) = queue.pop_front() {
        for &callee in edges[node] {
            if callee == start {
                let mut path = vec![node];
                let mut cursor = node;
                while let Some(&previous) = parent.get(cursor) {
                    path.push(previous);
                    cursor = previous;
                }
                path.reverse();
                path.push(start);
                return Some(path);
            }
            if edges.contains_key(callee) && !parent.contains_key(callee) {
                parent.insert(callee, node);
                queue.push_back(callee);
            }
        }
    }
    None
}

fn line_of(source: &str, offset: usize) -> usize {
    source[..offset].matches('\n').count() + 1
}
