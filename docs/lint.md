# `k lint` rules

`k lint` checks a K program against eight rules adapted from the Power of 10. The compiler in `src/compiler/` follows them. `main.k` imports every compiler module, so one file lints the whole compiler:

```sh
k lint src/compiler/main.k
```

## How `k lint` reads a program

`k lint` takes every source file of one program. It parses the files and checks them together, the same way `k check` does. A parse error or a type error stops the run, and `k lint` prints that error instead of rule violations.

Each violation is one line on stderr:

```text
<file>:<line>: error: <message>; <fix>
```

The exit status is 0 when the program has no violations, and 1 when it has a violation or a front-end error. On success, `k lint` prints `ok: <file>` for each file. Violations are sorted by file, then line.

## Rule 1. A function body has at most 60 lines

`k lint` counts the lines from the line of the opening `{` through the line of the closing `}` of the body. The signature line is not counted unless the `{` is on it. Blank lines and comment lines count. The violation points at the function signature.

## Rule 2. The call graph has no cycle

A call from function `f` to function `g` is an edge `f -> g` when `g` is defined in the program. Calls to `extern` functions and to builtins add no edge. A cycle of any length is a violation, so the rule bans direct recursion and mutual recursion.

The message is `call graph cycle (recursion forbidden)`, at a function that `k lint` could not order because of a cycle.

## Rule 3. Block nesting depth is at most 3

The function body has depth 0. Each `if` block, `else` block, loop body, and bare `{ }` block adds 1 to the depth of the block around it. `k lint` reports the first block deeper than 3 in each function, at the line of its `{`.

## Rule 4. No call discards a non-void result

A statement that is only a call is a violation when the callee returns a value. Bind the result with `let` and check it. The rule uses the declared return type of functions, `extern` declarations, and the non-void builtins `inb`, `rdmsr`, and `read_cr0` through `read_cr4`.

## Rule 5. Only `main` calls `k_rt_reserve`

A call to `k_rt_reserve` in any function except `main` is a violation. The rule does not count how many times `main` calls it. The runtime stops the program on a second call.

## Rule 6. Every `while` is a fuel loop

A fuel loop has this form:

```k
while (steps < <bound>) {
	steps = steps + 1;
	if (<done>) {
		return <value>;
	}
	<rest of the body>
}
<fuel-exhausted report>
```

`k lint` checks these parts, and reports each part that fails at the line of the `while`:

- The condition is `<counter> < <bound>`, where `<counter>` is a variable name.
- `<bound>` is one of three forms. It is a parameter of the enclosing function, a call to a function defined in a file named `limits.k`, or a field access that ends in `.len` or `.cap`.
- The first statement of the body is `<counter> = <counter> + 1;` or `<counter> += 1;` (for example `steps += 1;`). Any other step, such as `steps += 2;`, is rejected with `increment counter by 1`.
- The second statement of the body is an `if` with no `else`, and its block ends in a `return`.
- The statement right after the loop is a call statement, or a `return` whose value is a call.

Rule 6 checks syntax only. It is a syntactic bound, not a termination proof. It proves that the loop runs at most `<bound>` times when nothing else writes `<counter>` and nothing in the body changes `<bound>`. `k lint` does not check either of those conditions. A limits function can also return any number.

The last check confirms that a call follows the loop. It does not confirm that the call reports the step limit. Review the code after each loop for the `error: <phase> step limit <n> exceeded` diagnostic.

## Rule 7. The bound of a range loop is fixed

In `for (i in start..bound)`, `bound` must be an integer constant or one of the three bound forms from rule 6. It may also be one of those forms plus, minus, or times another operand.

## Rule 8. Functions have guards

`k lint` counts the asserts in the program, and the `if` blocks at depth 0 that end in `return` and have no `else`. The total must be at least twice the number of non-trivial functions. A function is non-trivial when its body has more than 15 lines. The rule covers the whole program, so `k lint` reports it once, at the first non-trivial function.
