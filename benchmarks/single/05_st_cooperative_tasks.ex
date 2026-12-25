--****
-- Single-Thread Benchmark 05: Cooperative Task Scheduler (`task_create` / `task_yield`)
--
-- Purpose:
--   Measure cooperative task context-switching throughput (`task_yield()`).
--   KEY ARCHITECTURAL COMPARISON:
--     * In upstream Euphoria 4.2 translated C (`euc`) on Linux, each `task_create`
--       spawned a separate OS pthread serialized via a global mutex/condvar.
--     * In Threaded Euphoria 4.2 (`euc`) on Linux, cooperative tasks run as
--       lightweight `<ucontext.h>` user-space fibers on their owning OS thread
--       (mirroring Win32 Fibers on Windows).
--   Running this benchmark under `euc` on Linux highlights that dramatic speedup!
--
-- Compatibility: Pure Euphoria 4.1/4.2 (NO std/thread.e dependency).
--
-- Usage:
--   eui single/05_st_cooperative_tasks.ex [--quick|--default|--heavy] [--scale N] [--runs N] [--csv]
--

include bench_common.e

integer g_done_tasks = 0
atom    g_coop_acc = 0

procedure coop_worker(integer wid, integer yields_per_task)
	atom local_acc = 0
	for i = 1 to yields_per_task do
		local_acc += remainder(wid * 31 + i, 97)
		task_yield()
	end for
	g_coop_acc = remainder(g_coop_acc + local_acc, 1000000007)
	g_done_tasks += 1
end procedure

function run_coop_round(integer num_tasks, integer yields_per_task)
	g_done_tasks = 0
	g_coop_acc = 0
	integer rid = routine_id("coop_worker")
	for t = 1 to num_tasks do
		atom tid = task_create(rid, {t, yields_per_task})
		task_schedule(tid, 1)
	end for
	while g_done_tasks < num_tasks do
		task_yield()
	end while
	return g_coop_acc
end function

procedure main()
	sequence cfg = bench_parse_args()
	atom scale = cfg[CFG_SCALE]
	integer runs = cfg[CFG_RUNS]
	integer warmup = cfg[CFG_WARMUP]
	integer emit_csv = cfg[CFG_CSV]

	bench_header("ST-05: Cooperative Tasks (task_create / task_yield)", cfg)

	integer num_tasks = 8
	integer yields_per_task = bench_scaled_int(6000, scale, 1000)
	atom total_switches = num_tasks * yields_per_task

	for w = 1 to warmup do
		atom ig = run_coop_round(num_tasks, yields_per_task)
		if ig then end if
	end for

	sequence samples = repeat(0.0, runs)
	atom chk = 0
	for r = 1 to runs do
		atom t0 = bench_now()
		chk = run_coop_round(num_tasks, yields_per_task)
		samples[r] = bench_now() - t0
	end for

	bench_report_single("st_05_tasks",
		sprintf("coop_%d_tasks_yield", {num_tasks}),
		samples, total_switches, "yields/s", chk, emit_csv)

	printf(1, "\n")
end procedure

main()
