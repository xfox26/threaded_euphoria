include std/unittest.e
include std/thread.e

function waiter_select(sequence tok, atom work_ch)
	sequence r = chan_select({{SELECT_RECV, cancel_chan(tok)}, {SELECT_RECV, work_ch}}, 5.0)
	if r[1] = SELECT_CLOSED and r[2] = 1 then
		return "canceled"
	end if
	return "other"
end function

function waiter_cancel_wait(sequence tok)
	return cancel_wait(tok, 5.0)
end function

-- 1. Basic create / fire (idempotent) / is_set / destroy
sequence tok1 = cancel_create()
test_equal("fresh token is not set", 0, cancel_is_set(tok1))
test_equal("cancel_wait times out when unset", 0, cancel_wait(tok1, 0.05))
cancel_fire(tok1)
cancel_fire(tok1) -- idempotent
test_equal("fired token is set", 1, cancel_is_set(tok1))
test_equal("cancel_wait returns 1 immediately", 1, cancel_wait(tok1, 0.05))
cancel_destroy(tok1)

-- 2. Multiple workers awakened immediately via chan_select() and cancel_wait()
sequence tok2 = cancel_create()
atom work_ch = chan_create(0)
atom t1 = thread_create(routine_id("waiter_select"), {tok2, work_ch}, 1)
atom t2 = thread_create(routine_id("waiter_select"), {tok2, work_ch}, 1)
atom t3 = thread_create(routine_id("waiter_cancel_wait"), {tok2}, 1)

thread_sleep(0.05)
cancel_fire(tok2)

sequence r1 = thread_join(t1)
sequence r2 = thread_join(t2)
sequence r3 = thread_join(t3)

test_equal("worker 1 woke from chan_select", {JOIN_OK, "canceled"}, r1)
test_equal("worker 2 woke from chan_select", {JOIN_OK, "canceled"}, r2)
test_equal("worker 3 woke from cancel_wait", {JOIN_OK, 1}, r3)

chan_destroy(work_ch)
cancel_destroy(tok2)

-- 3. Deadline expiration
sequence tok3 = cancel_create(0.05)
test_equal("deadline token waits until expiry", 1, cancel_wait(tok3, 2.0))
test_equal("expired deadline token is set", 1, cancel_is_set(tok3))
cancel_destroy(tok3)

test_report()
