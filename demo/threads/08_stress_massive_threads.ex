--****
-- Demo 08: Massive Concurrency Stress Test & Throughput Benchmark
-- Level: 8 (Stress & Benchmark)
--
-- Three high-load stages validating runtime stability, memory cleanup, and throughput:
--   Stage 1: Massive thread creation waves (spawn -> atomic shared_add + local alloc -> join)
--   Stage 2: Channel & mailbox storm (16 producers + 16 consumers = 16,000 messages,
--            verified with exact arithmetic checksum across both channel and main mailbox)
--   Stage 3: Concurrent error isolation under load (16 mixed healthy & crashing workers)
--
-- Usage:
--   eui demo/threads/08_stress_massive_threads.ex [waves] [threads_per_wave]
--   euc demo/threads/08_stress_massive_threads.ex && ./08_stress_massive_threads 10 50
--
-- Defaults: 5 waves x 32 threads/wave = 160 wave threads (+ 48 in stages 2 & 3 = 208 total)
--

include std/error.e
include std/get.e
include std/thread.e

function parse_pos_int(sequence s, integer default_val)
	sequence r = value(s)
	if r[1] = GET_SUCCESS and integer(r[2]) and r[2] > 0 then
		return r[2]
	end if
	return default_val
end function

-- Stage 1 worker: allocates local sequences + performs atomic shared_add contention
function burst_worker(integer wave, integer idx, atom shared_ops)
	atom acc = 0
	sequence buf = repeat(0, 64)
	for i = 1 to 64 do
		buf[i] = (wave * 1000 + idx + i)
		acc += buf[i]
	end for
	for k = 1 to 500 do
		object v = shared_add(shared_ops, 1)
		if v then end if
	end for
	return acc
end function

-- Stage 2 producer: sends deterministic numbers into a shared buffered channel
procedure storm_producer(integer pid, integer msgs_per_prod, atom ch)
	integer base = (pid - 1) * msgs_per_prod
	for i = 1 to msgs_per_prod do
		integer st = chan_send(ch, base + i)
		if st = CHAN_CLOSED then
			exit
		end if
	end for
end procedure

-- Stage 2 consumer: drains the channel and forwards partial sum to main's mailbox (tid = 0)
procedure storm_consumer(integer cid, atom ch)
	atom partial = 0
	integer count = 0
	while 1 do
		sequence item = chan_recv(ch)
		if item[1] = CHAN_CLOSED then
			exit
		end if
		partial += item[2]
		count += 1
	end while
	integer ok = thread_send(0, {cid, count, partial})
	if ok then end if
end procedure

-- Stage 3 worker: even indices succeed, odd indices intentionally crash under isolation
function mixed_isolation_worker(integer idx)
	if remainder(idx, 2) = 1 then
		crash(sprintf("isolated stress error #%d", {idx}))
	end if
	return idx * 10
end function

