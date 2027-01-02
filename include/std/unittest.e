--****
-- # Unit Testing Framework
--
-- Standardized unit testing assertions, verbosity controls, summary reporting,
-- and `eutest` integration for Euphoria MT programs and libraries.
--
-- - **Namespace:** `unittest`
-- - **Include:** `include std/unittest.e`
-- - **Thread-Safety:** Single-thread (tracks module-level counters
--   `test_count`, `tests_passed`, `tests_failed`, timers, and `log_fh`)
-- - **Platforms:** Linux, Windows, macOS, BSD
--
-- > [!WARNING]
-- > Test counters and the optional `unittest.log` file handle live in
-- > module-level globals inside the calling thread. When testing multithreaded
-- > code, **join all worker threads** (`thread_join()` / `thread_join_all()`)
-- > and perform `test_equal()` / `test_true()` / `test_report()` assertions on
-- > the main thread. Do not call `test_report()` from workers.
--
-- > [!NOTE]
-- > **Using with `eutest`:** Name test files `t_<name>.e` (or `t_c_<name>.e`
-- > for tests expected to fail/crash) and run `eutest` in the directory.
-- > Supported CLI switches parsed automatically at include time:
-- > - `-all` — set verbosity to `TEST_SHOW_ALL`
-- > - `-failed` — set verbosity to `TEST_SHOW_FAILED_ONLY` (default)
-- > - `-wait` — pause for a keypress after printing the summary
-- > - `-accumulate` — append `{total, failed, filename}` to `unittest.dat`
-- > - `-log` — append structured entries to `unittest.log`
-- >
-- > Unless compiled with `-D CRASH`, including `std/unittest.e` installs a
-- > `crash_routine()` handler that records unexpected crashes as test failures
-- > and calls `test_report()`.
--
-- **Example:**
-- ```euphoria
-- include std/unittest.e
--
-- test_equal("Power function test #1", 4, power(2, 2))
-- test_equal("Power function test #2", 4, power(16, 0.5))
-- test_true("Nonzero condition", 1 = 1)
--
-- test_report()
-- ```
--
-- Sample `eutest` output:
-- ```text
-- t_math.e:
--   failed: Bad math, expected: 100 but got: 8
--   2 tests run, 1 passed, 1 failed, 50% success
--
-- Test failure summary:
--    FAIL: t_math.e
--
-- 2 file(s) run 1 file(s) failed, 50.0% success
-- ```

namespace unittest

include std/console.e
include std/filesys.e
include std/io.e
include std/math.e
include std/pretty.e
include std/search.e
include std/error.e

--****
-- ## Constants

--**
-- Verbosity level constants passed to `set_test_verbosity()`.
--
-- **See Also:**
-- `set_test_verbosity()`, `test_report()`
public enum
	--** Show only the final summary score (`0`).
	TEST_QUIET = 0,
	--** Show details for failed tests and the summary (`1`, default).
	TEST_SHOW_FAILED_ONLY,
	--** Show every passed and failed test plus the summary (`2`).
	TEST_SHOW_ALL

--
-- Private variables
--

atom time_start = time(), time_test = time()

integer test_count = 0, tests_passed = 0, tests_failed = 0
sequence filename
integer verbose = TEST_SHOW_FAILED_ONLY

integer abort_on_fail = 0
integer wait_on_summary = 0
integer accumulate_on_summary = 0
integer log_fh = 0

--
-- Private utility functions
--

procedure add_log(object data)
	if log_fh = 0 then
		return
	end if

	puts(log_fh, "entry = ")
	pretty:pretty_print(log_fh, data, {2, 2, 1, 78, "%d", "%.15g"})
	puts(log_fh, "\n")
	io:flush(log_fh)
end procedure

procedure test_failed(sequence name, object a, object b, integer TF = 0)
	if verbose >= TEST_SHOW_FAILED_ONLY then
		printf(2, "  failed: %s, expected: ", {name})
		if TF then
			if not equal(a,0) then
				puts(2, "TRUE")
			else
				puts(2, "FALSE")
			end if
		else
			pretty:pretty_print(2, a, {2,2,1,78,"%d", "%.15g"})
		end if
		puts(2, " but got: ")
		if TF and integer(b) then
			if not equal(b,0) then
				puts(2, "TRUE")
			else
				puts(2, "FALSE")
			end if
		else
			pretty:pretty_print(2, b, {2,2,1,78,"%d", "%.15g"})
		end if
		puts(2, "\n")
	end if

	tests_failed += 1

	add_log({ "failed", name, a, b, time() - time_test })
	time_test = time()

	if abort_on_fail then
		puts(2, "Abort On Fail set.\n")
		abort(2)
	end if
