# Short-Circuit Evaluation

Inside the boolean condition of an `if`, `elsif`, `while`, or `until` statement, the logical operators `and` and `or` use **short-circuit evaluation**:

- **`A and B`:** if `A` evaluates to false (`0`), `B` is skipped and the expression evaluates to `0`.
- **`A or B`:** if `A` evaluates to true (non-zero), `B` is skipped and the expression evaluates to `1`.

This lets you guard potentially unsafe checks cleanly on a single line:

```euphoria
if x != 0 and 1 / x > 10 then
    -- avoids division by zero when x = 0
end if

if length(s) > 1 and s[2] = target then
    -- avoids subscript out-of-bounds when length(s) < 2
end if

integer i = 1
while i <= length(s) and s[i] != 'a' and s[i] != 'A' do
    i += 1
end while
```

## Side-Effect Warnings

If the right-hand operand (`B`) calls a function that may have side effects (such as modifying a variable or performing I/O), Euphoria emits a `short_circuit` compile-time warning because the call might be skipped at runtime.

## Where Short-Circuiting Does *Not* Apply

Short-circuiting applies **only** inside decision-making conditions (`if`, `elsif`, `while`, `until`). Outside those contexts — such as assignments, expressions, or function arguments — both operands are always evaluated so element-wise sequence operations behave correctly:

```euphoria
-- Evaluates both sides; result is {1, 1, 1, 1, 1}
sequence flags = 1 or {1, 2, 3, 4, 5}
```
