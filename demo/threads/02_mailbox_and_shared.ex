--****
-- Demo 02: Per-Thread Mailboxes & Synchronized Shared Variables
-- Level: 2 (Beginner)
--
-- Concepts covered:
--   * Sending messages directly to any thread's built-in mailbox (`thread_send`)
--   * Receiving from your own mailbox (`thread_recv`, `thread_try_recv`), including main (`tid = 0`)
--   * Pre-loading messages into a SUSPENDED thread's mailbox before calling `thread_start`
--   * Sharing synchronized state across threads (`shared_create`, `shared_get`, `shared_set`)
--   * Atomic numeric increments without a manual mutex (`shared_add`)
--
-- Run:
--   eui demo/threads/02_mailbox_and_shared.ex
--

include std/thread.e

procedure accumulator_worker(integer id, atom total_sv, atom status_sv)
	atom my_tid = thread_self()
	integer local_sum = 0
	integer count = 0

	-- Drain messages from this worker's own mailbox until the "STOP" sentinel arrives.
	while 1 do
		object msg = thread_recv()
		if sequence(msg) and equal(msg, "STOP") then
			exit
		end if
		local_sum += msg
		count += 1
		-- Atomically add to the shared counter (no manual mutex required).
		object running = shared_add(total_sv, msg)
		if running then end if
	end while

	shared_set(status_sv, sprintf("worker #%d processed %d items", {id, count}))

	-- Reply directly to the main thread's mailbox (tid = 0).
	integer ok = thread_send(0, {id, my_tid, count, local_sum})
	if ok then end if
end procedure

procedure main()
	printf(1, "=== Demo 02: Per-Thread Mailboxes & Shared Variables ===\n\n")

	-- Create shared variables (handles are plain integers passed as arguments).
	atom total_sv  = shared_create(0)
	atom status_sv = shared_create("idle")

	-- Spawn 3 suspended workers so we can pre-queue work into their mailboxes first.
	integer rid = routine_id("accumulator_worker")
	sequence workers = repeat(0, 3)
	for i = 1 to 3 do
		workers[i] = thread_create(rid, {i, total_sv, status_sv})
	end for

	-- Send 5 numbers + "STOP" to each worker's mailbox even before starting them.
	integer expected_total = 0
	for i = 1 to 3 do
		for k = 1 to 5 do
			integer val = i * 10 + k
			integer ok = thread_send(workers[i], val)
			if ok != CHAN_OK then
				printf(1, "ERROR: failed to enqueue message to worker %d\n", {i})
			end if
			expected_total += val
		end for
		integer stop_ok = thread_send(workers[i], "STOP")
		if stop_ok then end if
	end for

	-- Start all workers concurrently.
	for i = 1 to 3 do
		integer ok = thread_start(workers[i])
		if ok then end if
	end for

	-- Collect all 3 replies from main's mailbox (tid = 0).
	integer replies_sum = 0
	for i = 1 to 3 do
		sequence reply = thread_recv()
		printf(1, "  [main] reply from worker #%d (tid=%d): %d items, local_sum=%d\n",
			{reply[1], reply[2], reply[3], reply[4]})
		replies_sum += reply[4]
	end for

	-- Non-blocking check confirms main's mailbox is now empty.
	sequence poll = thread_try_recv()
	printf(1, "\nNon-blocking thread_try_recv() -> status=%d (CHAN_EMPTY=%d)\n",
		{poll[1], CHAN_EMPTY})

	-- Always join workers before destroying shared resources or exiting.
	thread_join_all()

	printf(1, "Shared atomic total = %d (expected %d)\n", {shared_get(total_sv), expected_total})
	printf(1, "Replies sum         = %d\n", {replies_sum})
	printf(1, "Last shared status  = %s\n", {shared_get(status_sv)})

	shared_destroy(total_sv)
	shared_destroy(status_sv)
	printf(1, "Demo 02 completed successfully.\n")
end procedure

main()
