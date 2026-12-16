use std::path::PathBuf;
use std::process::{Command, Output};

fn fixture(name: &str) -> String {
    PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("tests/lint")
        .join(name)
        .to_string_lossy()
        .into_owned()
}

fn lint(names: &[&str]) -> Output {
    Command::new(env!("CARGO_BIN_EXE_k"))
        .arg("lint")
        .args(names.iter().map(|name| fixture(name)))
        .output()
        .expect("k binary runs")
}

fn assert_rejected(name: &str, expected: &[&str]) {
    let output = lint(&[name]);
    let stderr = String::from_utf8_lossy(&output.stderr);
    assert_eq!(output.status.code(), Some(1), "stderr:\n{stderr}");
    for message in expected {
        assert!(
            stderr.contains(message),
            "missing `{message}` in stderr:\n{stderr}"
        );
    }
}

#[test]
fn accepts_fuel_loops_bounded_by_parameter_limits_call_and_len() {
    let output = lint(&["limits.k", "fuel_loop_ok.k"]);
    let stderr = String::from_utf8_lossy(&output.stderr);
    assert_eq!(output.status.code(), Some(0), "stderr:\n{stderr}");
    assert!(String::from_utf8_lossy(&output.stdout).contains("ok: "));
}

#[test]
fn rejects_function_body_over_60_lines() {
    assert_rejected(
        "lint_function_length.k",
        &["lint_function_length.k:1: error: function `main` body is 63 lines, over the limit of 60"],
    );
}

#[test]
fn rejects_direct_and_mutual_recursion_with_cycle_path() {
    assert_rejected(
        "lint_recursion.k",
        &[
            "lint_recursion.k:1: error: call graph cycle is_even -> is_odd -> is_even",
            "lint_recursion.k:17: error: call graph cycle countdown -> countdown",
        ],
    );
}

#[test]
fn rejects_block_nesting_deeper_than_3() {
    assert_rejected(
        "lint_nesting.k",
        &["lint_nesting.k:6: error: block nesting depth 4 exceeds 3"],
    );
}

#[test]
fn rejects_discarded_non_void_call() {
    assert_rejected(
        "lint_discarded_call.k",
        &["lint_discarded_call.k:6: error: result of non-void call `compute` is discarded"],
    );
}

#[test]
fn rejects_k_rt_reserve_outside_main() {
    assert_rejected(
        "lint_reserve_outside_main.k",
        &["lint_reserve_outside_main.k:4: error: `k_rt_reserve` is called from `make_arena`"],
    );
}

#[test]
fn rejects_each_broken_part_of_the_fuel_loop_form() {
    assert_rejected(
        "lint_fuel_loop.k",
        &[
            "lint_fuel_loop.k:7: error: fuel loop bound must be a parameter",
            "lint_fuel_loop.k:19: error: fuel loop must start with `steps = steps + 1;`",
            "lint_fuel_loop.k:32: error: fuel loop's second statement must be `if (<done>) { return ...; }`",
            "lint_fuel_loop.k:42: error: fuel loop must be followed by a call that reports",
        ],
    );
}
