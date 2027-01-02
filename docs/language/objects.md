# Language Definition & Objects

All data **objects** in Euphoria MT are either **atoms** or **sequences**:

- An **atom** is a single numeric value (an integer or an IEEE 754 double-precision floating-point number).
- A **sequence** is an ordered, **1-based** collection of zero or more objects (atoms or nested sequences). A sequence can hold any mixture of types and grows or shrinks dynamically.

```text
          object
           /  \
          /    \
        atom  sequence
```

> [!IMPORTANT]
> **Value & copy-on-write (COW) semantics:** Assigning one sequence to another (`b = a`) or passing a sequence to a routine behaves as a value copy, yet Euphoria shares the underlying memory via reference counting and only copies when mutated. Each native OS thread in Euphoria MT maintains its own isolated heap, so COW mutations never race across threads.

## Atoms and Number Literals

Atoms represent integers and floating-point values from roughly `-1e308` to `+1e308` with 15–17 decimal digits of IEEE 754 precision. Integer-valued atoms within the platform's immediate word range (**31-bit signed** on 32-bit platforms, **63-bit signed** on 64-bit platforms) are stored unboxed for speed; larger or fractional values promote automatically to floating-point doubles.

```euphoria
-- atoms
0
1000
98.6
-1e6
23_100_000

-- sequences
{2, 3, 5, 7, 11, 13, 17, 19}
{1, 2, {3, 3, 3}, 4, {5, {6}}}
{{"jon", "smith"}, 52389, 97.25}
{} -- empty sequence (length 0)
```

### Numeric Bases

Integer literals default to base 10, or accept a 2-character prefix:

| Prefix | Base | Example | Decimal Value |
| :--- | :--- | :--- | :--- |
| `0b` | Binary (base 2) | `0b101` | `5` |
| `0t` | Octal (base 8) | `0t101` | `65` |
| `0d` | Decimal (base 10) | `0d101` | `101` |
| `0x` | Hexadecimal (base 16) | `0x101` | `257` |
| `#` | Hexadecimal (base 16) | `#FE` | `254` |

Hexadecimal literals are always non-negative unless preceded by `-` (for example, `#FFFFFFFF` is `4294967295`, not `-1`).

Underscores (`_`) may be placed anywhere inside numeric literals as visual separators:

```euphoria
atom big = 32_873_787
atom salary = 56_110.66
integer flags = #0323_F3CD
integer bits = 0b11_00010_1
```

## Sequences

Sequences are constructed with brace brackets `{}` and may be nested to any depth. Elements can be arbitrary expressions evaluated at runtime, and a trailing `$` sentinel is allowed to make editing multi-line lists convenient:

```euphoria
sequence s1 = {10, 20, 30, $}
sequence s2 = {10, 20, 30}
-- equal(s1, s2) is 1 (true)

sequence mixed = {x + 6, 9, y * w + 2, sin(0.5)}
```

### Character Strings and Characters

A string in Euphoria is simply a `sequence` of character codes (integers). `"ABCDEFG"` is identical to `{65, 66, 67, 68, 69, 70, 71}`, and `""` is identical to `{}`.

An individual character written in single quotes (`'B'`) is an **atom** (`66`), not a 1-element sequence (`"B"` / `{66}`).

#### Double-Quoted Strings

Single-line strings delimited by `"..."` cannot contain raw tabs, newlines, or unescaped double quotes. Use escape sequences instead:

| Escape | Meaning |
| :--- | :--- |
| `\n` | Newline |
| `\r` | Carriage return |
| `\t` | Tab |
| `\\` | Backslash |
| `\"` | Double quote |
| `\'` | Single quote |
| `\0` | NUL byte (`0`) |
| `\e`, `\E` | Escape (`27`) |
| `\b...` | Binary value (1 or more binary digits; delimit with space inside strings) |
| `\xhh` | 2-hex-digit code point (e.g., `"\x5F"` → `{95}`) |
| `\uhhhh` | 4-hex-digit code point (e.g., `"\u2A7C"` → `{10876}`) |
| `\Uhhhhhhhh` | 8-hex-digit code point (e.g., `"\U8123_FEDC"` → `{2166619868}`) |

Underscores are accepted inside `\b`, `\x`, `\u`, and `\U` escapes for readability.

