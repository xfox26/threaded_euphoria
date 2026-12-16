--****
-- == Isolated Try/Catch
--
-- <<LEVELTOC level=2 depth=4>>
--
-- === General Notes
--
-- Pure-Euphoria error isolation helper built on top of [[:Native Multithreading]]
-- (##std/thread.e##). Executes a target function or procedure inside a short-lived
-- isolated OS worker thread (under ##THREAD_CRASH_ISOLATE##), capturing any Euphoria
-- runtime error cleanly without terminating the main process.
--
-- Because worker threads operate on an isolated snapshot of global state, any
-- partial mutations performed to global or module variables before a crash are
-- automatically discarded (natural rollback).
--
-- Note on translated (##euc##) release builds: ##try_call## and ##try_proc##
-- capture all Euphoria ##RTFatal## runtime errors and explicit ##crash()## calls.
-- In ##eui## (and ##euc -debug##), bounds checks and dynamic division-by-zero checks
-- also trigger ##RTFatal##; in ##euc## release builds, the translator omits unchecked
-- hardware traps for performance, so prefer explicit ##crash()## validation when
-- targeting release-translated binaries.
--

namespace try

public include std/thread.e

--****
-- === Constants
--

public constant
	--** Target routine raised a runtime error: ##{TRY_ERROR, error_message}##.
	TRY_ERROR = JOIN_ERROR,
	--** Target routine completed normally: ##{TRY_OK, return_value}##.
	TRY_OK    = JOIN_OK

--****
-- === Routines
--

--**
-- Execute function ##rid## with ##args## inside an isolated worker thread.
--
-- Parameters:
-- 		# ##rid## : an integer, ##routine_id## of a Euphoria function.
-- 		# ##args## : a sequence of arguments to pass to ##rid## (default ##{}##).
--
-- Returns:
-- A 2-element **sequence**:
-- * ##{TRY_OK, return_value}## if the function returned normally.
-- * ##{TRY_ERROR, error_message}## if a runtime error or ##crash()## occurred.
--
-- Comments:
-- Requires the global crash policy to be [[:THREAD_CRASH_ISOLATE]] (the default).
-- Any changes made to global variables before the error are discarded automatically.
--
-- Example 1:
-- <eucode>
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
-- </eucode>
--
-- See Also:
-- [[:try_proc]], [[:try_or]], [[:thread_create]], [[:thread_join]], [[:TRY_OK]], [[:TRY_ERROR]]
public function try_call(integer rid, sequence args = {})
	atom tid = thread_create(rid, args, 1)
	return thread_join(tid)
end function

--**
-- Execute procedure ##rid## with ##args## inside an isolated worker thread.
--
-- Parameters:
-- 		# ##rid## : an integer, ##routine_id## of a Euphoria procedure.
-- 		# ##args## : a sequence of arguments to pass to ##rid## (default ##{}##).
--
-- Returns:
-- A 2-element **sequence**:
-- * ##{TRY_OK, 0}## if the procedure returned normally.
-- * ##{TRY_ERROR, error_message}## if a runtime error or ##crash()## occurred.
--
-- See Also:
-- [[:try_call]], [[:try_or]]
public function try_proc(integer rid, sequence args = {})
	atom tid = thread_create(rid, args, 1)
	return thread_join(tid)
end function

--**
-- Execute function ##rid## inside an isolated worker thread, returning a fallback value on error.
--
-- Parameters:
-- 		# ##rid## : an integer, ##routine_id## of a Euphoria function.
-- 		# ##args## : a sequence of arguments to pass to ##rid## (default ##{}##).
-- 		# ##fallback## : any Euphoria object returned if ##rid## raises a runtime error (default ##0##).
--
-- Returns:
-- The function's return value on success, or ##fallback## if an error occurred.
--
-- Example 1:
-- <eucode>
-- integer n = try_or(routine_id("parse_port"), {"invalid"}, 8080) -- 8080
-- </eucode>
--
-- See Also:
-- [[:try_call]], [[:try_proc]]
public function try_or(integer rid, sequence args = {}, object fallback = 0)
	sequence res = try_call(rid, args)
	if res[1] = TRY_OK then
		return res[2]
	end if
	return fallback
end function
