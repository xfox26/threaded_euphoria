include std/unittest.e
include std/thread.e

-- Test 1: cond_timedwait timeout when nobody signals
procedure test_cond_timeout()
	atom mtx = mutex_create()
	atom cv = cond_create()

	mutex_lock(mtx)
	integer woken = cond_timedwait(cv, mtx, 0.03)
	mutex_unlock(mtx)

	test_equal("cond_timedwait returns 0 on timeout", 0, woken)

	cond_destroy(cv)
	mutex_destroy(mtx)
end procedure

-- Test 2: cond_signal wakes a waiter cleanly
procedure signaler_worker(atom mtx, atom cv, atom ready_sv)
	thread_sleep(0.02)
	mutex_lock(mtx)
	shared_set(ready_sv, 1)
	cond_signal(cv)
	mutex_unlock(mtx)
end procedure

procedure test_cond_signal()
	atom mtx = mutex_create()
	atom cv = cond_create()
	atom ready_sv = shared_create(0)

	atom tid = thread_create(routine_id("signaler_worker"), {mtx, cv, ready_sv}, 1)

	mutex_lock(mtx)
	while shared_get(ready_sv) = 0 do
		cond_wait(cv, mtx)
	end while
	integer val = shared_get(ready_sv)
	mutex_unlock(mtx)

	sequence jr = thread_join(tid)
	test_equal("signaler worker joined ok", JOIN_OK, jr[1])
	test_equal("cond_wait observed predicate = 1", 1, val)

	shared_destroy(ready_sv)
	cond_destroy(cv)
	mutex_destroy(mtx)
end procedure

-- Test 3: cond_broadcast wakes multiple waiting workers (start-gate barrier)
function barrier_worker(integer id, atom mtx, atom cv, atom arrived_sv, atom go_sv)
	mutex_lock(mtx)
	object n = shared_add(arrived_sv, 1)
	if n then end if
	while shared_get(go_sv) = 0 do
		integer ok = cond_timedwait(cv, mtx, 2.0)
		if ok = 0 and shared_get(go_sv) = 0 then
			mutex_unlock(mtx)
			return -1
		end if
	end while
	mutex_unlock(mtx)
	return id * 10
end function

procedure test_cond_broadcast()
	integer NW = 6
	atom mtx = mutex_create()
	atom cv = cond_create()
	atom arrived_sv = shared_create(0)
	atom go_sv = shared_create(0)

	sequence tids = repeat(0, NW)
	for i = 1 to NW do
		tids[i] = thread_create(routine_id("barrier_worker"), {i, mtx, cv, arrived_sv, go_sv}, 1)
	end for

	-- Wait until all workers have entered the barrier
	while shared_get(arrived_sv) < NW do
		thread_sleep(0.005)
	end while

	-- Release all workers simultaneously
	mutex_lock(mtx)
	shared_set(go_sv, 1)
	cond_broadcast(cv)
	mutex_unlock(mtx)

	integer sum = 0
	for i = 1 to NW do
		sequence jr = thread_join(tids[i])
		test_equal(sprintf("barrier worker %d ok", {i}), JOIN_OK, jr[1])
		sum += jr[2]
	end for
	test_equal("all 6 barrier workers completed", 210, sum)

	shared_destroy(go_sv)
	shared_destroy(arrived_sv)
	cond_destroy(cv)
	mutex_destroy(mtx)
end procedure

test_cond_timeout()
test_cond_signal()
test_cond_broadcast()

test_report()
