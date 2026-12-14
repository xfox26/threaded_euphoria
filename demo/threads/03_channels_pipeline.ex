--****
-- Demo 03: Go-Style Channels — Pipeline & Fan-Out / Fan-In Workers
-- Level: 3 (Intermediate)
--
-- Concepts covered:
--   * Buffered FIFO channels (`chan_create(cap)`) for smooth producer/consumer queues
--   * Unbuffered synchronous rendezvous channels (`chan_create(0)`)
--   * Graceful shutdown via `chan_close()` (consumers drain buffered items then see `CHAN_CLOSED`)
--   * Classic Go concurrency pattern: Generator -> Fan-Out Workers -> Fan-In Aggregator
--
-- Run:
--   eui demo/threads/03_channels_pipeline.ex
--

include std/thread.e

-- Stage 1: Generator pushes numbers 1..limit into jobs_ch, then closes it.
procedure generator_stage(atom jobs_ch, integer limit)
	for n = 1 to limit do
		integer st = chan_send(jobs_ch, n)
		if st = CHAN_CLOSED then
			exit
		end if
	end for
	-- Closing signals all downstream workers that no more jobs will arrive.
	chan_close(jobs_ch)
end procedure

-- Stage 2: Fan-out worker pulls jobs, transforms each value, and pushes to results_ch.
procedure transform_worker(integer worker_id, atom jobs_ch, atom results_ch)
	integer handled = 0
	while 1 do
		sequence item = chan_recv(jobs_ch)
		if item[1] = CHAN_CLOSED then
			exit
		end if
		integer x = item[2]
		integer transformed = x * x + 1
		integer st = chan_send(results_ch, {worker_id, x, transformed})
		if st = CHAN_CLOSED then
			exit
		end if
		handled += 1
	end while
	printf(1, "  [worker #%d] finished after processing %d jobs\n", {worker_id, handled})
end procedure

-- Small demonstration of an unbuffered (capacity = 0) synchronous rendezvous channel.
procedure ping_pong_worker(atom sync_ch)
	sequence req = chan_recv(sync_ch)
	if req[1] = CHAN_OK then
		printf(1, "  [rendezvous worker] received '%s', replying 'PONG'\n", {req[2]})
		integer st = chan_send(sync_ch, "PONG")
		if st then end if
	end if
end procedure

procedure main()
	printf(1, "=== Demo 03: Go-Style Channels (Pipeline & Fan-Out/Fan-In) ===\n\n")

	-- Part A: Unbuffered rendezvous handshake (cap = 0)
	printf(1, "Part A: Unbuffered rendezvous channel (capacity = 0)\n")
	atom sync_ch = chan_create(0)
	atom pt = thread_create(routine_id("ping_pong_worker"), {sync_ch}, 1)
	integer s_ok = chan_send(sync_ch, "PING")
	sequence pong = chan_recv(sync_ch)
	printf(1, "  [main] send_ok=%d, received '%s'\n\n", {s_ok, pong[2]})
	sequence pjr = thread_join(pt)
	if length(pjr) then end if
	chan_destroy(sync_ch)

	-- Part B: Multi-stage buffered pipeline with 4 fan-out workers
	printf(1, "Part B: Buffered pipeline (24 jobs across 4 parallel workers)\n")
	integer NUM_JOBS    = 24
	integer NUM_WORKERS = 4

	atom jobs_ch    = chan_create(8)
	atom results_ch = chan_create(16)

	atom gen_tid = thread_create(routine_id("generator_stage"), {jobs_ch, NUM_JOBS}, 1)

	sequence wtids = repeat(0, NUM_WORKERS)
	integer wrid = routine_id("transform_worker")
	for w = 1 to NUM_WORKERS do
		wtids[w] = thread_create(wrid, {w, jobs_ch, results_ch}, 1)
	end for

	-- Fan-in: collect exactly NUM_JOBS results on main thread.
	integer sum_transformed = 0
	integer expected = 0
	for n = 1 to NUM_JOBS do
		expected += n * n + 1
	end for

	for i = 1 to NUM_JOBS do
		sequence res = chan_recv(results_ch)
		if res[1] = CHAN_OK then
			sequence payload = res[2]
			sum_transformed += payload[3]
		end if
	end for

	-- Join generator and all worker threads cleanly.
	sequence gj = thread_join(gen_tid)
	if length(gj) then end if
	for w = 1 to NUM_WORKERS do
		sequence wj = thread_join(wtids[w])
		if length(wj) then end if
	end for

	printf(1, "\nCollected %d results -> sum = %d (expected %d)\n",
		{NUM_JOBS, sum_transformed, expected})

	chan_destroy(jobs_ch)
	chan_destroy(results_ch)
	printf(1, "Demo 03 completed successfully.\n")
end procedure

main()
