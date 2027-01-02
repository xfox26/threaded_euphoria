# Debugging and Profiling

## Debugging

Euphoria's interpreter (`eui`) provides extensive runtime checking that catches
subscript bounds errors, uninitialized reads, and type-check failures as soon
as they happen. On error, `eui` prints a concise message and writes a full
diagnostic report to **`ex.err`**, including the call-stack traceback, variable
values, and (when enabled) recently executed lines.

Call `crash_file("my_error.log")` to redirect `ex.err` elsewhere, or pass
`-no-exerr` / `-test` when running automated syntax checks.

> [!TIP]
> For IDE integration, live diagnostics without `ex.err` clutter, and
> click-to-jump traceback navigation, install [**`eumt-lsp`**](../tools/eumt_lsp.md).
> For automated CI tooling, pass **`-json`** (or **`--json`**) to emit
> structured UTF-8 JSON Lines diagnostics on `stderr`.

User-defined types let you enforce exact invariants on variables and fail the
moment an illegal value is assigned.

---

## Trace Directives (`with trace` / `without trace`)

The interpreter supports three trace modes via `trace(n)`:

- **`trace(1)`**: Interactive color trace screen showing source lines and live
  variable values.
- **`trace(2)`**: Interactive monochrome trace screen.
- **`trace(3)`**: Log the last 500 executed statements into **`ctrace.out`**
  (circular buffer).

Enable tracing for sections of code with `with trace` (placed **outside** any
routine). Disable it for helper code or user-defined types with `without trace`:

```euphoria
with trace
trace(1)
```

Trigger tracing conditionally when an unexpected state occurs:

```euphoria
if x < 0 then
    trace(1)
end if
```

Or inside a user-defined type to catch the exact assignment that produced a
suspicious value:

```euphoria
type positive_int(integer x)
    if x = 99 then
        trace(1) -- pause right at the offending assignment
        return 1
    else
        return x > 0
    end if
end type
```

Call `trace(0)` to stop tracing programmatically. Remember that `with trace`
adds runtime overhead, especially combined with `trace(3)`.

---

## Interactive Trace Screen

When `trace(1)` or `trace(2)` activates, the trace screen highlights the next
statement to execute and displays live variable values below:

| Command | Action |
| :--- | :--- |
| `F1` | Show the main program output screen |
| `F2` | Return to the trace screen |
| `Enter` | Execute the highlighted statement (step into calls) |
| `Down Arrow` | Execute until a later statement in the listing (step over calls or loops) |
| `?` | Inspect a variable by name (large sequences open in a scrollable pretty-printed view; uninitialized variables display `< NO VALUE >`) |
| `q` | Quit tracing and resume normal execution (re-enters at the next `trace(1)`) |
| `Q` | Quit tracing for the remainder of the run (ignores further `trace()` calls) |
| `!` | Abort immediately and write a traceback dump to `ex.err` |

Printable ASCII integer values (`32`–`127`) are shown alongside their
character representation. During interactive keyboard reads, `gets()` switches
to the main screen, while `get_key()` waits up to 8 seconds before returning
no-input.

---

## Trace File (`ctrace.out`)

Calling `trace(3)` records the last 500 executed statements into `ctrace.out`
as a circular buffer, flushing each statement *before* execution. The final
statement executed is followed by `=== THE END ===`.

This works in **both** `eui` and translated **`euc`** executables, making it
especially useful for diagnosing low-level crashes (such as invalid `poke()`
writes or bad C FFI calls) that abort before `ex.err` can be written.

> [!NOTE]
> In multithreaded programs, prefer **`thread_dump()`**, `THREAD_CRASH_ISOLATE`,
> and [`std/try.e`](threading.md) alongside `-json` diagnostics. Interactive
> `trace(1)` is designed for single-threaded debugging.

---

## Profiling (`with profile` / `with profile_time`)

Place `with profile` (execution-count profiling) or `with profile_time`
*(Windows only)* at the top of your main file to generate **`ex.pro`** when the
program finishes. The two modes cannot be mixed in a single run.

- **`with profile`:** Counts exactly how many times each statement executed
  (blank = never executed).
- **`with profile_time`:** Samples time spent per statement as a percentage of
  runtime (Windows only). Optional buffer size: `with profile_time 100000`
  (default: `25000` samples).

To profile a specific hot section instead of the entire program, start with
`profile(0)` and wrap the target section with `profile(1)` / `profile(0)`.

> [!TIP]
> For automated line-coverage reports across unit test suites, use
> `eui -coverage` and [`eucoverage`](../tools/eucoverage.md).

## See Also

- [Code Coverage (`eucoverage`)](../tools/eucoverage.md)
- [Language Server & IDE (`eumt-lsp`)](../tools/eumt_lsp.md)
- [Performance Guide](performance.md)
- [Troubleshooting](troubleshooting.md)
