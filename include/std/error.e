--****
-- # Errors and Warnings
--
-- Runtime error reporting, crash diagnostics, warning redirection, and process
-- termination routines.
--
-- - **Namespace:** `error`
-- - **Include:** `include std/error.e`
-- - **Thread-Safety:** Thread-safe (under `std/thread.e`, `crash()` honors the active crash policy; `std/try.e` captures crashes per thread)
-- - **Platforms:** Linux, Windows, macOS, BSD, ARM

--****
-- ## Routines

namespace error

constant
	M_CRASH_MESSAGE = 37,
	M_CRASH_FILE = 57,
	M_CRASH_ROUTINE = 66,
	M_CRASH = 67,
	M_WARNING_FILE = 72

--**
-- Raise a formatted runtime crash error.
--
-- **Parameters:**
-- - `fmt` (`sequence`): Format string using `printf()` specifiers.
-- - `data` (`object`, default `{}`): Format arguments passed to `sprintf()`.
--
-- **Returns:**
-- Does not return normally when uncaught.
--
-- > [!IMPORTANT]
-- > In single-threaded code (or outside a `try` frame), `crash()` writes
-- > `sprintf(fmt, data)` to stderr and `ex.err` (or the file set by
-- > `crash_file()`) and terminates the process with a non-zero exit code.
-- >
-- > Under `std/thread.e`:
-- > - With `THREAD_CRASH_ISOLATE` (default), a worker crash is captured cleanly
-- >   and returned via `thread_join()` without aborting the entire process.
-- > - With `THREAD_CRASH_ABORT`, any worker runtime error terminates the entire
-- >   process immediately.
-- >
-- > Under `std/try.e`, `crash()` can be caught inside `try` blocks (requires
-- > `THREAD_CRASH_ISOLATE` on worker threads).
--
-- **Example:**
-- ```euphoria
-- include std/error.e
--
-- if PI = 3 then
--     crash("The structure of universe just changed -- reload solar_system.ex")
-- end if
-- ```
--
-- **Example 2:**
-- ```euphoria
-- if token = end_of_file then
--     crash("Test file #%d is bad, text read so far is %s\n",
--           {file_number, read_so_far})
-- end if
-- ```
--
-- **See Also:**
-- `crash_file()`, `crash_message()`, `crash_routine()`, `abort()`, `printf()`, `std/thread.e`, `std/try.e`, `THREAD_CRASH_ISOLATE`, `THREAD_CRASH_ABORT`
public procedure crash(sequence fmt, object data={})
	object msg
	msg = sprintf(fmt, data)
	machine_proc(M_CRASH, msg)
end procedure

--**
-- Specify a custom final message displayed when Euphoria terminates due to a runtime error.
--
-- **Parameters:**
-- - `msg` (`sequence`): Printable message text to display.
--
-- Each call replaces the previous message. The last configured message is shown
-- if a runtime error forces the program to shut down.
--
-- **Example:**
-- ```euphoria
-- crash_message("The password you entered must have at least 8 characters.")
-- pwd_key = input_text[1..8]
-- -- If input_text is too short, the user sees the custom message
-- -- instead of "index out of bounds".
-- ```
--
-- **See Also:**
-- `crash()`, `crash_file()`, `crash_routine()`, `abort()`
public procedure crash_message(sequence msg)
	machine_proc(M_CRASH_MESSAGE, msg)
end procedure

--**
-- Specify the diagnostic output file path used instead of `"ex.err"` on runtime errors.
--
-- **Parameters:**
-- - `file_path` (`sequence`): File path for the error message and traceback.
--
-- Each call overrides the previous path. The last configured path is used
-- whether the error was triggered by `crash()` or another runtime fault.
--
-- **See Also:**
-- `crash()`, `crash_message()`, `crash_routine()`
public procedure crash_file(sequence file_path)
	machine_proc(M_CRASH_FILE, file_path)
end procedure

--**
-- Abort execution of the entire process immediately with exit status `error`.
--
-- **Parameters:**
-- - `error` (`atom`): Exit code (expected in `0..255`; non-integers are rounded down).
--   `0` indicates success; non-zero indicates failure.
--
-- > [!CAUTION]
-- > `abort()` terminates the whole process immediately, bypassing `crash_routine()`
-- > handlers and `std/try.e` frames, and stopping all active worker threads.
-- > Use `crash()` when you want errors to be caught by `std/try.e` or isolated
-- > by `THREAD_CRASH_ISOLATE`.
--
-- When a program finishes normally without calling `abort()`, Euphoria exits
-- with status `0`. An uncaught compile-time or runtime error exits with status `1`.
--
-- **Example:**
-- ```euphoria
-- if x = 0 then
--     puts(2, "can't divide by 0!\n")
--     abort(1)
-- else
--     z = y / x
-- end if
-- ```
--
-- **See Also:**
-- `crash()`, `crash_message()`, `system_exec()`
-- <built-in> procedure abort(atom error)

--**
-- Specify a file path for compiler/runtime warning output (or suppress warnings).
--
-- **Parameters:**
-- - `file_path` (`object`):
--   - A `sequence` path: write warnings to that file instead of stderr.
--   - Any `atom >= 0`: restore default output to stderr.
--   - Any `atom < 0`: suppress both warning generation and output.
--
-- **Example:**
-- ```euphoria
-- warning_file("warnings.lst")
-- -- Warnings now go to warnings.lst without pausing.
-- warning_file(0)
-- -- Restored to stderr.
-- ```
--
-- **See Also:**
-- `warning()`
public procedure warning_file(object file_path)
	machine_proc(M_WARNING_FILE, file_path)
end procedure

--**
-- Emit a custom warning message (`custom_warning` level) at parse/compile time.
--
-- **Parameters:**
-- - `message` (`sequence`): Double-quoted string literal to display. Using a
--   dynamic expression produces a blank warning text.
--
-- Can be disabled with the `without warning` directive or redirected using
-- `warning_file()`.
--
-- **Example:**
-- ```euphoria
-- -- mylib.e
-- procedure foo(integer n)
--     warning("The foo() procedure is obsolete, use bar() instead.")
--     ? n
-- end procedure
--
-- -- some_app.ex
-- include mylib.e
-- foo(123)
-- ```
--
-- Output when run with warnings enabled:
-- ```text
-- 123
-- Warning: ( custom_warning ):
--     The foo() procedure is obsolete, use bar() instead.
--
-- Press Enter...
-- ```
--
-- **See Also:**
-- `warning_file()`
-- <built-in> procedure warning(sequence message)

--**
-- Register a callback function to run when a fatal runtime error occurs.
--
-- **Parameters:**
-- - `func` (`integer`): `routine_id` of a 1-argument function (defaulted
--   parameters are not supported).
--
-- Euphoria executes registered crash routines in LIFO order (last registered
-- runs first). Each handler currently receives `0`. Returning a non-zero value
-- stops the remaining handlers in the chain. Registered handlers cannot be
-- removed or inspected.
--
-- > [!NOTE]
-- > Crash routines cannot resume execution at the failing statement; they are
-- > intended for cleanup, logging, or reading the generated crash file.
--
-- **Example:**
-- ```euphoria
-- function report_error(integer dummy)
--     -- Inspect ex.err or log diagnostic details
--     return 0 and dummy
-- end function
-- crash_routine(routine_id("report_error"))
-- ```
--
-- **See Also:**
-- `crash()`, `crash_file()`, `crash_message()`, `routine_id()`, `std/try.e`
public procedure crash_routine(integer func)
	machine_proc(M_CRASH_ROUTINE, func)
end procedure
