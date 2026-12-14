--****
-- Demo 01: Hello Threads — Lifecycle, Return Values & Global Isolation
-- Level: 1 (Beginner)
--
-- Concepts covered:
--   * Querying available CPU cores (`thread_cpu_count`) and thread IDs (`thread_self`)
--   * Suspended creation (`thread_create` default, similar to `task_create`) + `thread_start`
--   * Immediate creation (`auto_start = 1`)
--   * Returning values from worker functions via `thread_join` (`{JOIN_OK, value}`)
--   * Isolated global snapshots: each worker inherits the parent's globals at spawn time,
--     and mutating globals inside a worker never races with or alters the main thread.
--
-- Run:
--   eui  demo/threads/01_hello_threads.ex
--   euc  demo/threads/01_hello_threads.ex && ./01_hello_threads
--   eui.exe -batch demo\threads\01_hello_threads.ex   (Windows)
--

include std/thread.e

-- Global variable inherited by snapshot when each worker is created.
sequence g_banner = "Hello from main!"

function compute_square(integer worker_num, integer value)
	atom my_tid = thread_self()

	-- Mutate this worker's private copy of g_banner (main's copy stays untouched).
	g_banner = sprintf("Modified inside worker #%d (tid=%d)", {worker_num, my_tid})

	printf(1, "  [worker #%d | tid=%d] computing %d^2 | local g_banner = %s\n",
		{worker_num, my_tid, value, g_banner})

	-- Simulate a short unit of work (sleeps only this OS thread).
	thread_sleep(0.03)
	return value * value
end function

procedure main()
	printf(1, "=== Demo 01: Hello Threads ===\n")
	printf(1, "Main thread ID : %d\n", {thread_self()})
	printf(1, "Logical CPUs   : %d\n\n", {thread_cpu_count()})

	integer rid = routine_id("compute_square")

	-- 1. Create a thread in SUSPENDED state (auto_start = 0, the default).
	--    This mirrors cooperative task_create() ergonomics.
	atom t1 = thread_create(rid, {1, 7})
	printf(1, "Created t1 (tid=%d) -> status=%d (THREAD_SUSPENDED=%d)\n",
		{t1, thread_status(t1), THREAD_SUSPENDED})

	-- 2. Create two threads with immediate start (auto_start = 1).
	atom t2 = thread_create(rid, {2, 12}, 1)
	atom t3 = thread_create(rid, {3, 25}, 1)

	-- Start t1 explicitly now.
	integer started = thread_start(t1)
	printf(1, "Started t1 explicitly -> ok=%d\n\n", {started})

	-- 3. Join all three workers and collect their return values.
	sequence tids = {t1, t2, t3}
	integer total = 0
	for i = 1 to length(tids) do
		sequence res = thread_join(tids[i])
		if res[1] = JOIN_OK then
			printf(1, "Joined tid=%d -> JOIN_OK, return value = %d\n", {tids[i], res[2]})
			total += res[2]
		else
			printf(1, "Joined tid=%d -> JOIN_ERROR: %s\n", {tids[i], res[2]})
		end if
	end for

	printf(1, "\nSum of squares (49 + 144 + 625) = %d\n", {total})
	printf(1, "Main g_banner after workers     = %s (unchanged!)\n", {g_banner})
	printf(1, "Demo 01 completed successfully.\n")
end procedure

main()
