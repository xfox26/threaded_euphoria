# Flow Control Statements

By default, statements execute sequentially from top to bottom. Euphoria provides the following keywords to alter control flow within loops, branches, and routines:

```euphoria
break   continue   entry   exit   goto   label   retry   return
```

## `exit` Statement

`exit` immediately leaves the innermost loop (`while`, `loop ... until`, or `for`) and resumes at the first statement after the loop:

```euphoria
for i = 1 to 100 do
    if a[i] = x then
        location = i
        exit
    end if
end for
```

To leave an enclosing loop, attach a [header label](#header-labels) to the target loop and pass that string literal to `exit`:

```euphoria
integer b = 0
for i = 1 to 20 label "main" do
    for j = 1 to 20 do
        b += i + j
        if b > 50 then
            b = 0
            exit "main"
        end if
    end for
end for
? b -- 0
```

You can also specify a numeric depth (`exit 2` exits two enclosing loops; `exit 0` exits all enclosing loops; `exit -1` exits the second-outermost loop), though explicit labels are safer during refactoring.

> [!TIP]
> Euphoria optimizes `while 1 do ... exit ... end while` into an unconditional loop with zero condition check at the top of each iteration.

## `break` Statement

`break` works like `exit`, except it applies to `if` and `switch` blocks instead of loops. It accepts the same optional label string or numeric depth:

```euphoria
if s[1] = 'E' then
    a = 3
    if s[2] = 'u' then
        b = 1
        if s[3] = 'p' then
            break 0 -- leave outermost if block
        end if
        a = 2
    end if
end if
```

## `continue` Statement

`continue` skips the remainder of the current loop iteration and proceeds directly to the next iteration (re-testing the condition for `while`/`loop`, or advancing and checking the index for `for`):

```euphoria
for i = 3 to 6 do
    ? i
    if i = 4 then
        puts(1, "(skip)\n")
        continue
    end if
    ? i * i
end for
```

`continue` also accepts an optional label string or depth (`continue "main"`).

## `retry` Statement

`retry` jumps back to the first statement of the current (or labeled) loop **without** re-evaluating the condition or incrementing a `for` loop variable. Always guard `retry` with a bounded counter or fallback `exit`:

```euphoria
integer errors = 0
for i = 1 to length(files_to_open) do
    integer fh = open(files_to_open[i], "rb")
    if fh = -1 then
        if errors > 5 then
            exit
        end if
        errors += 1
        retry
    end if
    file_handles[i] = fh
end for
```

## `with entry` / `entry`

Add `with entry` to a `while` or `loop` header and mark the initial entry point with `entry` to eliminate duplicate priming code before the loop:

```euphoria
public function find_all(object x, sequence source, integer from = 1)
    sequence ret = {}

    while from > 0 with entry do
        ret &= from
        from += 1
    entry
        from = find_from(x, source, from)
    end while

    return ret
end function
```

`entry` is not supported in `for` loops.

> [!NOTE]
> Pressing `Ctrl-C` interrupts an infinite loop under `eui`. Under console-less `euiw.exe` on Windows (if no console window exists), stop the process from Task Manager.

## `goto` and `label`

`goto "name"` transfers execution to a matching `label "name"` statement within the same routine (or at file top level). Label names are double-quoted string literals and may contain any characters.

```euphoria
label "cleanup"
-- finalize resources
```

- [Header labels](#header-labels) on `if`/`while`/`loop`/`switch` are **not** valid `goto` targets.
- Jumping into an inner scope may bypass variable initialization — prefer structured `exit`, `continue`, `break`, or `return` whenever possible.

## Header Labels

Attach a `label "name"` clause immediately before `then` or `do` on `if`, `switch`, `while`, `loop`, or `for` statements:

```euphoria
if n = 0 label "check" then
    -- ...
end if

while 1 with entry label "top" do
    -- ...
entry
    -- ...
end while

switch x label "dispatch" do
    -- ...
end switch
```

> [!IMPORTANT]
> When combining `with entry` and `label` on a loop header, **`with entry` must come before `label`**:
> - `while 1 with entry label "top" do` — valid
> - `while 1 label "top" with entry do` — syntax error
