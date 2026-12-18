--****
-- Parallel Benchmark 01: Single-Thread vs Logical Core Workers (`N = thread_cpu_count()`)
--
-- Purpose:
--   Compare single-threaded sequential execution against multi-threaded execution
--   using `workers = thread_cpu_count()` (or `--workers W`, or `--sweep` across
--   1, 2, 4, ..., N) across three CPU-bound workloads with bit-exact checksums:
--     1) Mandelbrot Set:
--          * Static row partitioning (shows load imbalance on uneven rows)
--          * Dynamic chunked thread pool (`pool_map` with fine strips)
--     2) Prime Counting (Trial Division):
--          * Dynamic chunked `pool_map` (handles heavier upper ranges smoothly)
--     3) Dense Matrix Multiplication (A * B^T):
--          * Zero-copy input distribution via `shared_freeze()` + `frozen_slice()`
--
-- Usage:
--   eui parallel/01_par_cpu_logical_cores.ex [--quick|--default|--heavy] [--workers N] [--sweep] [--csv]
--

include std/thread.e
include bench_common.e
include workloads.e

-- Shared handles for zero-copy frozen matrices (avoids cloning matrices on spawn)
atom g_sv_fz_a  = 0
atom g_sv_fz_bt = 0

-- ---------------------------------------------------------------------------
-- Workers
-- ---------------------------------------------------------------------------

function mandel_worker(sequence job)
	-- job = {y_start, y_end, width, height, max_iter}
	return mandelbrot_rows(job[1], job[2], job[3], job[4], job[5])
end function

function primes_worker(sequence job)
	-- job = {lo, hi}
	return count_primes_range(job[1], job[2])
end function

function matmul_worker(sequence job)
	-- job = {row_start, row_end}
	integer r1 = job[1]
	integer r2 = job[2]
	atom fz_a  = shared_get(g_sv_fz_a)
	atom fz_bt = shared_get(g_sv_fz_bt)
	sequence a_rows = frozen_slice(fz_a, r1, r2)
	sequence bt     = frozen_get(fz_bt)
	return matmul_rows_checksum(a_rows, bt, 1, length(a_rows))
end function

-- Build worker-count list for default vs --sweep mode
function build_worker_list(integer target_w, integer sweep)
	if not sweep then
		return {target_w}
	end if
	sequence list = {}
	integer w = 2
	while w < target_w do
		list = append(list, w)
		w *= 2
	end while
	if length(list) = 0 or list[$] != target_w then
		list = append(list, target_w)
	end if
	return list
end function

-- ---------------------------------------------------------------------------
-- Benchmark 1: Mandelbrot (1T vs Static Threads vs Dynamic Pool)
-- ---------------------------------------------------------------------------
procedure bench_mandelbrot(integer width, integer height, integer max_iter,
	sequence worker_counts, integer warmup, integer runs, integer emit_csv)
	printf(1, "[1/3] Mandelbrot Set (%dx%d, max_iter=%d)\n", {width, height, max_iter})

	-- 1T sequential baseline
	for w = 1 to warmup do
		atom ig = mandelbrot_rows(1, height, width, height, max_iter)
		if ig then end if
	end for
	sequence s1 = repeat(0.0, runs)
	atom chk_1t = 0
	for r = 1 to runs do
		atom t0 = bench_now()
		chk_1t = mandelbrot_rows(1, height, width, height, max_iter)
		s1[r] = bench_now() - t0
	end for
	sequence st1 = bench_stats(s1)
	atom base_med = st1[STAT_MEDIAN]
	bench_report_parallel("par_01_cores", "mandelbrot_1t_seq", "seq", 1, s1, base_med, chk_1t, chk_1t, emit_csv)

	integer m_rid = routine_id("mandel_worker")

	for wi = 1 to length(worker_counts) do
		integer nw = worker_counts[wi]

		-- Mode A: Static contiguous row blocks (raw thread_create / thread_join)
		sequence s_static = repeat(0.0, runs)
		atom chk_static = 0
		for r = 1 to runs do
			atom t0 = bench_now()
			sequence tids = repeat(0, nw)
			for i = 1 to nw do
				integer y1 = floor(((i - 1) * height) / nw) + 1
				integer y2 = floor((i * height) / nw)
				tids[i] = thread_create(m_rid, {{y1, y2, width, height, max_iter}}, 1)
			end for
			atom acc = 0
			for i = 1 to nw do
				sequence jr = thread_join(tids[i])
				acc += jr[2]
			end for
			s_static[r] = bench_now() - t0
			chk_static = acc
		end for
		bench_report_parallel("par_01_cores", "mandelbrot_static_split", "static",
			nw, s_static, base_med, chk_static, chk_1t, emit_csv)

		-- Mode B: Dynamic fine-grained strips via reusable thread pool
		integer strip_h = 4
		sequence jobs = {}
		integer y = 1
		while y <= height do
			integer y2 = y + strip_h - 1
			if y2 > height then y2 = height end if
			jobs = append(jobs, {y, y2, width, height, max_iter})
			y = y2 + 1
		end while

		sequence pool = pool_create(nw, length(jobs) + nw)
		if warmup > 0 then
			sequence igp = pool_map(pool, m_rid, jobs)
			if length(igp) then end if
		end if
		sequence s_dyn = repeat(0.0, runs)
		atom chk_dyn = 0
		for r = 1 to runs do
			atom t0 = bench_now()
			sequence res = pool_map(pool, m_rid, jobs)
			atom acc = 0
			for j = 1 to length(res) do
				acc += res[j]
			end for
			s_dyn[r] = bench_now() - t0
			chk_dyn = acc
		end for
		pool_shutdown(pool)
		bench_report_parallel("par_01_cores", "mandelbrot_dynamic_pool", "pool",
			nw, s_dyn, base_med, chk_dyn, chk_1t, emit_csv)
	end for
	printf(1, "\n")