end procedure

procedure test_passed(sequence name)
	if verbose >= TEST_SHOW_ALL then
		printf(2, "  passed: %s\n", {name})
	end if

	tests_passed += 1

	add_log({ "passed", name, time() - time_test })
	time_test = time()
end procedure

--
-- Global Testing Functions
--

--****
-- ## Setup Routines

--**
-- Set how much detail is printed for passed and failed tests.
--
-- Values below `TEST_SHOW_FAILED_ONLY` behave like `TEST_QUIET`; values above
-- `TEST_SHOW_ALL` behave like `TEST_SHOW_ALL`. Unexpected crashes are always
-- reported regardless of verbosity.
--
-- The CLI flags `-failed` and `-all` set `TEST_SHOW_FAILED_ONLY` and
-- `TEST_SHOW_ALL` automatically at startup.
--
-- **Parameters:**
-- - `verbosity` (`atom`): One of `TEST_QUIET` (`0`), `TEST_SHOW_FAILED_ONLY`
--   (`1`, default), or `TEST_SHOW_ALL` (`2`).
--
-- **See Also:**
-- `TEST_QUIET`, `TEST_SHOW_FAILED_ONLY`, `TEST_SHOW_ALL`, `test_report()`
public procedure set_test_verbosity(atom verbosity)
	verbose = verbosity
end procedure

--**
-- Configure whether `test_report()` pauses for a keypress before exiting.
--
-- Disabled by default. The `-wait` CLI switch calls `set_wait_on_summary(1)`
-- at startup.
--
-- **Parameters:**
-- - `to_wait` (`integer`): `0` to exit immediately, nonzero to wait for a key.
--
-- **See Also:**
-- `test_report()`, `maybe_any_key()`
public procedure set_wait_on_summary(integer to_wait)
	wait_on_summary = to_wait
end procedure

--**
-- Configure whether `test_report()` appends run statistics to `unittest.dat`.
--
-- When enabled, `test_report()` appends `{total, failed, filename}` lines to
-- `unittest.dat` (where `total` is the number of tests run and `failed` is the
-- number that failed). The `-accumulate` CLI switch enables this automatically.
--
-- **Parameters:**
-- - `accumulate` (`integer`): `0` to disable, nonzero to append statistics.
--
-- **See Also:**
-- `test_report()`
public procedure set_accumulate_summary(integer accumulate)
	accumulate_on_summary = accumulate
end procedure

--**
-- Configure whether execution aborts immediately on the first failed test.
--
-- By default (`0`), all tests run to completion and the failure count is
-- reported by `test_report()`. When nonzero, the first failure prints
-- `"Abort On Fail set."` to `stderr` and calls `abort(2)`.
--
-- **Parameters:**
-- - `abort_test` (`integer`): `0` to continue after failures, nonzero to abort
--   immediately on failure.
--
-- **Returns:**
-- `integer` — Previous setting value.
--
-- **See Also:**
-- `test_fail()`, `test_report()`
public function set_test_abort(integer abort_test)
	integer tmp = abort_on_fail
	abort_on_fail = abort_test

	return tmp
end function

--****
-- ## Reporting

