# Assignment Statements

An **assignment statement** stores the value of an expression into a variable, subscript, or slice:

```euphoria
x = a + b
y[i] = y[i] + 1
y[i..j] = {1, 2, 3}
```

The previous value is discarded and its memory is automatically reclaimed by reference counting. Because variables of type `object` accept any value, assigning an atom to a variable that previously held a large sequence is valid and immediately frees the sequence (if no other references remain).

The `=` symbol is used for both assignment and equality testing without ambiguity because assignment is strictly a statement — it cannot appear inside an expression.

> [!TIP]
> **No dummy assignment needed:** In Euphoria MT, you can call a function as a standalone statement to discard its return value directly (e.g., `thread_join(tid)` instead of `{} = thread_join(tid)`).

## Compound Assignment (`op=`)

To update a variable, subscript, or slice in place, combine `=` with any of `+`, `-`, `*`, `/`, or `&`:

```text
left-hand-side op= expression
```

This is equivalent to `left-hand-side = left-hand-side op expression`, and is both cleaner and faster when the left-hand side contains nested subscripts or slices:

```euphoria
count += 1
galaxy[row][col][size] *= 10
accounts[start..finish] /= 10
name &= " MT"
```

> [!NOTE]
> Compound assignment (`op=`) cannot be used inside a variable declaration because the variable has not yet been assigned an initial value.
