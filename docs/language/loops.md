# Loop Statements

Euphoria provides three loop constructs: `while`, `loop ... until`, and `for`. All three accept optional [header labels](flow_control.md#header-labels) so `exit`, `continue`, and `retry` can target enclosing loops cleanly.

## `while` Statement

A `while` loop checks its condition **before** each iteration and repeats while it evaluates to non-zero (true). Conditions use [short-circuit evaluation](short_circuit.md).

```text
while <expr> [with entry] [label "<name>"] do
    <statements>
[entry
    <statements>]
end while
```

```euphoria
while x > 0 do
    a = a * 2
    x = x - 1
end while
```

Use `with entry` / `entry` to start the first iteration mid-body (for example, initializing a handle before testing it):

```euphoria
while sequence(line) with entry do
    process(line)
entry
    line = gets(handle)
end while
```

Labeled `while` loops allow targeting outer loops directly:

```euphoria
while 1 label "main" do
    integer res = func_a()
    if res > 5 then
        continue "main"
    end if
    for i = 1 to res do
        if i > limit then
            exit "main"
        end if
        work(i, res)
    end for
end while
```

## `loop ... until` Statement

A `loop ... until` statement tests its condition **after** the body completes, so the body executes at least once:

```text
loop [with entry] [label "<name>"] do
    <statements>
    until <expr>
end loop
```

```euphoria
loop do
    a = a * 2
    x = x - 1
    until x <= 0
end loop
```

```euphoria
loop with entry label "gonext" do
    a = a * 2
    y += 1
    if y = 7 then
        continue "gonext"
    end if
entry
    x = x - 1
    until x <= 0
end loop
```

## `for` Statement

A `for` loop iterates a fixed numeric range with an automatically declared, read-only loop variable:

```text
for <loopvar> = <start_expr> to <end_expr> [by <delta>] [label "<name>"] do
    <statements>
end for
```

```euphoria
for i = 1 to 10 do
    ? i
end for

for i = 10.0 to 20.5 by 0.3 do
    for j = 20 to 10 by -2 do
        ? {i, j}
    end for
end for
```

Key rules:

- The loop variable is scoped exclusively to the `for` block and cannot be assigned inside the loop body. Copy it to another variable if you need its value after the loop ends.
- Start, end, and step values must be atoms and are evaluated **once** when entering the loop.
- The default step (`by`) is `+1`.

> [!NOTE]
> Fractional increments like `0.1` or `0.3` cannot be represented exactly in binary IEEE 754 floating point, so accumulated rounding error can affect the final iteration (for example, `floor(0.1 * 10)` is `1`, whereas summing `0.1` ten times may fall slightly below `1.0`). Prefer integer loop counters and scale inside the body when exact step counts matter.