--**
-- Print the final test summary to `stderr`, flush logs, and terminate the
-- process with an exit code suitable for `eutest` and CI.
--
-- Prints the summary line when at least one test failed or verbosity is
-- `TEST_SHOW_ALL`. For normal test files, exits with code `0` when all tests
-- pass and `1` when any test fails. For files whose basename starts with
-- `t_c_` (expected-crash tests), reaching `test_report()` prints a failure
-- notice and exits with `0`.
--
-- > [!WARNING]
-- > Always call `test_report()` once at the end of the test script **from the
-- > main thread**, after all worker threads have been joined.
--
-- **See Also:**
-- `set_test_verbosity()`, `set_wait_on_summary()`, `set_accumulate_summary()`, `test_equal()`
public procedure test_report()
	atom score
	integer fh
	sequence fname
	sequence respc

	if tests_failed > 0 or verbose >= TEST_SHOW_ALL then
		if test_count = 0 then
			score = 100
		else
			score = (tests_passed / test_count) * 100
		end if

		respc = sprintf("%1.f%%", score)
		if equal(respc, "100%") then
			if tests_failed > 0 then
				-- this can happen when the number of tests is huge and the number of fails is tiny.
				respc = "99.99%" -- Cannot have 100% if any tests failed.
			end if
		end if
		printf(2, "  %d tests run, %d passed, %d failed, %s success\n",
			{test_count, tests_passed, tests_failed, respc})
	end if

	if accumulate_on_summary then
		fname = command_line()
		if equal(fname[1], fname[2]) then
			fname = fname[1]
		else
			fname = fname[2]
		end if
		fh = open("unittest.dat", "a")
		printf(fh, "{%d,%d,\"%s\"}\n", {test_count, tests_failed, fname})
		close(fh)
	end if

	add_log({ "summary", test_count, tests_failed, tests_passed, time() - time_start })

	if log_fh != 0 then
		close( log_fh )
		log_fh = 0
	end if
	
	if match("t_c_", filename) = 1 then
		puts(2, "  test should have failed but was a success\n")
		if wait_on_summary then
			console:maybe_any_key("Press a key to exit")
		end if
		abort(0)
	else
		if wait_on_summary then
			console:maybe_any_key("Press a key to exit")
		end if
		abort(tests_failed > 0)
	end if
end procedure

procedure record_result(integer success, sequence name, object a, object b, integer TF = 0)
	test_count += 1

	if success then
		test_passed(name)
	else
		test_failed(name, a, b, TF)
	end if
end procedure

--****
-- ## Tests

--**
-- Assert that `outcome` equals `expected` (with floating-point tolerance).
--
-- Passes if `equal(expected, outcome)` is true, or if both values have the
-- same shape (`equal(0*expected, 0*outcome)`) and the maximum absolute
-- difference is less than `1e-9` or `1e-12 * max(|expected| & |outcome|)`.
-- Pass `expected` before `outcome` so failure messages read clearly.
--
-- **Parameters:**
-- - `name` (`sequence`): Descriptive test case name.
-- - `expected` (`object`): Expected reference value.
-- - `outcome` (`object`): Actual value produced by the code under test.
--
-- **Example:**
-- ```euphoria
-- test_equal("Addition", 4, 2 + 2)
-- test_equal("Floating point", 0.3, 0.1 + 0.2)
-- ```
--
-- **See Also:**
-- `test_not_equal()`, `test_true()`, `test_false()`, `assert()`, `test_pass()`, `test_fail()`, `test_report()`
public procedure test_equal(sequence name, object expected, object outcome)
	integer success

	if equal(expected, outcome ) then
		-- for inf and -inf simple values
		success = 1
	elsif equal(0*expected, 0*outcome) then
		-- for complicated sequences values
		atom abs_diff = math:max( math:abs( expected - outcome ) )
		atom porportional_small = 1e-12*math:max( math:abs( expected ) & math:abs( outcome ) )
		success = abs_diff < porportional_small or abs_diff < 1e-9
	else
		success = 0
	end if
			
	record_result(success, name, expected, outcome)
end procedure

--**
-- Assert that `a` and `b` are not equal.
--
-- For atoms, values are considered unequal when `|a - b| >= 1e-9`. For
-- sequences (or mixed atom/sequence comparisons), exact `not equal(a, b)` is
-- checked with no floating-point fuzz.
--
-- **Parameters:**
-- - `name` (`sequence`): Descriptive test case name.
-- - `a` (`object`): Disallowed / reference value.
-- - `b` (`object`): Actual value produced by the code under test.
--
-- **See Also:**
-- `test_equal()`, `test_true()`, `test_false()`, `test_pass()`, `test_fail()`, `test_report()`
public procedure test_not_equal(sequence name, object a, object b)
	integer success
	if sequence(a) or sequence(b) then
		success = not equal(a,b)
	else
		if a > b then
			success = ((a-b) >= 1e-9)
		else
			success = ((b-a) >= 1e-9)
		end if
	end if
	a = "anything but '" & pretty:pretty_sprint( a, {2,2,1,78,"%d", "%.15g"}) & "'"
	record_result(success, name, a, b)