end procedure

-- ---------------------------------------------------------------------------
-- Benchmark 2: Prime Counting (1T vs Dynamic Pool)
-- ---------------------------------------------------------------------------
procedure bench_primes(integer limit_n, sequence worker_counts,
	integer warmup, integer runs, integer emit_csv)
	printf(1, "[2/3] Prime Counting via Trial Division (2..%d)\n", {limit_n})

	for w = 1 to warmup do
		sequence ig = count_primes_range(2, limit_n)
		if length(ig) then end if
	end for
	sequence s1 = repeat(0.0, runs)
	atom chk_1t = 0
	for r = 1 to runs do
		atom t0 = bench_now()
		sequence res = count_primes_range(2, limit_n)
		s1[r] = bench_now() - t0
		chk_1t = res[1] * 1000000007 + res[2]
	end for
	sequence st1 = bench_stats(s1)
	atom base_med = st1[STAT_MEDIAN]
	bench_report_parallel("par_01_cores", "primes_1t_seq", "seq", 1, s1, base_med, chk_1t, chk_1t, emit_csv)

	integer p_rid = routine_id("primes_worker")
	for wi = 1 to length(worker_counts) do
		integer nw = worker_counts[wi]
		integer chunks = nw * 16
		sequence jobs = repeat(0, chunks)
		for c = 1 to chunks do
			integer lo = floor(((c - 1) * limit_n) / chunks) + 1
			integer hi = floor((c * limit_n) / chunks)
			if lo < 2 then lo = 2 end if
			jobs[c] = {lo, hi}
		end for

		sequence pool = pool_create(nw, chunks + nw)
		if warmup > 0 then
			sequence igp = pool_map(pool, p_rid, jobs)
			if length(igp) then end if
		end if
		sequence sp = repeat(0.0, runs)
		atom chk_p = 0
		for r = 1 to runs do
			atom t0 = bench_now()
			sequence out = pool_map(pool, p_rid, jobs)
			integer total_cnt = 0
			atom total_sum = 0
			for c = 1 to length(out) do
				total_cnt += out[c][1]
				total_sum = remainder(total_sum + out[c][2], 1000000007)
			end for
			sp[r] = bench_now() - t0
			chk_p = total_cnt * 1000000007 + total_sum
		end for
		pool_shutdown(pool)
		bench_report_parallel("par_01_cores", "primes_dynamic_pool", "pool",
			nw, sp, base_med, chk_p, chk_1t, emit_csv)
	end for
	printf(1, "\n")
end procedure

