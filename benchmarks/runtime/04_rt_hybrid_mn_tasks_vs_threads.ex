--****
-- Runtime Benchmark 04: Hybrid M:N Concurrency (`N` OS Threads x `K` Cooperative Tasks)
--
-- Purpose:
--   Benchmark Threaded Euphoria's unique hybrid concurrency model: every native
--   1:1 OS thread runs its own independent cooperative `task_*` scheduler
--   (POSIX `<ucontext.h>` fibers on Linux, Win32 Fibers on Windows).
--
--   Compares three ways to execute the EXACT same `TOTAL_FLOWS` (default 64)
--   interleaved concurrent flows (each performing multi-step computation with
--   explicit yields between steps):
--     Mode 1: 1 OS Thread  x 64 Cooperative `task_*` fibers (single-core M:1)
--     Mode 2: 64 OS Threads (pure 1:1 oversubscribed OS threads with `thread_yield`)
--     Mode 3: N OS Threads x (64/N) Cooperative `task_*` fibers (Hybrid M:N)
--
-- Usage:
--   eui runtime/04_rt_hybrid_mn_tasks_vs_threads.ex [--quick|--default|--heavy] [--csv]
--

include std/thread.e
include bench_common.e
include workloads.e

-- Thread-local accumulators (isolated per OS thread, shared among fibers on that thread!)
integer g_local_done = 0
atom    g_local_chk  = 0

-- Cooperative fiber running inside one OS thread
procedure coop_flow(integer flow_id, integer steps, integer inner_iters)
	atom acc = 0
	for s = 1 to steps do
		acc = remainder(acc + cpu_work_unit(flow_id * 100 + s, inner_iters), 1000000007)
		task_yield()
	end for
	g_local_chk = remainder(g_local_chk + acc, 1000000007)
	g_local_done += 1
end procedure

-- OS thread hosting `num_fibers` cooperative flows [start_flow..start_flow+num_fibers-1]
function hybrid_os_worker(integer start_flow, integer num_fibers,
	integer steps, integer inner_iters)
	g_local_done = 0
	g_local_chk  = 0
	integer rid = routine_id("coop_flow")
	for i = 0 to num_fibers - 1 do
		atom tid = task_create(rid, {start_flow + i, steps, inner_iters})
		task_schedule(tid, 1)
	end for
	while g_local_done < num_fibers do
		task_yield()
	end while
	return g_local_chk
end function

-- Pure 1:1 OS thread running a single flow with thread_yield() between steps
function pure_os_flow(integer flow_id, integer steps, integer inner_iters)
	atom acc = 0
	for s = 1 to steps do
		acc = remainder(acc + cpu_work_unit(flow_id * 100 + s, inner_iters), 1000000007)
		thread_yield()
	end for
	return acc
end function

procedure main()
	sequence cfg = bench_parse_args()
	atom scale = cfg[CFG_SCALE]
	integer runs = cfg[CFG_RUNS]
	integer emit_csv = cfg[CFG_CSV]
	integer cpus = thread_cpu_count()

	integer total_flows = 64
	if remainder(total_flows, cpus) != 0 then
		total_flows = cpus * 8
	end if
	integer fibers_per_cpu = floor(total_flows / cpus)
	integer steps = 20
	integer inner_iters = bench_scaled_int(1200, scale, 200)

	bench_header(sprintf("RT-04: Hybrid M:N Concurrency (%d flows: 1x%d vs %d OS vs %dx%d Hybrid)",
		{total_flows, total_flows, total_flows, cpus, fibers_per_cpu}), cfg)

	-- Mode 1: 1 OS thread x total_flows cooperative tasks (M:1 baseline)
	sequence s_m1 = repeat(0.0, runs)
	atom chk_base = 0
	for r = 1 to runs do
		atom t0 = bench_now()
		chk_base = hybrid_os_worker(1, total_flows, steps, inner_iters)
		s_m1[r] = bench_now() - t0
	end for
	sequence st1 = bench_stats(s_m1)
	atom base_med = st1[STAT_MEDIAN]
	bench_report_parallel("rt_04_hybrid", sprintf("m1_1_os_x_%d_tasks", {total_flows}),
		"m1", 1, s_m1, base_med, chk_base, chk_base, emit_csv)

	-- Mode 2: Pure 1:1 OS threads (total_flows OS threads simultaneously)
	integer pure_rid = routine_id("pure_os_flow")
	sequence s_1to1 = repeat(0.0, runs)
	atom chk_1to1 = 0
	for r = 1 to runs do
		atom t0 = bench_now()
		sequence tids = repeat(0, total_flows)
		for f = 1 to total_flows do
			tids[f] = thread_create(pure_rid, {f, steps, inner_iters}, 1)
		end for
		atom acc = 0
		for f = 1 to total_flows do
			sequence jr = thread_join(tids[f])
			acc = remainder(acc + jr[2], 1000000007)
		end for
		s_1to1[r] = bench_now() - t0
		chk_1to1 = acc
	end for
	bench_report_parallel("rt_04_hybrid", sprintf("pure_1to1_%d_os_threads", {total_flows}),
		"1to1", total_flows, s_1to1, base_med, chk_1to1, chk_base, emit_csv)

	-- Mode 3: Hybrid M:N (cpus OS threads x fibers_per_cpu cooperative tasks each)
	integer hyb_rid = routine_id("hybrid_os_worker")
	sequence s_mn = repeat(0.0, runs)
	atom chk_mn = 0
	for r = 1 to runs do
		atom t0 = bench_now()
		sequence tids = repeat(0, cpus)
		for w = 1 to cpus do
			integer start_f = (w - 1) * fibers_per_cpu + 1
			tids[w] = thread_create(hyb_rid, {start_f, fibers_per_cpu, steps, inner_iters}, 1)
		end for
		atom acc = 0
		for w = 1 to cpus do
			sequence jr = thread_join(tids[w])
			acc = remainder(acc + jr[2], 1000000007)
		end for
		s_mn[r] = bench_now() - t0
		chk_mn = acc
	end for
	bench_report_parallel("rt_04_hybrid", sprintf("hybrid_mn_%d_os_x_%d_tasks", {cpus, fibers_per_cpu}),
		"hybrid_mn", cpus, s_mn, base_med, chk_mn, chk_base, emit_csv)

	sequence st_1to1 = bench_stats(s_1to1)
	sequence st_mn   = bench_stats(s_mn)
	printf(1, "\n  -> Hybrid M:N (%d OS x %d tasks) vs Pure 1:1 (%d OS threads): %.2fx\n\n",
		{cpus, fibers_per_cpu, total_flows,
		 st_1to1[STAT_MEDIAN] / bench_iff(st_mn[STAT_MEDIAN] > 1e-9, st_mn[STAT_MEDIAN], 1e-9)})
end procedure

main()
