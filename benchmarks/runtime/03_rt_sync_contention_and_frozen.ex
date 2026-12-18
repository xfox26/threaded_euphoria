--****
-- Runtime Benchmark 03: Synchronization Contention & Zero-Copy `shared_freeze()` Scaling
--
-- Purpose:
--   Measure synchronization primitive throughput under increasing contention
--   and contrast mutable full-copy `shared_get()` vs immutable zero-copy `shared_freeze()`:
--     1) `shared_add(sv, 1)` atomic increment under 1, 2, 4, N contending threads
--     2) `mutex_lock` + `shared_get/set` + `mutex_unlock` under 1, 2, 4, N threads
--     3) Condition variable ping-pong (`cond_wait` / `cond_signal`)
--     4) Parallel read scaling on a 20,000-element table:
--          * `shared_get()` (copies entire sequence on every read)
--          * `shared_freeze()` + `frozen_at()` (zero-copy O(1) element lookup)
--
-- Usage:
--   eui runtime/03_rt_sync_contention_and_frozen.ex [--quick|--default|--heavy] [--csv]
--

include std/thread.e
include bench_common.e

-- 1. shared_add contention worker
function worker_shared_add(atom sv, integer ops)
	atom last = 0
	for i = 1 to ops do
		last = shared_add(sv, 1)
	end for
	return last
end function

-- 2. mutex + shared_get/set contention worker
function worker_mutex_inc(atom mtx, atom sv, integer ops)
	atom last = 0
	for i = 1 to ops do
		mutex_lock(mtx)
		last = shared_get(sv) + 1
		shared_set(sv, last)
		mutex_unlock(mtx)
	end for
	return last
end function

-- 3. Condition variable ping-pong partner
procedure cond_pong_worker(atom mtx, atom cv, atom turn_sv, integer rounds)
	for i = 1 to rounds do
		mutex_lock(mtx)
		while shared_get(turn_sv) != 1 do
			cond_wait(cv, mtx)
		end while
		shared_set(turn_sv, 0)
		cond_signal(cv)
		mutex_unlock(mtx)
	end for
end procedure

-- 4a. Reader using shared_get (full deep copy per lookup)
function reader_shared_get(atom sv, integer reads)
	atom acc = 0
	for i = 1 to reads do
		sequence tbl = shared_get(sv)
		integer idx = remainder(i * 17, length(tbl)) + 1
		acc += tbl[idx]
	end for
	return acc
end function

-- 4b. Reader using shared_freeze + frozen_at (zero-copy direct read)
function reader_frozen_at(atom fz, integer reads)
	integer n = frozen_len(fz)
	atom acc = 0
	for i = 1 to reads do
		integer idx = remainder(i * 17, n) + 1
		acc += frozen_at(fz, idx)
	end for
	return acc
end function

function build_levels(integer cpus)
	sequence levels = {1}
	integer w = 2
	while w < cpus do
		levels = append(levels, w)
		w *= 2
	end while
	if cpus > 1 and levels[$] != cpus then
		levels = append(levels, cpus)
	end if
	return levels
end function

