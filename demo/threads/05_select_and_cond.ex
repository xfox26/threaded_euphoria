--****
-- Demo 05: Multiplexing with `chan_select()` & Condition Variable Barriers (`cond_*`)
-- Level: 5 (Intermediate / Advanced)
--
-- Concepts covered:
--   * Waiting on multiple channels simultaneously with `chan_select()` + timeout
--   * Combining data channels with a cancellation channel (`chan_close` -> `SELECT_CLOSED`)
--   * Coordinating a group of threads with `mutex_*` + `cond_*` (`cond_wait`, `cond_broadcast`)
--   * Checking for timeouts safely with `cond_timedwait()`
--
-- Run:
--   eui demo/threads/05_select_and_cond.ex
--

include std/thread.e

-- Part A: Two event sources with different cadences + a cancellation channel
procedure sensor_worker(sequence name, atom out_ch, atom cancel_ch, atom interval_s, integer count)
	for i = 1 to count do
		-- Sleep or exit early if cancel_ch is closed
		sequence sel = chan_select({cancel_ch}, interval_s)
		if sel[1] = SELECT_CLOSED then
			exit
		end if
		integer st = chan_send(out_ch, sprintf("%s#%d", {name, i}))
		if st = CHAN_CLOSED then
			exit
		end if
	end for
end procedure

procedure demo_chan_select()
	printf(1, "Part A: Go-style chan_select() across multiple sensors + timeout\n")

	atom temp_ch   = chan_create(4)
	atom humid_ch  = chan_create(4)
	atom cancel_ch = chan_create(1)

	integer rid = routine_id("sensor_worker")
	atom t1 = thread_create(rid, {"TEMP",  temp_ch,  cancel_ch, 0.025, 4}, 1)
	atom t2 = thread_create(rid, {"HUMID", humid_ch, cancel_ch, 0.040, 3}, 1)

	integer received = 0
	integer timeouts = 0
	while received < 7 do
		-- Multiplex across both sensor channels with a 15ms timeout
		sequence ev = chan_select({temp_ch, humid_ch}, 0.015)
		if ev[1] = SELECT_RECV then
			received += 1
			printf(1, "  [select] channel #%d delivered -> %s\n", {ev[2], ev[3]})
		elsif ev[1] = SELECT_TIMEOUT then
			timeouts += 1
		end if
	end while

	chan_close(cancel_ch)
	sequence j1 = thread_join(t1)
	sequence j2 = thread_join(t2)
	if length(j1) and length(j2) then end if

	printf(1, "  Received all %d events (observed %d non-fatal timeouts while waiting)\n\n",
		{received, timeouts})

	chan_destroy(temp_ch)
	chan_destroy(humid_ch)
	chan_destroy(cancel_ch)
end procedure

-- Part B: Condition variable start-gate barrier (all runners start at the exact same signal)
function runner_worker(integer id, atom mtx, atom cv, atom ready_sv, atom go_sv)
	mutex_lock(mtx)
	object arrived = shared_add(ready_sv, 1)
	printf(1, "  [runner #%d] ready at starting gate (%d arrived)\n", {id, arrived})
	while shared_get(go_sv) = 0 do
		cond_wait(cv, mtx)
	end while
	mutex_unlock(mtx)

	-- Sprint!
	thread_sleep(0.01 * id)
	return id * 100
end function

procedure demo_cond_barrier()
	printf(1, "Part B: Mutex + Condition Variable start-gate barrier (cond_broadcast)\n")

	integer NUM_RUNNERS = 4
	atom mtx      = mutex_create()
	atom cv       = cond_create()
	atom ready_sv = shared_create(0)
	atom go_sv    = shared_create(0)

	-- Quick demonstration of cond_timedwait returning 0 when no signal arrives
	mutex_lock(mtx)
	integer pre_woken = cond_timedwait(cv, mtx, 0.01)
	mutex_unlock(mtx)
	printf(1, "  Pre-check cond_timedwait(10ms) -> woken=%d (expected 0 = timed out)\n", {pre_woken})

	sequence tids = repeat(0, NUM_RUNNERS)
	integer rid = routine_id("runner_worker")
	for i = 1 to NUM_RUNNERS do
		tids[i] = thread_create(rid, {i, mtx, cv, ready_sv, go_sv}, 1)
	end for

	-- Wait until every runner reaches the gate
	while shared_get(ready_sv) < NUM_RUNNERS do
		thread_sleep(0.005)
	end while

	printf(1, "  [starter] ALL READY — broadcasting GO signal!\n")
	mutex_lock(mtx)
	shared_set(go_sv, 1)
	cond_broadcast(cv)
	mutex_unlock(mtx)

	integer total = 0
	for i = 1 to NUM_RUNNERS do
		sequence jr = thread_join(tids[i])
		printf(1, "  [starter] runner #%d finished -> score=%d\n", {i, jr[2]})
		total += jr[2]
	end for
	printf(1, "  Total barrier score = %d (expected 1000)\n", {total})

	shared_destroy(go_sv)
	shared_destroy(ready_sv)
	cond_destroy(cv)
	mutex_destroy(mtx)
end procedure

procedure main()
	printf(1, "=== Demo 05: chan_select() & Condition Variables ===\n\n")
	demo_chan_select()
	demo_cond_barrier()
	printf(1, "\nDemo 05 completed successfully.\n")
end procedure

main()