-- ---------------------------------------------------------------------------
-- Benchmark 3: Dense Matrix Multiplication (1T vs Frozen Zero-Copy Workers)
-- ---------------------------------------------------------------------------
procedure bench_matmul(integer n, sequence worker_counts,
	integer warmup, integer runs, integer emit_csv)
	printf(1, "[3/3] Dense Matrix Multiplication (%dx%d, shared_freeze zero-copy)\n", {n, n})

	sequence mat_a  = make_matrix(n, 101)
	sequence mat_b  = make_matrix(n, 202)
	sequence mat_bt = transpose_matrix(mat_b)

	for w = 1 to warmup do
		atom ig = matmul_rows_checksum(mat_a, mat_bt, 1, n)
		if ig then end if
	end for
	sequence s1 = repeat(0.0, runs)
	atom chk_1t = 0
	for r = 1 to runs do
		atom t0 = bench_now()
		chk_1t = matmul_rows_checksum(mat_a, mat_bt, 1, n)
		s1[r] = bench_now() - t0
	end for
	sequence st1 = bench_stats(s1)
	atom base_med = st1[STAT_MEDIAN]
	bench_report_parallel("par_01_cores", "matmul_1t_seq", "seq", 1, s1, base_med, chk_1t, chk_1t, emit_csv)

	atom fz_a  = shared_freeze(mat_a)
	atom fz_bt = shared_freeze(mat_bt)
	g_sv_fz_a  = shared_create(fz_a)
	g_sv_fz_bt = shared_create(fz_bt)
	integer mm_rid = routine_id("matmul_worker")

	for wi = 1 to length(worker_counts) do
		integer nw = worker_counts[wi]
		integer blocks = nw * 2
		if blocks > n then blocks = n end if
		sequence jobs = repeat(0, blocks)
		for b = 1 to blocks do
			integer r1 = floor(((b - 1) * n) / blocks) + 1
			integer r2 = floor((b * n) / blocks)
			jobs[b] = {r1, r2}
		end for

		sequence pool = pool_create(nw, blocks + nw)
		if warmup > 0 then
			sequence igp = pool_map(pool, mm_rid, jobs)
			if length(igp) then end if
		end if
		sequence sp = repeat(0.0, runs)
		atom chk_p = 0
		for r = 1 to runs do
			atom t0 = bench_now()
			sequence out = pool_map(pool, mm_rid, jobs)
			atom acc = 0
			for b = 1 to length(out) do
				acc += out[b]
			end for
			sp[r] = bench_now() - t0
			chk_p = acc
		end for
		pool_shutdown(pool)
		bench_report_parallel("par_01_cores", "matmul_frozen_pool", "pool",
			nw, sp, base_med, chk_p, chk_1t, emit_csv)
	end for

	shared_destroy(g_sv_fz_a)
	shared_destroy(g_sv_fz_bt)
	frozen_destroy(fz_a)
	frozen_destroy(fz_bt)
	printf(1, "\n")
end procedure

procedure main()
	sequence cfg = bench_parse_args()
	atom scale = cfg[CFG_SCALE]
	integer runs = cfg[CFG_RUNS]
	integer warmup = cfg[CFG_WARMUP]
	integer emit_csv = cfg[CFG_CSV]
	integer cpus = thread_cpu_count()
	integer target_w = cfg[CFG_WORKERS]
	if target_w <= 0 then
		target_w = cpus
	end if

	bench_header(sprintf("PAR-01: Single-Thread vs Logical Core Workers (CPUs=%d, Target=%d)", {cpus, target_w}), cfg)
	sequence worker_counts = build_worker_list(target_w, cfg[CFG_SWEEP])

	-- Workload 1: Mandelbrot
	integer m_w = 320
	integer m_h = bench_scaled_int(240, scale, 64)
	bench_mandelbrot(m_w, m_h, 200, worker_counts, warmup, runs, emit_csv)

	-- Workload 2: Prime counting
	integer p_lim = bench_scaled_int(350000, scale, 40000)
	bench_primes(p_lim, worker_counts, warmup, runs, emit_csv)

	-- Workload 3: Matrix multiplication
	integer mat_n = bench_scaled_int(140, scale, 48)
	if mat_n > 320 then mat_n = 320 end if
	bench_matmul(mat_n, worker_counts, warmup, runs, emit_csv)
end procedure

main()
