# Branching Statements

## `if` Statement

An `if` statement evaluates an atom condition and executes the matching branch (`0` is false; any non-zero atom is true):

```text
if <atom_expr> [label "<name>"] then
    <statements>
[elsif <atom_expr> then
    <statements>]
[else
    <statements>]
end if
```

Examples:

```euphoria
if a < b then
    x = 1
end if

if a = 9 and find(0, s) then
    x = 4
    y = 5
else
    z = 8
end if

if char = 'a' then
    x = 1
elsif char = 'b' or char = 'B' then
    x = 2
else
    x = -1
end if
```

Conditions in `if` and `elsif` use [short-circuit evaluation](short_circuit.md). An optional `label "name"` may appear immediately before the first `then` (not on `elsif`) for use with `break "name"`. See [Flow Control Statements](flow_control.md#header-labels).

## `switch` Statement

A `switch` statement dispatches on the value of a single expression and can be heavily optimized compared to long `if`/`elsif` chains:

```euphoria
switch <expr> [with fallthru] [label "<name>"] do
    case <val1>[, <val2>, ...] then
        <statements>
        [break ["<name>"] | fallthru]
    case else
        <statements>
end switch
```

Each `case` value must be an atom, string literal, constant, or enum. Duplicate values across separate `case` arms are invalid.

By default, control exits the `switch` automatically at the end of each matched `case` (no C-style fallthrough). Override this either per-case with `fallthru` or for the entire block with `with fallthru`:

```euphoria
switch x do
    case 1 then
        ? 1
        fallthru
    case 2 then
        ? 2
    case else
        ? 0
end switch

switch x with fallthru do
    case 1 then
        ? 1
    case 2 then
        ? 2
        break
    case else
        ? 0
end switch
```

Labeled `switch` blocks allow `break "name"` to exit an enclosing `switch`:

```euphoria
switch opt label "outer" do
    case 1, 2 then
        switch alt label "inner" do
            case "X" then
                break "outer"
            case "Y" then
                ? 2
        end switch
        -- skipped when alt is "X"
    case else
        ? 0
end switch
```

## `ifdef` Statement

`ifdef` performs **parse-time** conditional compilation based on defined words (from predefined runtime tags, `-D <word>` on the command line, or `with define <word>`):

```euphoria
ifdef SOME_WORD then
    -- parsed and emitted only if SOME_WORD is defined
elsifdef OTHER_WORD then
    -- parsed and emitted only if OTHER_WORD is defined
elsedef
    -- fallback branch
end ifdef
```

`ifdef` expressions also support `and`, `or`, and `not` (for example, `ifdef EUC and not EUC_DLL then`). Because discarded branches emit zero IL instructions, `ifdef` incurs **zero runtime overhead** even inside tight loops.

```euphoria
ifdef DEBUG then
    printf(1, "Debug: x=%d, y=%d\n", {x, y})
end ifdef
```

### Predefined `ifdef` Words

#### Euphoria MT Version Definitions

| Word | Meaning |
| :--- | :--- |
| `EUMT` | Defined on all versions of Euphoria MT. |
| `EUMT_1` | Major version `1.x.x`. |
| `EUMT_1_0` | Major.minor version `1.0.x`. |
| `EUMT_1_0_0` | Exact release `1.0.0`. |

> [!IMPORTANT]
> Euphoria MT uses Semantic Versioning starting at `1.0.0`. Legacy `EU4_2` is **no longer defined** — migrate version guards to `EUMT` / `EUMT_1` / `EUMT_1_0` / `EUMT_1_0_0`.

#### Platform Definitions

| Word | Meaning |
| :--- | :--- |
| `CONSOLE` | Console interpreter (`eui`) or console translated/bound executable. |
| `GUI` | Windows GUI interpreter (`euiw`) or GUI translated/bound executable. |
| `WINDOWS` | Any supported Microsoft Windows platform (console or GUI). |
| `LINUX` | Linux. |
| `UNIX` | Any Unix-like platform (Linux, BSD, macOS). |
| `OSX`, `FREEBSD`, `OPENBSD`, `NETBSD`, `BSD` | Specific BSD / macOS targets when applicable. |

#### Architecture & Word-Size Definitions

| Word | Meaning |
| :--- | :--- |
| `X86` | 32-bit x86 (`BITS32`, `LONG32`). |
| `X86_64` | 64-bit x86-64 (`BITS64`; `LONG32` on Windows, `LONG64` on Unix). |
| `ARM` | 32-bit ARMv7 / `armhf` (`BITS32`, `LONG32`). |
| `ARM64` | 64-bit AArch64 (`BITS64`, `LONG64`). |
| `BITS32` / `BITS64` | Pointer and Euphoria object width (32-bit or 64-bit). |
| `LONG32` / `LONG64` | C `long` width (`LONG32` on Windows x64, `LONG64` on Unix x64/ARM64). |

#### Application Mode Definitions

| Word | Meaning |
| :--- | :--- |
| `EUI` | Running under the interpreter (`eui` / `euiw`). |
| `EUC` | Being translated by `euc`. |
| `EUC_DLL` | Being translated by `euc` into a shared library (`.dll` / `.so`). |
| `EUB` | Running as or being built as a bound executable (`eubind`). |
| `EUB_SHROUD` | Being shrouded to an `.il` file (`eushroud`). |

#### Library Definitions

- `SAFE` — Enables extra safety checks in memory/DLL helpers (`std/machine.e`, `std/dll.e`).
- `DATA_EXECUTE` — Requests executable memory from `allocate()`.
- `UCSTYPE_DEBUG` — Debug helpers in `std/ucstypes.e`.
- `CRASH` — Test helper flag in `std/unittest.e`.

### Custom Defines and Platform Guards

Define or undefine custom flags either in source or on the command line:

```euphoria
with define MY_FEATURE
without define OLD_FEATURE
```

```bash
eui -D DEBUG myprog.ex
```

Combine mode and platform checks cleanly:

```euphoria
ifdef EUC and not EUC_DLL then
    -- standalone translated executable
end ifdef

ifdef WINDOWS then
    -- Windows-specific code
elsifdef LINUX then
    -- Linux-specific code
elsedef
    include std/error.e
    crash("Unsupported platform")
end ifdef
```

> [!TIP]
> In cross-platform include files, still declare stub `public` symbols on unsupported platforms and call `crash()` so callers get a clear "unsupported OS" message instead of an unresolved identifier error.
