include std/unittest.e
include std/thread.e

function trylock_worker(atom mtx)
	integer got = mutex_trylock(mtx)
	if got then
		mutex_unlock(mtx)
	end if
	return got
end function

procedure protected_inc_worker(atom mtx, atom sv, integer iters)
	-- Deliberately non-atomic get + set protected ONLY by user mutex!
	for i = 1 to iters do
		mutex_lock(mtx)
		integer cur = shared_get(sv)
		shared_set(sv, cur + 1)
		mutex_unlock(mtx)
	end for
end procedure

-- 1. trylock succeeds when free and fails when locked by another thread
atom mtx = mutex_create()
test_true("mutex handle >= 1", mtx >= 1)

test_equal("trylock on free mutex returns 1", 1, mutex_trylock(mtx))
-- While main holds mtx, another thread's trylock MUST return 0!
atom t_busy = thread_create(routine_id("trylock_worker"), {mtx}, 1)
sequence r_busy = thread_join(t_busy)
test_equal("trylock_worker JOIN_OK", JOIN_OK, r_busy[1])
test_equal("trylock by other thread while locked returns 0", 0, r_busy[2])

mutex_unlock(mtx)

-- Now that mtx is unlocked, another thread's trylock MUST return 1!
atom t_free = thread_create(routine_id("trylock_worker"), {mtx}, 1)
sequence r_free = thread_join(t_free)
test_equal("trylock_worker (free) JOIN_OK", JOIN_OK, r_free[1])
test_equal("trylock by other thread when free returns 1", 1, r_free[2])

-- 2. Mutual exclusion under real contention (6 workers x 500 non-atomic get/set = 3000)
atom sv = shared_create(0)
sequence tids = {}
for w = 1 to 6 do
	tids = append(tids, thread_create(routine_id("protected_inc_worker"), {mtx, sv, 500}, 1))
end for
for w = 1 to length(tids) do
	sequence r = thread_join(tids[w])
	test_equal(sprintf("protected_inc_worker %d JOIN_OK", {w}), JOIN_OK, r[1])
end for
test_equal("mutex-protected non-atomic counter exact = 3000", 3000, shared_get(sv))

shared_destroy(sv)
mutex_destroy(mtx)

test_report()
