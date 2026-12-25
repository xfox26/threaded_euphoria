--****
-- Runtime Benchmark 02: IPC Throughput, Latency & Payload Serialization (`eu_msg_t`)
--
-- Purpose:
--   Benchmark every cross-thread messaging mechanism in Threaded Euphoria:
--     1) Unbuffered channel (`chan_create(0)`) ping-pong rendezvous latency
--     2) Buffered channel SPSC throughput (`cap = 64` and `cap = 1024`)
--     3) Buffered channel MPMC throughput (4 producers x 4 consumers)
--     4) Per-thread mailbox (`thread_send` / `thread_recv`) throughput
--     5) `chan_select()` multiplexing throughput across 4 and 8 channels
--     6) Payload size scaling (small int, 64B string, 4KB seq, 64KB seq -> MB/s)
--
-- Usage:
--   eui runtime/02_rt_ipc_throughput_latency.ex [--quick|--default|--heavy] [--csv]
--

include std/thread.e
include bench_common.e

-- 1. Unbuffered ping-pong echo worker
procedure pingpong_worker(atom ch_in, atom ch_out, integer rounds)
	for i = 1 to rounds do
		sequence r = chan_recv(ch_in)
		if r[1] != CHAN_OK then exit end if
		integer st = chan_send(ch_out, r[2] + 1)
		if st != CHAN_OK then exit end if
	end for
end procedure

-- 2. Channel producer (sends integer sequence 1..count)
procedure int_producer(atom ch, integer start_v, integer count)
	for i = 0 to count - 1 do
		integer st = chan_send(ch, start_v + i)
		if st != CHAN_OK then exit end if
	end for
end procedure

-- 3. Channel consumer (drains until closed, returns sum)
function int_consumer(atom ch)
	atom acc = 0
	while 1 do
		sequence r = chan_recv(ch)
		if r[1] = CHAN_CLOSED then exit end if
		acc += r[2]
	end while
	return acc
end function

-- 4. Mailbox sender worker
procedure mailbox_sender(atom target_tid, integer count)
	for i = 1 to count do
		integer st = thread_send(target_tid, i)
		if st = 0 then exit end if
	end for
end procedure

-- 5. Select producer worker (sends count items then closes channel)
procedure select_producer(atom ch, integer base_v, integer count)
	for i = 1 to count do
		integer st = chan_send(ch, base_v + i)
		if st != CHAN_OK then exit end if
	end for
	chan_close(ch)
end procedure

-- 6. Payload sender worker (sends a prebuilt payload object `count` times)
procedure payload_producer(atom ch, object payload, integer count)
	for i = 1 to count do
		integer st = chan_send(ch, payload)
		if st != CHAN_OK then exit end if
	end for
	chan_close(ch)
end procedure

procedure bench_pingpong(integer rounds, integer runs, integer emit_csv)
	integer rid = routine_id("pingpong_worker")
	sequence samples = repeat(0.0, runs)
	atom chk = 0
	for r = 1 to runs do
		atom ch_a = chan_create(0)
		atom ch_b = chan_create(0)
		atom tid = thread_create(rid, {ch_a, ch_b, rounds}, 1)
		atom t0 = bench_now()
		atom acc = 0
		for i = 1 to rounds do
			integer st = chan_send(ch_a, i)
			if st then end if
			sequence resp = chan_recv(ch_b)
			acc += resp[2]
		end for
		samples[r] = bench_now() - t0
		chk = acc
		sequence jr = thread_join(tid)
		if length(jr) then end if
		chan_destroy(ch_a)
		chan_destroy(ch_b)
	end for
	sequence st = bench_stats(samples)
	atom us_rtt = (st[STAT_MEDIAN] / rounds) * 1e6
	printf(1, "  [note] chan_unbuf_pingpong latency = %.1f us/rtt\n", {us_rtt})
	bench_report_single("rt_02_ipc", "chan_unbuf_pingpong",
		samples, rounds * 2, "msgs/s", chk, emit_csv)
end procedure

procedure bench_spsc(integer cap, integer count, integer runs, integer emit_csv)
	integer prod_rid = routine_id("int_producer")
	sequence samples = repeat(0.0, runs)
	atom chk = 0
	for r = 1 to runs do
		atom ch = chan_create(cap)
		atom tid = thread_create(prod_rid, {ch, 1, count}, 1)
		atom t0 = bench_now()
		atom acc = 0
		for i = 1 to count do
			sequence item = chan_recv(ch)
			acc += item[2]
		end for
		samples[r] = bench_now() - t0
		chk = acc
		sequence jr = thread_join(tid)
		if length(jr) then end if
		chan_destroy(ch)
	end for
	bench_report_single("rt_02_ipc", sprintf("chan_spsc_buf_%d", {cap}),
		samples, count, "msgs/s", chk, emit_csv)
end procedure

