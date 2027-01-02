# Top-Level Statements

Before executing a program, the Euphoria front-end parses your source into an **Intermediate Language (IL)**. The interpreter (`eui`) executes the IL immediately, the translator (`euc`) converts it to C, and the binder/shrouder (`eubind` / `eushroud`) saves it for standalone execution.

Any normal Euphoria statement (except `return`) may appear at file top level outside routines. In addition, the following special directives may appear **only** at top level:

- `namespace`
- `include` / `public include`
- `with` / `without`

## `include` Statement

Load another Euphoria source file with `include`:

```euphoria
include std/thread.e
include "path with spaces/helpers.e"
include mylib.e as ml
public include sublib.e
```

Top-level statements in the included file execute at startup. An `include` must appear on its own line (trailing comments are allowed), and duplicate includes of the same file are ignored (though each file may attach a local `as <namespace>` alias).

### Include Visibility Rules

- **`global` symbols** are visible throughout the include tree containing their file.
- **`public` symbols** are visible to files that directly `include` the declaring file, and propagate upward through `public include`.
- **`export` symbols** are visible **only** to files that directly `include` the declaring file.

If two included files define the same symbol name, disambiguate them with namespaces:

```euphoria
include anne.e as anne
include bob.e  as bob

anne:foo()
bob:foo()
```

### Include Search Order

For relative paths, Euphoria MT searches in this order:

1. Directory containing the current source file.
2. Directory containing the main program file.
3. Directories passed via `-i` (from the command line or `eu.cfg`; relative `-i` paths inside `eu.cfg` resolve relative to that `eu.cfg` file's directory).
4. Directories listed in `EUINC` (if set; separated by `:` on Linux/Unix, `;` on Windows).
5. `<eu_root>/include` (resolved automatically relative to the executable in portable Euphoria MT archives, or via `EUDIR` if explicitly overridden).

Include files can be nested up to 30 levels deep. Forward slashes (`/`) work in `include` paths on both Linux and Windows:

```euphoria
include "c:/myproj/helpers.e"
```

## `with` / `without` Directives

These directives control compiler and runtime options. Changes must appear **between** routines (never inside a routine body). An included file inherits the active settings and restores the caller's state when it ends (except `indirect_includes`, which resets per file).

### On / Off Directives

| Default | Directive | Effect |
| :--- | :--- | :--- |
| `without` | `profile` | Line-by-line execution count profiling (see [Debugging & Tracing](../guides/debugging.md)). |
| `without` | `profile_time` | Time-based execution profiling. |
| `without` | `trace` | Enables interactive tracing via `trace()`. |
| `without` | `batch` | Suppresses the "Press Enter" pause on errors; exits with status `1` (same as `-batch`). |
| `with` | `type_check` | Enables runtime type checking (see [Performance Guide](../guides/performance.md)). |
| `with` | `indirect_includes` | Allows resolving `global` symbols from indirect includes (does not propagate down to included files). |
| `with` | `inline` | Enables routine inlining (optional integer sets max IL size; default `30`). |

> [!NOTE]
> Only one profiling mode (`profile` or `profile_time`) may be active for a given program run.

### `with` / `without warning`

Warnings report non-fatal issues after execution finishes. Control them at top level (unless overridden by `-strict`):

```euphoria
with warning                          -- enable all warnings
without warning                       -- disable all warnings
with warning = {not_used, override}   -- enable only listed warnings
without warning = {not_used}          -- enable all except listed
with warning += {custom}              -- add to current set
without warning += {short_circuit}    -- remove from current set

with warning save
without warning += {builtin_chosen, not_used}
-- ... code with suppressed warnings ...
with warning restore
```

Use `without warning strict` to temporarily relax `default_arg_type`, `not_used`, `short_circuit`, `not_reached`, `empty_case`, and `no_case_else` for the next routine even when `-strict` is active.

#### Warning Names

| Name | Meaning |
| :--- | :--- |
| `none` | With `with`: disable all; with `without`: enable all. |
| `all` | All warnings. |
| `builtin_chosen` *(on)* | Unqualified call resolved to a built-in instead of a non-override global. |
| `cmdline` *(on)* | Unrecognized command-line option. |
| `custom` *(on)* | Warning emitted via `warning()`. |
| `default_case` | `switch` missing a `case else` clause. |
| `empty_case` | Empty `case` arm in a `switch` without fallthrough. |
| `mixed_profile` *(on)* | Both `profile` and `profile_time` encountered. |
| `no_value` | Variable never assigned before leaving scope. |
| `not_reached` *(on)* | Unreachable statement after unconditional branch. |
| `not_used` | Unused variable leaving scope. |
| `override` *(on)* | A built-in routine is being overridden. |
| `resolution` *(on)* | Symbol resolved from a file not recursively included. |
| `short_circuit` | Potentially side-effecting call may be skipped by short-circuit evaluation. |
| `translator` *(on)* | Unrecognized translator compiler option. |
| `default_arg_type` / `deprecated` | Reserved / deprecation warnings. |

*(Items marked `(on)` are enabled by default; adjust them via `-w` / `-x` on the command line or `with`/`without warning`.)*

### `with` / `without define`

Define or undefine parse-time words for [`ifdef`](branching.md#ifdef-statement):

```euphoria
with define MY_FLAG
without define OTHER_FLAG
```

Predefined words in Euphoria MT 1.0.0 include:

- **Version:** `EUMT`, `EUMT_1`, `EUMT_1_0`, `EUMT_1_0_0` *(replacing legacy `EU4_2`)*
- **Platform:** `WINDOWS`, `LINUX`, `UNIX`, `BSD`, `OSX`, `FREEBSD`, `OPENBSD`, `NETBSD`
- **Architecture:** `X86`, `X86_64`, `ARM`, `ARM64`, `BITS32`, `BITS64`, `LONG32`, `LONG64`
- **Mode:** `CONSOLE`, `GUI`, `EUI`, `EUC`, `EUC_DLL`, `EUB`, `EUB_SHROUD`
- **Library:** `SAFE` (enables extra safety checks in memory/DLL helpers)

### `with` / `without inline`

`without inline` prevents routines defined under it from being inlined. `with inline <n>` sets the maximum IL size threshold considered for inlining (default: `30`).
