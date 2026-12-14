include std/unittest.e
include std/error.e
include std/thread.e

function div_zero_worker(integer n)
	integer z = 0
	return n / z
end function

function explicit_crash_worker(sequence msg)
	crash(msg)
	return 0
end function

function healthy_worker(integer x)
	thread_sleep(0.02)
	return x * x
end function

-- 1. Default crash policy is THREAD_CRASH_ISOLATE
test_equal("default crash policy is ISOLATE", THREAD_CRASH_ISOLATE, thread_get_crash_policy())
thread_set_crash_policy(THREAD_CRASH_ABORT)
test_equal("crash policy set to ABORT", THREAD_CRASH_ABORT, thread_get_crash_policy())
thread_set_crash_policy(THREAD_CRASH_ISOLATE)
test_equal("crash policy restored to ISOLATE", THREAD_CRASH_ISOLATE, thread_get_crash_policy())

-- 2. Divide-by-zero in worker is captured cleanly; status becomes THREAD_ERROR; thread_error() works
atom t_div = thread_create(routine_id("div_zero_worker"), {100}, 1)
-- Wait until worker transitions to THREAD_ERROR
integer polls = 0
while thread_status(t_div) = THREAD_RUNNING and polls < 200 do
	thread_sleep(0.005)
	polls += 1
end while
test_equal("crashed worker status is THREAD_ERROR", THREAD_ERROR, thread_status(t_div))
sequence err_pre = thread_error(t_div)
test_true("thread_error() non-empty before join", length(err_pre) > 0)
test_true("thread_error() mentions divide by 0", match("divide by 0", err_pre) > 0)

sequence r_div = thread_join(t_div)
test_equal("div_zero join returns JOIN_ERROR", JOIN_ERROR, r_div[1])
test_equal("join error matches thread_error()", err_pre, r_div[2])
test_equal("thread_error() empty after join", "", thread_error(t_div))

-- 3. Concurrent mix of crashing workers and healthy workers
atom t_ok1 = thread_create(routine_id("healthy_worker"), {9}, 1)
atom t_cr1 = thread_create(routine_id("explicit_crash_worker"), {"boom-worker-1"}, 1)
atom t_ok2 = thread_create(routine_id("healthy_worker"), {12}, 1)
atom t_cr2 = thread_create(routine_id("explicit_crash_worker"), {"boom-worker-2"}, 1)

sequence r_ok1 = thread_join(t_ok1)
sequence r_cr1 = thread_join(t_cr1)
sequence r_ok2 = thread_join(t_ok2)
sequence r_cr2 = thread_join(t_cr2)

test_equal("healthy worker 1 JOIN_OK", {JOIN_OK, 81}, r_ok1)
test_equal("healthy worker 2 JOIN_OK", {JOIN_OK, 144}, r_ok2)
test_equal("crash worker 1 JOIN_ERROR", JOIN_ERROR, r_cr1[1])
test_true("crash worker 1 message preserved", match("boom-worker-1", r_cr1[2]) > 0)
test_equal("crash worker 2 JOIN_ERROR", JOIN_ERROR, r_cr2[1])
test_true("crash worker 2 message preserved", match("boom-worker-2", r_cr2[2]) > 0)

test_report()