procedure main()
	sequence cfg = bench_parse_args()
	atom scale = cfg[CFG_SCALE]
	integer runs = cfg[CFG_RUNS]
	integer emit_csv = cfg[CFG_CSV]
	integer cpus = thread_cpu_count()
	sequence levels = build_levels(cpus)

	bench_header(sprintf("RT-03: Sync Contention (shared_add / mutex / cond) & shared_freeze (CPUs=%d)",
		{cpus}), cfg)

	-- -----------------------------------------------------------------------
	-- 1. shared_add contention sweep
	-- -----------------------------------------------------------------------
	printf(1, "[1/4] shared_add(sv, 1) Contention Sweep\n")
	integer add_total = bench_scaled_int(80000, scale, 16000)
	integer add_rid = routine_id("worker_shared_add")
	for li = 1 to length(levels) do
		integer nw = levels[li]
		integer per_t = floor(add_total / nw)
		sequence samples = repeat(0.0, runs)
		atom final_v = 0
		for r = 1 to runs do
			atom sv = shared_create(0)
			atom t0 = bench_now()
			if nw = 1 then
				atom ig = worker_shared_add(sv, per_t)
				if ig then end if
			else
				sequence tids = repeat(0, nw)
				for i = 1 to nw do
					tids[i] = thread_create(add_rid, {sv, per_t}, 1)
				end for
				for i = 1 to nw do
					sequence jr = thread_join(tids[i])
					if length(jr) then end if
				end for
			end if
			samples[r] = bench_now() - t0
			final_v = shared_get(sv)
			shared_destroy(sv)
		end for
		bench_report_single("rt_03_sync", sprintf("shared_add_%dT", {nw}),
			samples, nw * per_t, "ops/s", final_v, emit_csv)
	end for
	printf(1, "\n")

	-- -----------------------------------------------------------------------
	-- 2. mutex + shared_get/set contention sweep
	-- -----------------------------------------------------------------------
	printf(1, "[2/4] mutex_lock + shared_get/set + mutex_unlock Contention Sweep\n")
	integer mtx_total = bench_scaled_int(40000, scale, 8000)
	integer mtx_rid = routine_id("worker_mutex_inc")
	for li = 1 to length(levels) do
		integer nw = levels[li]
		integer per_t = floor(mtx_total / nw)
		sequence samples = repeat(0.0, runs)
		atom final_v = 0
		for r = 1 to runs do
			atom mtx = mutex_create()
			atom sv  = shared_create(0)
			atom t0 = bench_now()
			if nw = 1 then
				atom ig = worker_mutex_inc(mtx, sv, per_t)
				if ig then end if
			else
				sequence tids = repeat(0, nw)
				for i = 1 to nw do
					tids[i] = thread_create(mtx_rid, {mtx, sv, per_t}, 1)
				end for
				for i = 1 to nw do
					sequence jr = thread_join(tids[i])
					if length(jr) then end if
				end for
			end if
			samples[r] = bench_now() - t0
			final_v = shared_get(sv)
			shared_destroy(sv)
			mutex_destroy(mtx)
		end for
		bench_report_single("rt_03_sync", sprintf("mutex_shared_inc_%dT", {nw}),
			samples, nw * per_t, "ops/s", final_v, emit_csv)
	end for
	printf(1, "\n")

	-- -----------------------------------------------------------------------
	-- 3. Condition variable ping-pong latency
	-- -----------------------------------------------------------------------
	printf(1, "[3/4] Condition Variable Ping-Pong (cond_wait / cond_signal)\n")
	integer cond_rounds = bench_scaled_int(4000, scale, 800)
	integer cond_rid = routine_id("cond_pong_worker")
	sequence s_cond = repeat(0.0, runs)
	for r = 1 to runs do
		atom mtx = mutex_create()
		atom cv  = cond_create()
		atom turn_sv = shared_create(0)
		atom tid = thread_create(cond_rid, {mtx, cv, turn_sv, cond_rounds}, 1)
		atom t0 = bench_now()
		for i = 1 to cond_rounds do
			mutex_lock(mtx)
			shared_set(turn_sv, 1)
			cond_signal(cv)
			while shared_get(turn_sv) != 0 do
				cond_wait(cv, mtx)
			end while
			mutex_unlock(mtx)
		end for
		s_cond[r] = bench_now() - t0
		sequence jr = thread_join(tid)
		if length(jr) then end if
		shared_destroy(turn_sv)
		cond_destroy(cv)
		mutex_destroy(mtx)
	end for
	bench_report_single("rt_03_sync", "cond_var_pingpong",
		s_cond, cond_rounds * 2, "signals/s", cond_rounds, emit_csv)
	printf(1, "\n")

	-- -----------------------------------------------------------------------
	-- 4. shared_get() full-copy vs shared_freeze() + frozen_at() zero-copy
	-- -----------------------------------------------------------------------
	integer tbl_len = 20000
	sequence big_tbl = repeat(0, tbl_len)
	for i = 1 to tbl_len do
		big_tbl[i] = i
	end for
	atom sv_big = shared_create(big_tbl)
	atom fz_big = shared_freeze(big_tbl)

	printf(1, "[4/4] Read-Only 20k Table: shared_get() Full-Copy vs shared_freeze() Zero-Copy\n")
	integer get_reads = bench_scaled_int(400, scale, 80)
	integer sg_rid = routine_id("reader_shared_get")
	sequence s_sg1 = repeat(0.0, runs)
	atom chk_sg = 0
	for r = 1 to runs do
		atom t0 = bench_now()
		chk_sg = reader_shared_get(sv_big, get_reads)
		s_sg1[r] = bench_now() - t0
	end for
	bench_report_single("rt_03_sync", "shared_get_20k_1T", s_sg1, get_reads, "reads/s", chk_sg, emit_csv)

	integer fz_reads = bench_scaled_int(400000, scale, 80000)
	integer fz_rid = routine_id("reader_frozen_at")
	sequence s_fz1 = repeat(0.0, runs)
	atom chk_fz1 = 0
	for r = 1 to runs do
		atom t0 = bench_now()
		chk_fz1 = reader_frozen_at(fz_big, fz_reads)
		s_fz1[r] = bench_now() - t0
	end for
	sequence st_fz1 = bench_stats(s_fz1)
	bench_report_single("rt_03_sync", "frozen_at_20k_1T", s_fz1, fz_reads, "reads/s", chk_fz1, emit_csv)

	-- Parallel frozen_at across all logical CPUs using a pre-warmed thread pool
	integer per_cpu_reads = floor(fz_reads / cpus)
	sequence fz_pool = pool_create(cpus, cpus * 2)
	sequence s_fzn = repeat(0.0, runs)
	atom chk_fzn = 0
	for r = 1 to runs do
		atom t0 = bench_now()
		sequence futs = repeat(0, cpus)
		for i = 1 to cpus do
			futs[i] = pool_submit(fz_pool, fz_rid, {fz_big, per_cpu_reads})
		end for
		atom acc = 0
		for i = 1 to cpus do
			sequence jr = pool_await(futs[i])
			acc += jr[2]
		end for
		s_fzn[r] = bench_now() - t0
		chk_fzn = acc
	end for
	pool_shutdown(fz_pool)
	sequence st_fzn = bench_stats(s_fzn)
	bench_report_single("rt_03_sync", sprintf("frozen_at_20k_%dT", {cpus}),
		s_fzn, per_cpu_reads * cpus, "reads/s", chk_fzn, emit_csv)

	sequence st_sg1 = bench_stats(s_sg1)
	atom rate_sg  = get_reads / bench_iff(st_sg1[STAT_MEDIAN] > 1e-9, st_sg1[STAT_MEDIAN], 1e-9)
	atom rate_fz1 = fz_reads / bench_iff(st_fz1[STAT_MEDIAN] > 1e-9, st_fz1[STAT_MEDIAN], 1e-9)
	atom rate_fzn = (per_cpu_reads * cpus) / bench_iff(st_fzn[STAT_MEDIAN] > 1e-9, st_fzn[STAT_MEDIAN], 1e-9)
	printf(1, "  -> frozen_at(1T) vs shared_get(1T) throughput gain : %.1fx\n", {rate_fz1 / rate_sg})
	printf(1, "  -> frozen_at(%dT) vs frozen_at(1T) parallel scaling: %.2fx\n\n",
		{cpus, rate_fzn / rate_fz1})

	shared_destroy(sv_big)
	frozen_destroy(fz_big)
end procedure

main()
