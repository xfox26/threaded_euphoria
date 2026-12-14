include std/unittest.e
include std/thread.e

-- Test 1: non-blocking poll (timeout = 0) & timed timeout (timeout > 0)
procedure test_select_timeouts()
	atom ch1 = chan_create(2)
	atom ch2 = chan_create(2)

	sequence r0 = chan_select({ch1, ch2}, 0)
	test_equal("non-blocking select empty -> SELECT_TIMEOUT", SELECT_TIMEOUT, r0[1])
	test_equal("non-blocking select index = 0", 0, r0[2])

	sequence rt = chan_select({ch1, ch2}, 0.03)
	test_equal("timed select empty -> SELECT_TIMEOUT", SELECT_TIMEOUT, rt[1])

	-- Now put a value in ch2 and poll
	test_equal("send ch2 ok", CHAN_OK, chan_send(ch2, "hello"))
	sequence r1 = chan_select({ch1, ch2}, 0)
	test_equal("select received ready ch2", SELECT_RECV, r1[1])
	test_equal("select matched case index 2", 2, r1[2])
	test_equal("select payload matches", "hello", r1[3])

	chan_destroy(ch1)
	chan_destroy(ch2)
end procedure

-- Test 2: blocking select multiplexing across two producer workers
procedure delayed_producer(atom ch, atom delay_s, object payload)
	thread_sleep(delay_s)
	integer st = chan_send(ch, payload)
	if st then end if
end procedure

procedure test_select_multiplex_recv()
	atom fast_ch = chan_create(1)
	atom slow_ch = chan_create(1)

	atom t1 = thread_create(routine_id("delayed_producer"), {slow_ch, 0.06, "slow"}, 1)
	atom t2 = thread_create(routine_id("delayed_producer"), {fast_ch, 0.01, "fast"}, 1)

	sequence first = chan_select({slow_ch, fast_ch}, 2.0)
	sequence second = chan_select({slow_ch, fast_ch}, 2.0)

	test_equal("first select recv ok", SELECT_RECV, first[1])
	test_equal("second select recv ok", SELECT_RECV, second[1])
	-- Fast channel should arrive first (index 2), then slow (index 1)
	test_equal("fast arrived first", {2, "fast"}, {first[2], first[3]})
	test_equal("slow arrived second", {1, "slow"}, {second[2], second[3]})

	sequence j1 = thread_join(t1)
	sequence j2 = thread_join(t2)
	test_equal("producer 1 joined", JOIN_OK, j1[1])
	test_equal("producer 2 joined", JOIN_OK, j2[1])

	chan_destroy(fast_ch)
	chan_destroy(slow_ch)
end procedure

-- Test 3: SELECT_SEND when a buffered channel frees space
procedure delayed_drainer(atom ch)
	thread_sleep(0.02)
	sequence r = chan_recv(ch)
	if length(r) then end if
end procedure

procedure test_select_send_and_close()
	atom full_ch = chan_create(1)
	atom empty_ch = chan_create(1)

	test_equal("prefill full_ch", CHAN_OK, chan_send(full_ch, 100))

	atom td = thread_create(routine_id("delayed_drainer"), {full_ch}, 1)

	-- Block in select trying to send to full_ch or recv from empty_ch
	sequence sr = chan_select({{SELECT_SEND, full_ch, 200}, {SELECT_RECV, empty_ch}}, 2.0)
	test_equal("select send succeeded once drained", SELECT_SEND, sr[1])
	test_equal("select send matched case 1", 1, sr[2])

	sequence drained = chan_recv(full_ch)
	test_equal("sent value received from full_ch", {CHAN_OK, 200}, drained)

	sequence jd = thread_join(td)
	test_equal("drainer joined", JOIN_OK, jd[1])

	-- Closing a channel wakes select with SELECT_CLOSED
	chan_close(empty_ch)
	sequence cr = chan_select({full_ch, empty_ch}, 1.0)
	test_equal("select detects closed channel", SELECT_CLOSED, cr[1])
	test_equal("closed channel is index 2", 2, cr[2])

	chan_destroy(full_ch)
	chan_destroy(empty_ch)
end procedure

-- Test 4: Unbuffered rendezvous channel in chan_select
procedure unbuf_sender(atom uch, integer val)
	thread_sleep(0.015)
	integer st = chan_send(uch, val)
	if st then end if
end procedure

procedure test_select_unbuffered()
	atom uch = chan_create(0)
	atom dummy = chan_create(1)

	atom ts = thread_create(routine_id("unbuf_sender"), {uch, 777}, 1)
	sequence r = chan_select({dummy, uch}, 2.0)
	test_equal("unbuffered select recv ok", SELECT_RECV, r[1])
	test_equal("unbuffered matched index 2", 2, r[2])
	test_equal("unbuffered payload 777", 777, r[3])

	sequence js = thread_join(ts)
	test_equal("unbuf sender joined", JOIN_OK, js[1])

	chan_destroy(uch)
	chan_destroy(dummy)
end procedure

test_select_timeouts()
test_select_multiplex_recv()
test_select_send_and_close()
test_select_unbuffered()

test_report()
