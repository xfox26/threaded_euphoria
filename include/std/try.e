--****
-- # Isolated Try/Catch
--
-- Pure-Euphoria error isolation helper built on top of `std/thread.e`. Executes
-- a target function or procedure inside a short-lived isolated OS worker thread
-- (under `THREAD_CRASH_ISOLATE`), capturing any Euphoria runtime error cleanly
-- without terminating the main process.
--
-- - **Namespace:** `try`
-- - **Include:** `include std/try.e`
-- - **Thread-Safety:** Thread-safe (each call runs on a short-lived isolated OS worker thread)
-- - **Platforms:** Linux, Windows
--
-- > [!NOTE]
-- > **Natural global rollback:** Because worker threads operate on an isolated
-- > snapshot of global state, any partial mutations made to global or module
-- > variables before a crash are automatically discarded.
--
-- > [!IMPORTANT]
-- > **Release-translated (`euc`) builds:** `try_call()` and `try_proc()` capture
-- > all Euphoria `RTFatal` runtime errors and explicit `crash()` calls. In `eui`
-- > and `euc -debug`, bounds checks and dynamic division-by-zero checks also
-- > trigger `RTFatal`; in `euc` release builds, the translator omits unchecked
-- > hardware traps for performance. Always use explicit `crash()` validation when
-- > targeting release-translated binaries.
--
-- > [!WARNING]
-- > Never pass or return thread-local handles from `std/map.e`, `std/stack.e`, or
-- > `std/eumem.e` across the isolated worker boundary. Also ensure the global crash
-- > policy remains `THREAD_CRASH_ISOLATE` (the default); under `THREAD_CRASH_ABORT`,
-- > worker errors terminate the entire process.

namespace try

public include std/thread.e

--****
-- ## Constants

public constant
	--** Target routine raised a runtime error: `{TRY_ERROR, error_message}`.
	TRY_ERROR = JOIN_ERROR,
	--** Target routine completed normally: `{TRY_OK, return_value}`.
	TRY_OK    = JOIN_OK

--****
-- ## Routines

--**
-- Execute function `rid` with `args` inside an isolated worker thread.
--
-- **Parameters:**
-- - `rid` (`integer`): `routine_id` of a Euphoria function.
-- - `args` (`sequence`, default `{}`): Arguments forwarded to `rid`.
--
-- **Returns:**
-- `sequence` — A 2-element sequence:
-- - `{TRY_OK, return_value}` if the function returned normally.
-- - `{TRY_ERROR, error_message}` if a runtime error or `crash()` occurred.
--
-- > [!IMPORTANT]
-- > Requires the global crash policy to be `THREAD_CRASH_ISOLATE` (the default).
-- > Any mutations made to global variables before an error are rolled back automatically.
-- > In `euc` release builds, prefer explicit `crash()` checks over relying on
-- > unchecked hardware traps (bounds or division-by-zero).
--
-- **Example:**
-- ```euphoria
-- include std/try.e
-- include std/error.e
--
-- function safe_div(atom a, atom b)
--     if b = 0 then crash("division by zero") end if
--     return a / b
-- end function
--
-- sequence r = try_call(routine_id("safe_div"), {10, 0})
-- -- r is {TRY_ERROR, "division by zero"}
-- ```
--
-- **See Also:**
-- `try_proc()`, `try_or()`, `thread_create()`, `thread_join()`, `thread_set_crash_policy()`, `TRY_OK`, `TRY_ERROR`
public function try_call(integer rid, sequence args = {})
	atom tid = thread_create(rid, args, 1)
	return thread_join(tid)
end function

--**
-- Execute procedure `rid` with `args` inside an isolated worker thread.
--
-- **Parameters:**
-- - `rid` (`integer`): `routine_id` of a Euphoria procedure.
-- - `args` (`sequence`, default `{}`): Arguments forwarded to `rid`.
--
-- **Returns:**
-- `sequence` — A 2-element sequence:
-- - `{TRY_OK, 0}` if the procedure returned normally.
-- - `{TRY_ERROR, error_message}` if a runtime error or `crash()` occurred.
--
-- > [!NOTE]
-- > Any mutations performed by `rid` on module globals occur inside the worker's
-- > isolated snapshot and are **not** visible to the calling thread — even on success.
--
-- **Example:**
-- ```euphoria
-- include std/try.e
-- include std/error.e
--
-- procedure validate_positive(atom n)
--     if n <= 0 then crash("expected positive value") end if
-- end procedure
--
-- sequence r = try_proc(routine_id("validate_positive"), {-1})
-- -- r is {TRY_ERROR, "expected positive value"}
-- ```
--
-- **See Also:**
-- `try_call()`, `try_or()`, `thread_create()`, `thread_join()`, `TRY_OK`, `TRY_ERROR`
public function try_proc(integer rid, sequence args = {})
	atom tid = thread_create(rid, args, 1)
	return thread_join(tid)
end function

--**
-- Execute function `rid` inside an isolated worker thread, returning a fallback value on error.
--
-- **Parameters:**
-- - `rid` (`integer`): `routine_id` of a Euphoria function.
-- - `args` (`sequence`, default `{}`): Arguments forwarded to `rid`.
-- - `fallback` (`object`, default `0`): Value returned if `rid` raises a runtime error.
--
-- **Returns:**
-- `object` — The function's return value on `TRY_OK`, or `fallback` on `TRY_ERROR`.
--
-- **Example:**
-- ```euphoria
-- include std/try.e
-- include std/convert.e
-- include std/error.e
--
-- function parse_port(sequence text)
--     integer p = to_integer(text, -1)
--     if p < 1 or p > 65535 then crash("invalid port") end if
--     return p
-- end function
--
-- integer port = try_or(routine_id("parse_port"), {"invalid"}, 8080) -- 8080
-- ```
--
-- **See Also:**
-- `try_call()`, `try_proc()`, `std/thread.e`
public function try_or(integer rid, sequence args = {}, object fallback = 0)
	sequence res = try_call(rid, args)
	if res[1] = TRY_OK then
		return res[2]
	end if
	return fallback
end function
