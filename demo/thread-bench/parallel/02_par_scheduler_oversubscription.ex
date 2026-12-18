--****
-- Parallel Benchmark 02: Massive Concurrency & OS Scheduler Oversubscription Impact
--
-- Purpose:
--   Evaluate how the OS scheduler and Threaded Euphoria runtime behave when many
--   more OS threads run concurrently than logical CPU cores (oversubscription).
--   Keeps TOTAL WORK CONSTANT (strong scaling) across three distinct regimes:
--
--   Phase A — Pure CPU-Bound Oversubscription (Constant Work):
--     Sweeps W = 1, N (logical CPUs), 2N, 4N, 8N, 16N, 32N simultaneous threads
--     executing the exact same total work units. Measures optimal saturation at N
--     versus thread-spawn cost, context-switching overhead, and cache thrashing.
--
--   Phase B — Mixed CPU + Blocking Wait (Simulated I/O / Network Latency):
--     Executes 64 fixed requests (each combining compute + 15ms `thread_sleep`),
--     sweeping W = 1, N, 2N, 4N, 64. Demonstrates the opposite regime where
--     oversubscribing beyond N cores hides blocking latency and boosts throughput.
--
--   Phase C — Explicit `thread_yield()` Scheduler Contention:
--     Measures scheduler context-switch rate under W = 1, N, 4N, 16N threads.
--
-- Usage:
--   eui parallel/02_par_scheduler_oversubscription.ex [--quick|--default|--heavy] [--workers MAX] [--csv]
--

include std/thread.e
include bench_common.e
include workloads.e

-- Phase A worker: runs units [u_start..u_end]
function oversub_cpu_worker(integer u_start, integer u_end, integer inner_iters)
	atom acc = 0
	for u = u_start to u_end do
		acc = remainder(acc + cpu_work_unit(u, inner_iters), 1000000007)
	end for
	return acc
end function

-- Phase B worker: simulated I/O latency + short CPU work per request
function mixed_io_worker(integer req_id, atom sleep_sec, integer inner_iters)
	atom a = cpu_work_unit(req_id, inner_iters)
	thread_sleep(sleep_sec)
	atom b = cpu_work_unit(req_id + 10000, inner_iters)
	return remainder(a + b, 1000000007)
end function

-- Phase C worker: tight thread_yield() storm
function yield_worker(integer wid, integer yields_count)
	atom acc = 0
	for i = 1 to yields_count do
		acc += remainder(wid + i, 13)
		thread_yield()
	end for
	return acc
end function

function build_oversub_levels(integer cpus, integer max_w)
	sequence mults = {1, 2, 4, 8, 16, 32}
	sequence levels = {}
	for i = 1 to length(mults) do
		integer w = cpus * mults[i]
		if w <= max_w then
			levels = append(levels, w)
		end if
	end for
	if length(levels) = 0 then
		levels = {cpus}
	end if
	return levels
end function

-- ---------------------------------------------------------------------------
-- Phase A: Constant-Work CPU-Bound Oversubscription Sweep
-- ---------------------------------------------------------------------------
procedure phase_a_cpu_oversub(integer cpus, sequence levels,
	integer total_units, integer inner_iters, integer runs, integer emit_csv)
	printf(1, "[Phase A] CPU-Bound Oversubscription (Constant Work = %d units x %d iters)\n",
		{total_units, inner_iters})
	printf(1, "  Note: All rows perform the EXACT same total computation and checksum.\n")

	-- 1T sequential baseline
	sequence s1 = repeat(0.0, runs)
	atom chk_1t = 0
	for r = 1 to runs do
		atom t0 = bench_now()
		chk_1t = oversub_cpu_worker(1, total_units, inner_iters)
		s1[r] = bench_now() - t0
	end for
	sequence st1 = bench_stats(s1)
	atom base_med = st1[STAT_MEDIAN]
	bench_report_parallel("par_02_sched", "cpu_oversub_1t_seq", "cpu_oversub",
		1, s1, base_med, chk_1t, chk_1t, emit_csv)

	integer rid = routine_id("oversub_cpu_worker")
	for li = 1 to length(levels) do
		integer nw = levels[li]
		if nw > total_units then
			nw = total_units
		end if
		sequence sw = repeat(0.0, runs)
		atom chk_w = 0
		for r = 1 to runs do
			atom t0 = bench_now()
			sequence tids = repeat(0, nw)
			for i = 1 to nw do
				integer u1 = floor(((i - 1) * total_units) / nw) + 1
				integer u2 = floor((i * total_units) / nw)
				tids[i] = thread_create(rid, {u1, u2, inner_iters}, 1)
			end for
			atom acc = 0
			for i = 1 to nw do
				sequence jr = thread_join(tids[i])
				acc = remainder(acc + jr[2], 1000000007)
			end for
			sw[r] = bench_now() - t0
			chk_w = acc
		end for
		sequence tag = sprintf("cpu_oversub_%dT_(%.0fxCPU)", {nw, nw / cpus})
		bench_report_parallel("par_02_sched", tag, "cpu_oversub",
			nw, sw, base_med, chk_w, chk_1t, emit_csv)
	end for
	printf(1, "\n")
end procedure

