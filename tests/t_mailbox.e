include std/unittest.e
include std/thread.e

function echo_worker()
	sequence collected = {}
	while 1 do
		object msg = thread_recv()
		if equal(msg, "STOP") then
			exit
		end if
		collected = append(collected, msg)
	end while
	-- Send reply back to main's mailbox (tid = 0)
	integer ok = thread_send(0, {"ECHO_DONE", thread_self(), collected})
	return ok
end function

procedure ping_pong_worker(atom peer_tid)
	object m = thread_recv()
	integer ok = thread_send(peer_tid, {m, "PONG"})
	if ok then end if
end procedure

procedure receiver_worker(atom out_sv)
	object m = thread_recv()
	shared_set(out_sv, m)
end procedure

-- 1. Empty main mailbox try_recv
sequence tr0 = thread_try_recv()
test_equal("initial main try_recv is CHAN_EMPTY", CHAN_EMPTY, tr0[1])

-- 2. Send messages to a SUSPENDED thread before starting it (must queue & deliver in FIFO!)
atom w1 = thread_create(routine_id("echo_worker"), {}, 0)
test_equal("send to suspended thread #1", 1, thread_send(w1, 123))
test_equal("send to suspended thread #2", 1, thread_send(w1, 3.14))
test_equal("send to suspended thread #3", 1, thread_send(w1, {"nested", {1, 2}}))
test_equal("send STOP to suspended thread", 1, thread_send(w1, "STOP"))

test_equal("start w1", 1, thread_start(w1))
sequence reply = thread_recv()
test_equal("main received reply tag", "ECHO_DONE", reply[1])
test_equal("reply came from w1", w1, reply[2])
test_equal("w1 preserved FIFO order & complex payloads",
	{123, 3.14, {"nested", {1, 2}}}, reply[3])

sequence j1 = thread_join(w1)
test_equal("w1 join OK", JOIN_OK, j1[1])
test_equal("w1 thread_send(0) returned 1", 1, j1[2])

-- 3. Send to non-existent / already-joined thread returns 0
test_equal("send to joined tid returns 0", 0, thread_send(w1, "late"))
test_equal("send to bogus tid returns 0", 0, thread_send(777777, "ghost"))

-- 4. Worker-to-worker mailbox forwarding
atom sv_res = shared_create(0)
atom w_recv = thread_create(routine_id("receiver_worker"), {sv_res}, 1)
atom w_ping = thread_create(routine_id("ping_pong_worker"), {w_recv}, 1)
test_equal("send PING to w_ping", 1, thread_send(w_ping, "PING"))

sequence jr = thread_join(w_recv)
sequence jp = thread_join(w_ping)
test_equal("w_recv JOIN_OK", JOIN_OK, jr[1])
test_equal("w_ping JOIN_OK", JOIN_OK, jp[1])
test_equal("w_recv got forwarded payload", {"PING", "PONG"}, shared_get(sv_res))
shared_destroy(sv_res)

-- 5. Self-send to main mailbox + try_recv
test_equal("main send to self (0)", 1, thread_send(0, "self-msg"))
sequence tr1 = thread_try_recv()
test_equal("try_recv got CHAN_OK", CHAN_OK, tr1[1])
test_equal("try_recv got self-msg", "self-msg", tr1[2])
sequence tr2 = thread_try_recv()
test_equal("try_recv after drain is CHAN_EMPTY", CHAN_EMPTY, tr2[1])

test_report()