end procedure

--**
-- Assert that `outcome` is nonzero (truthy).
--
-- Checks `not equal(outcome, 0)` with no floating-point tolerance. Use
-- `test_equal()` when floating-point fuzz is desired.
--
-- **Parameters:**
-- - `name` (`sequence`): Descriptive test case name.
-- - `outcome` (`object`): Actual value expected to be nonzero.
--
-- **See Also:**
-- `test_equal()`, `test_not_equal()`, `test_false()`, `assert()`, `test_pass()`, `test_fail()`, `test_report()`
public procedure test_true(sequence name, object outcome)
	record_result(not equal(outcome,0), name, 1, outcome, 1 )
end procedure

--**
-- Assert that a condition is true, crashing immediately if it fails.
--
-- Like `test_true()`, except a failure also calls `error:crash()` with the test
-- name. For backwards compatibility, if `name` is an atom and `outcome` is a
-- sequence, the two arguments are treated as `(condition, description)`.
--
-- **Parameters:**
-- - `name` (`object`): Test name string (or condition if arguments are swapped).
-- - `outcome` (`object`): Actual condition value expected to be nonzero.
--
-- **See Also:**
-- `test_true()`, `test_equal()`, `test_fail()`, `crash()`, `test_report()`
public procedure assert(object name, object outcome)
	if sequence(name) then
		test_true(name, outcome)
		if equal(outcome,0) then
			error:crash(name)
		end if
	else
		test_true(outcome, name)
		if equal(name,0) then
			error:crash(outcome)
		end if
	end if
end procedure

--**
-- Assert that `outcome` equals `0` (falsy).
--
-- Checks `equal(outcome, 0)` with no floating-point tolerance.
--
-- **Parameters:**
-- - `name` (`sequence`): Descriptive test case name.
-- - `outcome` (`object`): Actual value expected to be `0`.
--
-- **See Also:**
-- `test_equal()`, `test_not_equal()`, `test_true()`, `test_pass()`, `test_fail()`, `test_report()`
public procedure test_false(sequence name, object outcome)
	record_result(equal(outcome, 0), name, 0, outcome, 1)
end procedure

--**
-- Unconditionally record a failed test case.
--
-- **Parameters:**
-- - `name` (`sequence`): Descriptive test case name.
--
-- **See Also:**
-- `test_pass()`, `test_equal()`, `test_true()`, `test_false()`, `assert()`, `test_report()`
public procedure test_fail(sequence name)
	record_result(0, name, 1, 0, 1)
end procedure

--**
-- Unconditionally record a passed test case.
--
-- **Parameters:**
-- - `name` (`sequence`): Descriptive test case name.
--
-- **See Also:**
-- `test_fail()`, `test_equal()`, `test_true()`, `test_false()`, `test_report()`
public procedure test_pass(sequence name)
	record_result(1, name, 1, 1, 1)
end procedure

sequence cmd = command_line()
filename = cmd[2]


-- strip off path information
while find( filesys:SLASH, filename ) do
	filename = filename[find( filesys:SLASH, filename )+1..$]
end while

for i = 3 to length(cmd) do
	if equal(cmd[i], "-all") then
		set_test_verbosity(TEST_SHOW_ALL)
	elsif equal(cmd[i], "-failed") then
		set_test_verbosity(TEST_SHOW_FAILED_ONLY)
	elsif equal(cmd[i], "-wait") then
		set_wait_on_summary(1)
	elsif search:begins(cmd[i], "-accumulate") then
		set_accumulate_summary(1)
	elsif equal(cmd[i], "-log") then
		log_fh = open("unittest.log", "a")
		if log_fh = -1 then
			puts(2,"Cannot open unittest.log for append.\n")
			abort(1)
		end if
		add_log({"file", filename})
	end if
end for

ifdef not CRASH then



function test_crash( object o )
	test_fail( "unittesting crashed" )
	test_report()
	o = 0
	return o
end function
error:crash_routine( routine_id( "test_crash" ) )

end ifdef
