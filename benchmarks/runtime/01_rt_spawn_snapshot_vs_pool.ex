--****
-- Runtime Benchmark 01: Thread Spawn/Join Latency, Global Snapshot Cost & Thread Pool
--
-- Purpose:
--   Quantify thread lifecycle costs and demonstrate two key best practices in
--   Threaded Euphoria's isolated-heap architecture:
--     1) Sequential `thread_create(..., 1) + thread_join()` latency (threads/s & us/spawn)
--     2) Impact of large module-level globals on spawn latency (deep-copied into
--        each worker at `thread_create()` time) vs storing large read-only tables
--        in `shared_freeze()` (O(1) handle copy!)
--     3) Fine-grained micro-jobs: raw `thread_create/join` per job vs reusable `pool_create(N)`
--
-- Usage:
--   eui runtime/01_rt_spawn_snapshot_vs_pool.ex [--quick|--default|--heavy] [--csv]
--

include std/thread.e
include bench_common.e

-- Module-level global manipulated to test snapshot cloning cost at thread_create()
sequence g_big_global = {}

function tiny_job(integer x)
	return x * 3 + 1
end function

function read_global_job(integer idx)
	return g_big_global[idx]
end function

function read_frozen_job(atom fz, integer idx)
	return frozen_at(fz, idx)
end function

function bench_spawn_seq(integer rid, sequence args, integer count)
	atom acc = 0
	for i = 1 to count do
		atom tid = thread_create(rid, args, 1)
		sequence jr = thread_join(tid)
		acc += jr[2]
	end for
	return acc
end function

function bench_spawn_wave(integer rid, integer total_jobs, integer batch_sz)
	atom acc = 0
	integer done = 0
	while done < total_jobs do
		integer cur = batch_sz
		if done + cur > total_jobs then
			cur = total_jobs - done
		end if
		sequence tids = repeat(0, cur)
		for i = 1 to cur do
			tids[i] = thread_create(rid, {done + i}, 1)
		end for
		for i = 1 to cur do
			sequence jr = thread_join(tids[i])
			acc += jr[2]
		end for
		done += cur
	end while
	return acc
end function

function bench_pool_jobs(sequence pool, integer rid, integer total_jobs)
	sequence futs = repeat(0, total_jobs)
	for i = 1 to total_jobs do
		futs[i] = pool_submit(pool, rid, {i})
	end for
	atom acc = 0
	for i = 1 to total_jobs do
		sequence jr = pool_await(futs[i])
		acc += jr[2]
	end for
	return acc
end function

procedure main()
	sequence cfg = bench_parse_args()
	atom scale = cfg[CFG_SCALE]
	integer runs = cfg[CFG_RUNS]
	integer emit_csv = cfg[CFG_CSV]
	integer cpus = thread_cpu_count()

	bench_header(sprintf("RT-01: Thread Spawn/Join, Global Snapshot Cost & Pool Reuse (CPUs=%d)", {cpus}), cfg)

	integer tiny_rid   = routine_id("tiny_job")
	integer glob_rid   = routine_id("read_global_job")
	integer frozen_rid = routine_id("read_frozen_job")

	-- 1. Empty globals spawn latency
	g_big_global = {}
	integer n_empty = bench_scaled_int(200, scale, 40)
	sequence s_empty = repeat(0.0, runs)
	atom chk = 0
	for r = 1 to runs do
		atom t0 = bench_now()
		chk = bench_spawn_seq(tiny_rid, {7}, n_empty)
		s_empty[r] = bench_now() - t0
	end for
	bench_report_single("rt_01_spawn", "spawn_join_empty_globals", s_empty, n_empty, "threads/s", chk, emit_csv)

	-- 2. Large module global (250k elements) cloned at every thread_create()
	integer table_len = 250000
	g_big_global = repeat(0, table_len)
	for i = 1 to table_len do
		g_big_global[i] = i
	end for
	integer n_big = bench_scaled_int(40, scale, 10)
	sequence s_glob = repeat(0.0, runs)
	for r = 1 to runs do
		atom t0 = bench_now()
		chk = bench_spawn_seq(glob_rid, {125000}, n_big)
		s_glob[r] = bench_now() - t0
	end for
	bench_report_single("rt_01_spawn", "spawn_join_250k_module_global", s_glob, n_big, "threads/s", chk, emit_csv)

	-- 3. Same 250k table frozen via shared_freeze() (module global cleared!)
	atom fz = shared_freeze(g_big_global)
	g_big_global = {}
	sequence s_fz = repeat(0.0, runs)
	for r = 1 to runs do
		atom t0 = bench_now()
		chk = bench_spawn_seq(frozen_rid, {fz, 125000}, n_big)
		s_fz[r] = bench_now() - t0
	end for
	bench_report_single("rt_01_spawn", "spawn_join_250k_shared_freeze", s_fz, n_big, "threads/s", chk, emit_csv)
	frozen_destroy(fz)

	sequence st_glob = bench_stats(s_glob)
	sequence st_fz   = bench_stats(s_fz)
	printf(1, "  -> shared_freeze() spawn speedup vs 250k module global: %.2fx\n\n",
		{st_glob[STAT_MEDIAN] / bench_iff(st_fz[STAT_MEDIAN] > 1e-9, st_fz[STAT_MEDIAN], 1e-9)})

	-- 4. Fine-grained jobs: Raw thread_create waves vs Reusable pool_create(cpus)
	integer n_jobs = bench_scaled_int(400, scale, 80)
	sequence s_raw = repeat(0.0, runs)
	atom chk_raw = 0
	for r = 1 to runs do
		atom t0 = bench_now()
		chk_raw = bench_spawn_wave(tiny_rid, n_jobs, cpus)
		s_raw[r] = bench_now() - t0
	end for
	bench_report_single("rt_01_spawn", "microjobs_raw_thread_waves", s_raw, n_jobs, "jobs/s", chk_raw, emit_csv)

	sequence pool = pool_create(cpus, n_jobs + cpus)
	sequence s_pool = repeat(0.0, runs)
	atom chk_pool = 0
	for r = 1 to runs do
		atom t0 = bench_now()
		chk_pool = bench_pool_jobs(pool, tiny_rid, n_jobs)
		s_pool[r] = bench_now() - t0
	end for
	pool_shutdown(pool)
	bench_report_single("rt_01_spawn", "microjobs_reusable_pool", s_pool, n_jobs, "jobs/s", chk_pool, emit_csv)

	sequence st_raw  = bench_stats(s_raw)
	sequence st_pool = bench_stats(s_pool)
	printf(1, "  -> Thread pool speedup vs raw spawn for %d micro-jobs: %.2fx (checksum %s)\n\n",
		{n_jobs,
		 st_raw[STAT_MEDIAN] / bench_iff(st_pool[STAT_MEDIAN] > 1e-9, st_pool[STAT_MEDIAN], 1e-9),
		 bench_iff(chk_raw = chk_pool, "OK", "MISMATCH")})
end procedure

main()