```euphoria
"Bill said\n\t\"This is a back-slash \\ character\".\n"
```

> [!WARNING]
> **NUL-byte truncation in `%s`:** While Euphoria sequences can freely hold `0` (`\0`) bytes, formatting them with `printf()` or `sprintf()` using `%s` treats the sequence as a C string and truncates output at the first NUL byte. To inspect or emit raw binary data containing `\0`, use `puts()` with byte loops, `write_bytes()`, or `print()`.

#### Raw (Extended) Strings

Delimit multi-line strings with triple double-quotes (`"""..."""`) or back-quotes (`` `...` ``). Backslashes are literal, `\r` characters are stripped, and leading/trailing blank newlines immediately inside the delimiters are removed.

If the first line starts with one or more underscores (`_`), that count specifies the left-margin indentation stripped from every subsequent line:

```euphoria
sequence msg = `
_____Bill said
         "This is a back-slash \ character".
`
-- Result:
-- Bill said
--     "This is a back-slash \ character".
```

Use triple quotes when the text contains back-quotes, and back-quotes when it contains `"""`:

```euphoria
sequence tq = `Contains """ literally.`
sequence bq = """Contains ` literally."""
```

#### Binary and Hexadecimal Byte Strings

Binary (`b"..."`) and hexadecimal (`x"..."`) strings allow whitespace, underscores, and multiple lines:

```euphoria
b"1 10 11_0100 01010110_01111000" -- {0x01, 0x02, 0x34, 0x5678}
x"1 2 34 5678_AbC"                -- {0x01, 0x02, 0x34, 0x56, 0x78, 0xAB, 0x0C}
```

## Identifiers

Identifiers name variables, constants, routines, types, and namespaces. They must start with a letter or underscore (`_`), followed by any number of letters, digits, or underscores. Identifiers are **case-sensitive** (`Name`, `name`, and `NAME` are distinct).

```euphoria
-- Valid
n   color26   ShellSort   quick_sort   _alpha

-- Invalid
0n         -- cannot start with a digit
^color26   -- invalid punctuation
Shell Sort -- spaces not allowed
quick-sort -- hyphens not allowed
```

## Comments

Three comment forms are supported:

- **Line comment:** `--` through the end of the line.
- **Block comment:** `/* ... */` across one or more lines.
- **Shebang (line 1 only):** `#!/usr/bin/env eui` for executable Unix scripts (ignored on Windows).

```euphoria
-- Single-line comment

/* Multi-line
   block comment */
```

## Expressions & Operators

### Relational Operators

`<`, `>`, `<=`, `>=`, `=`, and `!=` produce `1` (true) or `0` (false) when applied to atoms, and element-wise sequences of `1`/`0` when applied to sequences.

### Logical Operators

`and`, `or`, `xor`, and `not` treat `0` as false and any non-zero value as true. Inside `if`, `elsif`, `while`, and `until` conditions, `and` and `or` use [short-circuit evaluation](short_circuit.md).

### Arithmetic Operators

Standard operators are `+`, `-`, `*`, `/`, unary `-`, and unary `+`. IEEE 754 overflow produces `inf` or `-inf`; undefined forms such as `inf / inf` produce `nan`. Division by zero aborts with a clear runtime error.

### Element-Wise Sequence Operations

All relational, logical, and arithmetic operators apply automatically to sequences:

- **Unary on sequence:** applied recursively to every element.
- **Binary on two sequences:** both must have the same length; applied element-by-element.
- **Binary on atom and sequence:** the atom is broadcast across every element of the sequence.

```euphoria
sequence y = {4, 5, 6}
sequence x = {1, 2, 3}

? x + y      -- {5, 7, 9}
? 5 * y      -- {20, 25, 30}
? x < y      -- {1, 1, 1}
? -{1, {2}}  -- {-1, {-2}}
```

> [!IMPORTANT]
> **Comparing sequences:** Do **not** write `if "APPLE" = "ORANGE" then` — `=` produces a sequence of booleans (or errors on unequal lengths), whereas `if` requires an atom. Always use `equal(a, b)` or `compare(a, b)` to compare strings or sequences.