-- ---------------------------------------------------------------------------
-- Phase B: Mixed CPU + Blocking Wait (Latency Hiding via Oversubscription)
-- ---------------------------------------------------------------------------
procedure phase_b_blocking_io(integer cpus, integer total_reqs, atom sleep_sec,
	integer inner_iters, integer runs, integer emit_csv)
	printf(1, "[Phase B] Mixed CPU + Blocking Wait (%d requests x %.0fms sleep + compute)\n",
		{total_reqs, sleep_sec * 1000.0})

	-- 1T sequential baseline (1 run is plenty since wall-clock is dominated by sleep)
	integer io_runs = runs
	if io_runs > 2 then io_runs = 2 end if
	sequence s1 = repeat(0.0, io_runs)
	atom chk_1t = 0
	for r = 1 to io_runs do
		atom t0 = bench_now()
		atom acc = 0
		for i = 1 to total_reqs do
			acc = remainder(acc + mixed_io_worker(i, sleep_sec, inner_iters), 1000000007)
		end for
		s1[r] = bench_now() - t0
		chk_1t = acc
	end for
	sequence st1 = bench_stats(s1)
	atom base_med = st1[STAT_MEDIAN]
	bench_report_parallel("par_02_sched", "io_mixed_1t_seq", "io_mixed",
		1, s1, base_med, chk_1t, chk_1t, emit_csv)

	integer rid = routine_id("mixed_io_worker")
	sequence io_levels = {cpus, cpus * 2, cpus * 4, total_reqs}
	sequence seen = {}
	for li = 1 to length(io_levels) do
		integer nw = io_levels[li]
		if nw > total_reqs then nw = total_reqs end if
		if find(nw, seen) = 0 then
			seen = append(seen, nw)
			sequence pool = pool_create(nw, total_reqs + nw)
			sequence sw = repeat(0.0, io_runs)
			atom chk_w = 0
			for r = 1 to io_runs do
				atom t0 = bench_now()
				sequence futs = repeat(0, total_reqs)
				for i = 1 to total_reqs do
					futs[i] = pool_submit(pool, rid, {i, sleep_sec, inner_iters})
				end for
				atom acc = 0
				for i = 1 to total_reqs do
					sequence res = pool_await(futs[i])
					acc = remainder(acc + res[2], 1000000007)
				end for
				sw[r] = bench_now() - t0
				chk_w = acc
			end for
			pool_shutdown(pool)
			sequence tag = sprintf("io_mixed_pool_%dT", {nw})
			bench_report_parallel("par_02_sched", tag, "io_mixed",
				nw, sw, base_med, chk_w, chk_1t, emit_csv)
		end if
	end for
	printf(1, "\n")
end procedure

-- ---------------------------------------------------------------------------
-- Phase C: Explicit thread_yield() Scheduler Contention
-- ---------------------------------------------------------------------------
procedure phase_c_yield_storm(integer cpus, integer total_yields,
	integer runs, integer emit_csv)
	printf(1, "[Phase C] Scheduler thread_yield() Contention (%d total yields)\n", {total_yields})

	sequence y_levels = {1, cpus, cpus * 4, cpus * 16}
	integer rid = routine_id("yield_worker")
	atom base_med = 0

	for li = 1 to length(y_levels) do
		integer nw = y_levels[li]
		integer per_t = floor(total_yields / nw)
		if per_t < 10 then per_t = 10 end if
		sequence sw = repeat(0.0, runs)
		atom chk = 0
		for r = 1 to runs do
			atom t0 = bench_now()
			if nw = 1 then
				chk = yield_worker(1, per_t)
			else
				sequence tids = repeat(0, nw)
				for i = 1 to nw do
					tids[i] = thread_create(rid, {i, per_t}, 1)
				end for
				atom acc = 0
				for i = 1 to nw do
					sequence jr = thread_join(tids[i])
					acc += jr[2]
				end for
				chk = acc
			end if
			sw[r] = bench_now() - t0
		end for
		sequence st = bench_stats(sw)
		if nw = 1 then
			base_med = st[STAT_MEDIAN]
		end if
		atom rate = (nw * per_t) / bench_iff(st[STAT_MEDIAN] > 1e-9, st[STAT_MEDIAN], 1e-9)
		printf(1, "  %-28s | W=%3d | med=%8.4fs  min=%8.4fs | %10.0f yields/s | %.2fx\n",
			{sprintf("yield_storm_%dT", {nw}), nw, st[STAT_MEDIAN], st[STAT_MIN], rate,
			 base_med / bench_iff(st[STAT_MEDIAN] > 1e-9, st[STAT_MEDIAN], 1e-9)})
		if emit_csv then
			bench_emit_csv("par_02_sched", sprintf("yield_storm_%dT", {nw}),
				"yield", nw, st, rate, "yields/s", chk)
		end if
	end for
	printf(1, "\n")
end procedure

procedure main()
	sequence cfg = bench_parse_args()
	atom scale = cfg[CFG_SCALE]
	integer runs = cfg[CFG_RUNS]
	integer emit_csv = cfg[CFG_CSV]
	integer cpus = thread_cpu_count()
	integer max_w = cfg[CFG_WORKERS]
	if max_w <= 0 then
		max_w = cpus * 32
		if max_w > 256 then max_w = 256 end if
	end if

	bench_header(sprintf("PAR-02: OS Scheduler Impact & Massive Thread Oversubscription (CPUs=%d, Max=%d)",
		{cpus, max_w}), cfg)

	sequence levels = build_oversub_levels(cpus, max_w)
	integer total_units = 256
	integer inner_iters = bench_scaled_int(14000, scale, 1500)
	phase_a_cpu_oversub(cpus, levels, total_units, inner_iters, runs, emit_csv)

	integer total_reqs = bench_scaled_int(48, scale, 16)
	if total_reqs > 96 then total_reqs = 96 end if
	atom sleep_sec = 0.015
	integer io_inner = bench_scaled_int(2000, scale, 500)
	phase_b_blocking_io(cpus, total_reqs, sleep_sec, io_inner, runs, emit_csv)

	integer total_yields = bench_scaled_int(160000, scale, 16000)
	phase_c_yield_storm(cpus, total_yields, runs, emit_csv)
end procedure

main()
