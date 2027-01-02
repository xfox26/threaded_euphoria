# Troubleshooting Guide

If you run into an issue with **Euphoria MT 1.0.0**, check the quick steps
below before filing an issue:

- Review the [Common Problems and Solutions](#common-problems-and-solutions) below.
- Run `eui -batch -test -strict your_file.ex` (add `-json` for machine-readable
  diagnostics or `-no-exerr` to skip writing `ex.err`).
- Trace suspicious execution with `with trace` and `trace(1)` (or `trace(3)`
  to log the last 500 statements to `ctrace.out`).
- Check [Euphoria MT GitHub Issues](https://github.com/xfox26/EuphoriaMT/issues)
  or search the [Euphoria MT Archive](https://archive.euphoriamt.org).

---

## Common Problems and Solutions

### Automated Windows Runs Hang Waiting for Keypress

*Symptom:* Running `eui.exe` or `euc.exe` in CI, scripts, or WSL2 interop hangs
indefinitely.

*Solution:* Always pass **`-batch`** (and redirect stdin from `</dev/null` on
Linux/WSL2) so Euphoria exits immediately with a non-zero exit code instead of
showing `"Press any key and window will close ..."`. When calling Windows
executables from WSL2, use **relative paths** rather than `/`-prefixed Linux
paths (Windows Euphoria interprets leading `/` as a CLI switch).

### Linking `euc` Fails on Windows with `_setjmp` / `__imp___argc`

*Symptom:* Translating with `euc` on Windows fails at link time with undefined
references to `_setjmp` and `__imp___argc`.

*Solution:* Prebuilt `bin/eu.a` archives target **MSVCRT**, not **UCRT**. Switch
to an **MSVCRT** MinGW-w64 toolchain (such as MSYS2 `mingw64` or Debian
`gcc-mingw-w64-x86-64`) rather than MSYS2 `ucrt64` or GCC 15+ UCRT builds.

### Console Window Disappeared

*Symptom:* A console program launched on Windows closes before you can read the
output.

*Solution:* Run it from an existing terminal with `eui.exe` (or compile with
`euc -con`), or pause before exit:

```euphoria
puts(1, "\nPress Enter\n")
getc(0)
```

### Program Exits with No Output and No Errors

*Solution:* Verify that you have a top-level call invoking your main procedure
after its definition.

### Routine Not Declared

*Symptom:* Calling a standard library routine or a routine from another file
fails with `has not been declared`.

*Solution:*
1. Ensure the required file is included (e.g., `include std/graphics.e`).
2. For your own modules, verify the symbol is declared `public`, `export`, or
   `global` (unqualified routines remain private to their file).

### Floating-Point Calculations Are Not Exact

Binary floating-point cannot represent decimal fractions like `0.1` or `0.01`
exactly (`10 * 0.1` may print `0.999999999999999`). Round display/comparison
values with `round(x, 100)` or represent money as integer cents.

### Unknown Escape Character in Windows Paths

*Symptom:* `"C:\TMP\MYFILE"` fails with `unknown escape character`.

*Solution:* Escape backslashes or use backtick raw strings:

```euphoria
sequence p1 = "C:\\TMP\\MYFILE"
sequence p2 = `C:\TMP\MYFILE`
```

### Only First Character Printed by `printf()`

*Symptom:* `printf(1, "Hello, %s!\n", mystring)` prints only `Hello, H!`.

*Solution:* Wrap format arguments inside a sequence `{...}`:

```euphoria
printf(1, "Hello, %s!\n", {mystring})
```

### Only 10 Significant Digits Printed

`printf()` / `?` default to ~10 digits even though internal values store at
least 15 significant digits. Use an explicit precision specifier:

```euphoria
printf(1, "%.15f\n", {1 / 3})
```

### "A type is expected here" in Parameter Lists

Euphoria requires an explicit type for **every** parameter in a routine
signature:

```euphoria
procedure foo(integer x, integer y) -- RIGHT
-- procedure foo(integer x, y)      -- WRONG
```

Variable declarations outside signatures may still share a type:

```euphoria
atom a, b, c, d
```

### Crash or Corruption When Sharing `std/map.e` Across Threads

*Symptom:* Passing a `std/map.e` handle into `thread_create()`, `chan_send()`,
or `shared_set()` fails or corrupts state.

*Solution:* `std/map.e` is **`isolated-per-thread`**. Use
**`std/syncmap.e`** for concurrent maps, or pass plain Euphoria sequences.

### Legacy `ifdef EU4_2` Branch Never Runs

*Solution:* Replace `ifdef EU4_2` with `ifdef EUMT` (or `EUMT_1`, `EUMT_1_0`,
`EUMT_1_0_0`). See [Migrating from OpenEuphoria 4.x](migration_from_oe4.md).

### Redefining a `for`-Loop Variable

`for`-loop index variables are declared automatically for the loop scope;
remove any earlier declaration with the same name in the enclosing routine.

### Converting Between Strings and Numbers

- Number → string: `sprintf("%d", {10})` (or `std/locale.e:number()`).
- String → number: `std/get.e:value("42")` → `{GET_SUCCESS, 42}`.

### CGI Program Hangs or Emits Stray Output

- Always pass `-batch` so warnings/errors never block waiting for Enter.
- Use `-wf <file>` (or `-no-exerr` / `-json`) so warnings do not mix with HTTP
  output.
- Ensure `ex.err` / `ctrace.out` locations are writable by the server process.

## See Also

- [Debugging and Profiling](debugging.md)
- [Native Multithreading](threading.md)
- [Migrating from OpenEuphoria 4.x](migration_from_oe4.md)
- [Euphoria to C Translator](translator.md)
