include std/unittest.e
include std/error.e
include std/try.e

integer g_state = 100

function safe_divide(atom a, atom b)
	if b = 0 then
		integer z = 0
		return a / z
	end if
	return a / b
end function

function mutate_then_crash(integer bad_val)
	g_state = bad_val
	crash("aborted after mutating global state")
	return 0
end function

function runtime_type_error()
	-- Triggers a real C runtime RTFatal in both eui and euc
	atom sv = shared_create("not-a-number")
	return shared_add(sv, 1)
end function

procedure risky_proc(integer should_fail)
	if should_fail then
		crash("intentional proc failure")
	end if
end procedure

-- Test 1: try_call success
sequence ok_res = try_call(routine_id("safe_divide"), {84, 2})
test_equal("try_call success tag", TRY_OK, ok_res[1])
test_equal("try_call success value", 42, ok_res[2])

-- Test 2: try_call division by zero
sequence err_div = try_call(routine_id("safe_divide"), {10, 0})
test_equal("try_call div-by-zero tag", TRY_ERROR, err_div[1])
test_true("try_call div-by-zero returns non-empty error string", sequence(err_div[2]) and length(err_div[2]) > 0)

-- Test 3: natural global rollback when worker mutates global before crashing
sequence err_rb = try_call(routine_id("mutate_then_crash"), {99999})
test_equal("try_call rollback crash tag", TRY_ERROR, err_rb[1])
test_true("try_call rollback error message preserved", match("aborted after mutating", err_rb[2]) > 0)
test_equal("main global g_state untouched (natural rollback)", 100, g_state)

-- Test 4: C runtime RTFatal captured cleanly
sequence err_rt = try_call(routine_id("runtime_type_error"), {})
test_equal("try_call C runtime RTFatal tag", TRY_ERROR, err_rt[1])
test_true("try_call C runtime message mentions numeric", match("numeric", err_rt[2]) > 0)

-- Test 5: try_proc success and crash
sequence p_ok = try_proc(routine_id("risky_proc"), {0})
test_equal("try_proc success", {TRY_OK, 0}, p_ok)

sequence p_err = try_proc(routine_id("risky_proc"), {1})
test_equal("try_proc failure tag", TRY_ERROR, p_err[1])
test_true("try_proc error contains message", match("intentional proc failure", p_err[2]) > 0)

-- Test 6: try_or convenience helper
test_equal("try_or returns result on success", 25, try_or(routine_id("safe_divide"), {50, 2}, -1))
test_equal("try_or returns fallback on error", -1, try_or(routine_id("safe_divide"), {50, 0}, -1))

test_report()