> [!WARNING]
> **`find()` vs. `match()`:** This is one of the most common mistakes in Euphoria:
> - `find(needle, haystack)` searches for `needle` as a **single element** (e.g., `find('a', "cat")` → `2`, `find("at", {"hi", "at"})` → `2`, `find("at", "cat")` → `0`).
> - `match(subseq, haystack)` searches for a **contiguous sub-sequence / substring** (e.g., `match("at", "cat")` → `2`).

## Subscripting and Slicing

### 1-Based Subscripting

Elements are indexed starting at **`1`**. Non-integer subscripts are rounded down. Accessing an index outside `1..length(s)` triggers a runtime subscript error.

```euphoria
sequence s = {5, 7.2, 9, 0.5, 13}
s[2] = {11, 22, 33}
-- s[2][3] is 33
-- s[0] or s[6] is a runtime error
```

Use `$` inside brackets as shorthand for the length of the sequence currently being subscripted:

```euphoria
s[$]            -- last element
s[$-1]          -- second-to-last element
matrix[$][$]    -- last element of last row
```

> [!NOTE]
> Only variables may be subscripted or sliced — not arbitrary expressions like `date()[1]` or `{1, 2, 3}[2]`. Assign the result to a variable first.

For record-like sequences, pair an `enum` with 1-based indexing:

```euphoria
enum NAME, SALARY, AGE
sequence employee = {"John Smith", 45000, 27}
? employee[SALARY] -- 45000
```

### Slicing

A slice `s[i..j]` selects elements `i` through `j` inclusive, and can also be assigned to overwrite a range:

```euphoria
sequence x = {1, 1, 2, 2, 2, 1, 1, 1}
? x[3..5]         -- {2, 2, 2}
x[3..5] = {9, 9, 9}
x[2..$-1] = 0
```

An empty slice `s[i..i-1]` (for `1 <= i <= length(s) + 1`) evaluates to `{}`. Reverse slices where `j < i - 1` are illegal.

### Concatenation (`&`)

The `&` operator joins any two objects into a sequence whose length is the sum of their lengths (atoms have length `1`):

```euphoria
{1, 2, 3} & 4           -- {1, 2, 3, 4}
4 & 5                   -- {4, 5}
{1, 2} & {3, 4}         -- {1, 2, 3, 4}
s = s[1..i-1] & s[i+1..$] -- delete element i
```

### Multiple Assignment

Unpack sequences directly into multiple variables on the left-hand side of `=`, using `?` to skip unwanted elements:

```euphoria
atom success, val
{success, val} = value("100")
{?, val} = value("100") -- ignore first element
{a, b} = {b, a}         -- swap without a temporary
```

### Core Sequence Built-Ins

| Built-In | Behavior |
| :--- | :--- |
| `length(s)` | Top-level element count (`length(atom)` is `1`). |
| `repeat(x, n)` | Sequence of `n` copies of `x`. |
| `append(s, x)` | Adds `x` as a **single** new last element (`length + 1`). |
| `prepend(s, x)` | Adds `x` as a **single** new first element (`length + 1`). |
| `insert(s, x, pos)` | Inserts `x` as a single element at `pos`. |
| `splice(s, x, pos)` | Inserts elements of `x` (if sequence) at `pos` (`length(s) + length(x)`). |

Compare `append` vs. `&`:

```euphoria
append({1, 2, 3}, {5, 5, 5}) -- {1, 2, 3, {5, 5, 5}}
{1, 2, 3} & {5, 5, 5}        -- {1, 2, 3, 5, 5, 5}
```

## Operator Precedence

From highest precedence to lowest (operators on the same row evaluate left to right):

| Precedence | Operators |
| :--- | :--- |
| Highest | Function / type calls, subscripting / slicing |
| | Unary `-`, unary `+`, `not` |
| | `*`, `/` |
| | `+`, `-` |
| | `&` |
| | `<`, `>`, `<=`, `>=`, `=`, `!=` |
| | `and`, `or`, `xor` |
| Lowest | Sequence construction `{ , , }` |

Use parentheses `( )` whenever clarity helps. Note that `=` in an [assignment statement](assignments.md) is syntax, not an operator.

## Conditional Compilation Defines

When checking the Euphoria MT version at parse time with `ifdef`, use `EUMT`, `EUMT_1`, `EUMT_1_0`, and `EUMT_1_0_0` (replacing legacy `EU4_2`). See [Branching Statements](branching.md#ifdef-statement).