procedure main()
	sequence args = command_line()
	integer waves = 5
	integer per_wave = 32
	if length(args) >= 3 then
		waves = parse_pos_int(args[3], waves)
	end if
	if length(args) >= 4 then
		per_wave = parse_pos_int(args[4], per_wave)
	end if

	integer total_wave_threads = waves * per_wave
	integer producers = 16
	integer consumers = 16
	integer msgs_per_prod = 1000
	integer total_msgs = producers * msgs_per_prod
	integer mixed_count = 16

	printf(1, "=================================================================\n")
	printf(1, "  Demo 08: Massive Concurrency Stress Test (Threaded Euphoria)\n")
	printf(1, "=================================================================\n")
	printf(1, "Logical CPUs : %d\n", {thread_cpu_count()})
	printf(1, "Stage 1 cfg  : %d waves x %d concurrent threads = %d threads\n",
		{waves, per_wave, total_wave_threads})
	printf(1, "Stage 2 cfg  : %d producers + %d consumers = %d messages\n\n",
		{producers, consumers, total_msgs})

	atom t_all = time()
	integer failures = 0

	-- ---------------------------------------------------------------------
	-- Stage 1: Massive thread creation & shared_add contention waves
	-- ---------------------------------------------------------------------
	atom shared_ops = shared_create(0)
	integer burst_rid = routine_id("burst_worker")
	atom t1 = time()
	integer done_threads = 0

	for w = 1 to waves do
		sequence tids = repeat(0, per_wave)
		for i = 1 to per_wave do
			tids[i] = thread_create(burst_rid, {w, i, shared_ops}, 1)
		end for
		for i = 1 to per_wave do
			sequence jr = thread_join(tids[i])
			if jr[1] != JOIN_OK then
				printf(1, "  [FAIL] wave %d worker %d error: %s\n", {w, i, jr[2]})
				failures += 1
			end if
			done_threads += 1
		end for
		printf(1, "  [Stage 1] Wave %d/%d done (%d/%d threads OK, shared_ops=%.0f)\n",
			{w, waves, done_threads, total_wave_threads, shared_get(shared_ops)})
	end for

	atom dt1 = time() - t1
	if dt1 <= 0 then dt1 = 0.001 end if
	atom expected_ops = total_wave_threads * 500
	atom actual_ops = shared_get(shared_ops)
	if actual_ops != expected_ops then
		printf(1, "  [FAIL] shared_ops=%.0f != expected=%.0f\n", {actual_ops, expected_ops})
		failures += 1
	end if
	printf(1, "=> Stage 1: %d threads in %.3fs (%.1f threads/s) | shared_ops=%.0f [OK]\n\n",
		{total_wave_threads, dt1, total_wave_threads / dt1, actual_ops})
	shared_destroy(shared_ops)

	-- ---------------------------------------------------------------------
	-- Stage 2: Channel & mailbox storm with exact checksum
	-- ---------------------------------------------------------------------
	atom storm_ch = chan_create(128)
	integer prod_rid = routine_id("storm_producer")
	integer cons_rid = routine_id("storm_consumer")
	sequence ptids = repeat(0, producers)
	sequence ctids = repeat(0, consumers)

	atom t2 = time()
	for c = 1 to consumers do
		ctids[c] = thread_create(cons_rid, {c, storm_ch}, 1)
	end for
	for p = 1 to producers do
		ptids[p] = thread_create(prod_rid, {p, msgs_per_prod, storm_ch}, 1)
	end for

	for p = 1 to producers do
		sequence jr = thread_join(ptids[p])
		if jr[1] != JOIN_OK then failures += 1 end if
	end for
	chan_close(storm_ch)

	atom mailbox_sum = 0
	integer mailbox_cnt = 0
	for c = 1 to consumers do
		sequence msg = thread_recv()
		mailbox_cnt += msg[2]
		mailbox_sum += msg[3]
	end for
	for c = 1 to consumers do
		sequence jr = thread_join(ctids[c])
		if jr[1] != JOIN_OK then failures += 1 end if
	end for
	chan_destroy(storm_ch)

	atom dt2 = time() - t2
	if dt2 <= 0 then dt2 = 0.001 end if
	atom expected_sum = (total_msgs * (total_msgs + 1)) / 2
	if mailbox_cnt != total_msgs or mailbox_sum != expected_sum then
		printf(1, "  [FAIL] count=%d (exp %d) sum=%.0f (exp %.0f)\n",
			{mailbox_cnt, total_msgs, mailbox_sum, expected_sum})
		failures += 1
	end if
	printf(1, "=> Stage 2: %d msgs (%d concurrent threads) in %.3fs (%.0f msgs/s)\n",
		{total_msgs, producers + consumers, dt2, total_msgs / dt2})
	printf(1, "   Exact checksum=%.0f (expected=%.0f) [OK]\n\n", {mailbox_sum, expected_sum})

	-- ---------------------------------------------------------------------
	-- Stage 3: Concurrent error isolation under load
	-- ---------------------------------------------------------------------
	integer mix_rid = routine_id("mixed_isolation_worker")
	sequence mtids = repeat(0, mixed_count)
	atom t3 = time()
	for i = 1 to mixed_count do
		mtids[i] = thread_create(mix_rid, {i}, 1)
	end for
	integer ok_cnt = 0
	integer err_cnt = 0
	for i = 1 to mixed_count do
		sequence jr = thread_join(mtids[i])
		if remainder(i, 2) = 1 then
			if jr[1] = JOIN_ERROR then
				err_cnt += 1
			else
				failures += 1
			end if
		else
			if jr[1] = JOIN_OK and jr[2] = i * 10 then
				ok_cnt += 1
			else
				failures += 1
			end if
		end if
	end for
	atom dt3 = time() - t3
	printf(1, "=> Stage 3: %d mixed threads in %.3fs -> %d JOIN_OK, %d isolated JOIN_ERROR [OK]\n\n",
		{mixed_count, dt3, ok_cnt, err_cnt})

	atom dt_all = time() - t_all
	integer total_threads = total_wave_threads + producers + consumers + mixed_count
	printf(1, "=================================================================\n")
	if failures = 0 then
		printf(1, "  STRESS TEST PASSED! %d threads executed in %.3fs (0 failures)\n",
			{total_threads, dt_all})
	else
		printf(1, "  STRESS TEST FAILED! %d failures detected.\n", {failures})
		abort(1)
	end if
	printf(1, "=================================================================\n")
end procedure

main()