procedure bench_mpmc(integer n_prod, integer n_cons, integer per_prod,
	integer runs, integer emit_csv)
	integer prod_rid = routine_id("int_producer")
	integer cons_rid = routine_id("int_consumer")
	integer total = n_prod * per_prod
	sequence samples = repeat(0.0, runs)
	atom chk = 0
	for r = 1 to runs do
		atom ch = chan_create(256)
		sequence ptids = repeat(0, n_prod)
		sequence ctids = repeat(0, n_cons)
		atom t0 = bench_now()
		for c = 1 to n_cons do
			ctids[c] = thread_create(cons_rid, {ch}, 1)
		end for
		for p = 1 to n_prod do
			ptids[p] = thread_create(prod_rid, {ch, (p - 1) * per_prod + 1, per_prod}, 1)
		end for
		for p = 1 to n_prod do
			sequence jr = thread_join(ptids[p])
			if length(jr) then end if
		end for
		chan_close(ch)
		atom acc = 0
		for c = 1 to n_cons do
			sequence jr = thread_join(ctids[c])
			acc += jr[2]
		end for
		samples[r] = bench_now() - t0
		chk = acc
		chan_destroy(ch)
	end for
	bench_report_single("rt_02_ipc", sprintf("chan_mpmc_%dPx%dC", {n_prod, n_cons}),
		samples, total, "msgs/s", chk, emit_csv)
end procedure

procedure bench_mailbox(integer count, integer runs, integer emit_csv)
	integer rid = routine_id("mailbox_sender")
	sequence samples = repeat(0.0, runs)
	atom chk = 0
	for r = 1 to runs do
		atom tid = thread_create(rid, {0, count}, 1)
		atom t0 = bench_now()
		atom acc = 0
		for i = 1 to count do
			acc += thread_recv()
		end for
		samples[r] = bench_now() - t0
		chk = acc
		sequence jr = thread_join(tid)
		if length(jr) then end if
	end for
	bench_report_single("rt_02_ipc", "mailbox_thread_send_recv",
		samples, count, "msgs/s", chk, emit_csv)
end procedure

procedure bench_select(integer n_chans, integer per_chan, integer runs, integer emit_csv)
	integer rid = routine_id("select_producer")
	integer total = n_chans * per_chan
	sequence samples = repeat(0.0, runs)
	atom chk = 0
	for r = 1 to runs do
		sequence chs = repeat(0, n_chans)
		sequence tids = repeat(0, n_chans)
		for i = 1 to n_chans do
			chs[i] = chan_create(64)
		end for
		atom t0 = bench_now()
		for i = 1 to n_chans do
			tids[i] = thread_create(rid, {chs[i], (i - 1) * per_chan, per_chan}, 1)
		end for
		sequence active = chs
		atom acc = 0
		while length(active) > 0 do
			sequence sel = chan_select(active, -1)
			if sel[1] = SELECT_RECV then
				acc += sel[3]
			elsif sel[1] = SELECT_CLOSED then
				integer idx = sel[2]
				active = active[1..idx - 1] & active[idx + 1..$]
			end if
		end while
		samples[r] = bench_now() - t0
		chk = acc
		for i = 1 to n_chans do
			sequence jr = thread_join(tids[i])
			if length(jr) then end if
			chan_destroy(chs[i])
		end for
	end for
	bench_report_single("rt_02_ipc", sprintf("chan_select_%d_channels", {n_chans}),
		samples, total, "msgs/s", chk, emit_csv)
end procedure

procedure bench_payload(sequence tag, object payload, atom approx_bytes,
	integer count, integer runs, integer emit_csv)
	integer rid = routine_id("payload_producer")
	sequence samples = repeat(0.0, runs)
	atom chk = 0
	for r = 1 to runs do
		atom ch = chan_create(64)
		atom tid = thread_create(rid, {ch, payload, count}, 1)
		atom t0 = bench_now()
		atom acc = 0
		while 1 do
			sequence item = chan_recv(ch)
			if item[1] = CHAN_CLOSED then exit end if
			if sequence(item[2]) then
				acc += length(item[2])
			else
				acc += item[2]
			end if
		end while
		samples[r] = bench_now() - t0
		chk = acc
		sequence jr = thread_join(tid)
		if length(jr) then end if
		chan_destroy(ch)
	end for
	atom total_mb = (count * approx_bytes) / (1024.0 * 1024.0)
	bench_report_single("rt_02_ipc", tag, samples, total_mb, "MB/s", chk, emit_csv)
end procedure

procedure main()
	sequence cfg = bench_parse_args()
	atom scale = cfg[CFG_SCALE]
	integer runs = cfg[CFG_RUNS]
	integer emit_csv = cfg[CFG_CSV]

	bench_header("RT-02: IPC Throughput, Latency & Payload Serialization (eu_msg_t)", cfg)

	bench_pingpong(bench_scaled_int(4000, scale, 800), runs, emit_csv)
	bench_spsc(64,   bench_scaled_int(30000, scale, 5000), runs, emit_csv)
	bench_spsc(1024, bench_scaled_int(30000, scale, 5000), runs, emit_csv)
	bench_mpmc(4, 4, bench_scaled_int(6000, scale, 1000), runs, emit_csv)
	bench_mailbox(bench_scaled_int(30000, scale, 5000), runs, emit_csv)
	bench_select(4, bench_scaled_int(4000, scale, 800), runs, emit_csv)
	bench_select(8, bench_scaled_int(2000, scale, 400), runs, emit_csv)

	printf(1, "\n  Payload Transport Scaling (eu_msg_t wire throughput):\n")
	bench_payload("payload_64B_string",  repeat('A', 64),   64,    bench_scaled_int(20000, scale, 4000), runs, emit_csv)
	bench_payload("payload_4KB_seq",     repeat(42, 512),   4096,  bench_scaled_int(4000, scale, 800),   runs, emit_csv)
	bench_payload("payload_64KB_seq",    repeat(42, 8192),  65536, bench_scaled_int(400, scale, 80),     runs, emit_csv)

	printf(1, "\n")
end procedure

main()
