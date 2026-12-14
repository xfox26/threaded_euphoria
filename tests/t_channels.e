include std/unittest.e
include std/thread.e

procedure buf_producer(atom ch, integer start_v, integer count)
	for i = 0 to count - 1 do
		integer st = chan_send(ch, start_v + i)
		if st != CHAN_OK then exit end if
	end for
end procedure

function buf_consumer(atom ch)
	atom total = 0
	integer cnt = 0
	while 1 do
		sequence item = chan_recv(ch)
		if item[1] != CHAN_OK then exit end if
		total += item[2]
		cnt += 1
	end while
	return {cnt, total}
end function

procedure unbuf_sender(atom ch, sequence values)
	for i = 1 to length(values) do
		integer st = chan_send(ch, values[i])
		if st != CHAN_OK then exit end if
	end for
end procedure

function blocked_sender(atom ch)
	return chan_send(ch, "will-be-cancelled-on-close")
end function

-- 1. Buffered channel single-thread semantics (cap, len, try_send, try_recv, FIFO, close drain)
atom ch = chan_create(3)
test_equal("chan_cap is 3", 3, chan_cap(ch))
test_equal("initial chan_len is 0", 0, chan_len(ch))
test_equal("initial chan_is_closed is 0", 0, chan_is_closed(ch))

sequence tr = chan_try_recv(ch)
test_equal("empty try_recv is CHAN_EMPTY", CHAN_EMPTY, tr[1])

test_equal("try_send #1", CHAN_OK, chan_try_send(ch, "first"))
test_equal("try_send #2", CHAN_OK, chan_try_send(ch, 200))
test_equal("try_send #3", CHAN_OK, chan_try_send(ch, {3, 4}))
test_equal("chan_len is 3", 3, chan_len(ch))
test_equal("try_send #4 on full returns CHAN_FULL", CHAN_FULL, chan_try_send(ch, "overflow"))

-- Close while items remain: buffered items MUST drain in FIFO before CHAN_CLOSED
chan_close(ch)
chan_close(ch) -- idempotent
test_equal("chan_is_closed is 1", 1, chan_is_closed(ch))
test_equal("send on closed returns CHAN_CLOSED", CHAN_CLOSED, chan_send(ch, "nope"))
test_equal("try_send on closed returns CHAN_CLOSED", CHAN_CLOSED, chan_try_send(ch, "nope"))

sequence r1 = chan_recv(ch)
sequence r2 = chan_try_recv(ch)
sequence r3 = chan_recv(ch)
sequence r4 = chan_recv(ch)
sequence r5 = chan_try_recv(ch)
test_equal("drain #1 FIFO", {CHAN_OK, "first"}, r1)
test_equal("drain #2 FIFO", {CHAN_OK, 200}, r2)
test_equal("drain #3 FIFO", {CHAN_OK, {3, 4}}, r3)
test_equal("recv after drain is CHAN_CLOSED", {CHAN_CLOSED, 0}, r4)
test_equal("try_recv after drain is CHAN_CLOSED", {CHAN_CLOSED, 0}, r5)
chan_destroy(ch)

-- 2. Multi-producer / multi-consumer buffered channel stress (4 producers x 500 = 2000 items)
atom mch = chan_create(16)
sequence prods = {}
sequence cons = {}
for c = 1 to 4 do
	cons = append(cons, thread_create(routine_id("buf_consumer"), {mch}, 1))
end for
for p = 1 to 4 do
	prods = append(prods, thread_create(routine_id("buf_producer"), {mch, (p - 1) * 500 + 1, 500}, 1))
end for
for p = 1 to 4 do
	sequence jp = thread_join(prods[p])
	test_equal(sprintf("prod %d JOIN_OK", {p}), JOIN_OK, jp[1])
end for
chan_close(mch)

integer got_cnt = 0
atom got_sum = 0
for c = 1 to 4 do
	sequence jc = thread_join(cons[c])
	test_equal(sprintf("cons %d JOIN_OK", {c}), JOIN_OK, jc[1])
	got_cnt += jc[2][1]
	got_sum += jc[2][2]
end for
test_equal("MPMC exact count = 2000", 2000, got_cnt)
test_equal("MPMC exact sum = 2001000", 2001000, got_sum)
chan_destroy(mch)

-- 3. Unbuffered channel (cap = 0) synchronous rendezvous
atom uch = chan_create(0)
test_equal("unbuffered cap is 0", 0, chan_cap(uch))
test_equal("unbuffered try_send with no receiver is CHAN_FULL", CHAN_FULL, chan_try_send(uch, 1))
sequence utr = chan_try_recv(uch)
test_equal("unbuffered try_recv with no sender is CHAN_EMPTY", CHAN_EMPTY, utr[1])

sequence expected = {"one", 2, 3.5, {4, 5}}
atom us = thread_create(routine_id("unbuf_sender"), {uch, expected}, 1)
sequence received = {}
for i = 1 to length(expected) do
	sequence item = chan_recv(uch)
	test_equal(sprintf("unbuf recv #%d OK", {i}), CHAN_OK, item[1])
	received = append(received, item[2])
end for
test_equal("unbuf exact sequence", expected, received)
sequence jus = thread_join(us)
test_equal("unbuf sender JOIN_OK", JOIN_OK, jus[1])

-- 4. Closing unbuffered channel unblocks a waiting sender cleanly with CHAN_CLOSED
atom bsender = thread_create(routine_id("blocked_sender"), {uch}, 1)
thread_sleep(0.03)
chan_close(uch)
sequence jbs = thread_join(bsender)
test_equal("blocked sender JOIN_OK", JOIN_OK, jbs[1])
test_equal("blocked sender woke with CHAN_CLOSED", CHAN_CLOSED, jbs[2])
chan_destroy(uch)

test_report()
