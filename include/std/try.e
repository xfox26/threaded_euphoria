--****
-- == Isolated Try/Catch Helper (`std/try.e`)
--
-- Pure-Euphoria error isolation helper built on top of `std/thread.e`.
-- Executes a target function or procedure inside a short-lived isolated OS worker
-- thread (`THREAD_CRASH_ISOLATE`), capturing any Euphoria runtime error cleanly
-- without terminating the main process.
--
-- Because worker threads operate on an isolated snapshot of global state, any
-- partial mutations performed to global/module variables before a crash are
-- automatically discarded (natural rollback).
--
-- Note on translated (`euc`) release builds: `try_call`/`try_proc` capture all
-- Euphoria `RTFatal` runtime errors and explicit `crash()` calls. In `eui`
-- (and `euc -debug`), bounds checks and dynamic division-by-zero checks also
-- trigger `RTFatal`; in `euc` release builds, the translator omits unchecked
-- hardware traps for performance, so prefer explicit `crash()` validation when
-- targeting release-translated binaries.
--

namespace try

public include std/thread.e

--****
-- === Public Constants

public constant
	TRY_ERROR = JOIN_ERROR, -- 0: target routine raised a runtime error
	TRY_OK    = JOIN_OK     -- 1: target routine completed normally

--****
-- === Public Routines

--**
-- Execute function `rid` with `args` inside an isolated worker thread.
--
-- Returns:
-- * `{TRY_OK, return_value}` if the function returned normally
-- * `{TRY_ERROR, error_message}` if a runtime error or `crash()` occurred
--
-- Note: Requires the global crash policy to be `THREAD_CRASH_ISOLATE` (the default).
public function try_call(integer rid, sequence args = {})
	atom tid = thread_create(rid, args, 1)
	return thread_join(tid)
end function

--**
-- Execute procedure `rid` with `args` inside an isolated worker thread.
--
-- Returns:
-- * `{TRY_OK, 0}` if the procedure returned normally
-- * `{TRY_ERROR, error_message}` if a runtime error or `crash()` occurred
public function try_proc(integer rid, sequence args = {})
	atom tid = thread_create(rid, args, 1)
	return thread_join(tid)
end function

--**
-- Execute function `rid` with `args` inside an isolated worker thread,
-- returning its return value on success or `fallback` if a runtime error occurred.
public function try_or(integer rid, sequence args = {}, object fallback = 0)
	sequence res = try_call(rid, args)
	if res[1] = TRY_OK then
		return res[2]
	end if
	return fallback
end function
