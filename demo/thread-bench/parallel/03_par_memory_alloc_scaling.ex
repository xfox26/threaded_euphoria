--****
-- Parallel Benchmark 03: Isolated Per-Thread Heap & Memory Allocation Scaling
--
-- Purpose:
--   Validate one of Threaded Euphoria's core architectural strengths (ADR-004):
--   isolated per-thread heaps (`EU_TLS` free-lists + non-atomic refcounting)
--   allow allocation-heavy Euphoria code to scale across CPU cores without
--   global allocator or atomic refcount contention.
--
--   Workloads (1T sequential vs N = thread_cpu_count() workers):
--     1) Heavy sequence allocation, aliased slicing (RHS_Slice) & sprintf() churn
--     2) Concurrent PCRE regex matching + string extraction (`std/regex.e`)
--
-- Usage:
--   eui parallel/03_par_memory_alloc_scaling.ex [--quick|--default|--heavy] [--workers N] [--sweep] [--csv]
--

include std/regex.e as re
include std/thread.e
include bench_common.e
include workloads.e

function alloc_worker(sequence job)
	return alloc_transform_chunk(job[1], job[2])
end function

function regex_chunk_worker(sequence job)
	integer start_id = job[1]
	integer count    = job[2]
	re:regex pat = re:new("([A-Z]+)\\s+id=([0-9]+)\\s+lat=([0-9]+\\.[0-9]+)\\s+path=(/[a-z0-9_/]+)")
	sequence samples = {
		"INFO id=10492 lat=12.45 path=/api/v2/orders",
		"WARN id=20811 lat=184.20 path=/api/v2/payments/retry",
		"ERROR id=30999 lat=512.05 path=/auth/token/refresh",
		"INFO id=41200 lat=3.14 path=/health/ready"
	}
	atom chk = 0
	for i = 0 to count - 1 do
		integer id = start_id + i
		sequence line = samples[remainder(id, 4) + 1]
		object m = re:find(pat, line)
		if sequence(m) then
			chk = remainder(chk + m[1][1] + m[1][2] + length(m), 1000000007)
		end if
	end for
	return chk
end function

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

procedure run_chunked_scaling(sequence title, sequence key, integer rid,
	integer total_items, sequence worker_counts, integer warmup, integer runs, integer emit_csv)
	printf(1, "%s (%d total items)\n", {title, total_items})

	-- 1T sequential baseline
	for w = 1 to warmup do
		atom ig = call_func(rid, {{1, total_items}})
		if ig then end if
	end for
	sequence s1 = repeat(0.0, runs)
	atom chk_1t = 0
	for r = 1 to runs do
		atom t0 = bench_now()
		chk_1t = call_func(rid, {{1, total_items}})
		s1[r] = bench_now() - t0
	end for
	sequence st1 = bench_stats(s1)
	atom base_med = st1[STAT_MEDIAN]
	bench_report_parallel("par_03_mem", key & "_1t_seq", "seq", 1, s1, base_med, chk_1t, chk_1t, emit_csv)

	for wi = 1 to length(worker_counts) do
		integer nw = worker_counts[wi]
		integer chunks = nw * 4
		sequence jobs = repeat(0, chunks)
		integer pos = 1
		for c = 1 to chunks do
			integer next_pos = floor((c * total_items) / chunks) + 1
			jobs[c] = {pos, next_pos - pos}
			pos = next_pos
		end for

		sequence pool = pool_create(nw, chunks + nw)
		if warmup > 0 then
			sequence igp = pool_map(pool, rid, jobs)
			if length(igp) then end if
		end if
		sequence sp = repeat(0.0, runs)
		atom chk_p = 0
		for r = 1 to runs do
			atom t0 = bench_now()
			sequence out = pool_map(pool, rid, jobs)
			atom acc = 0
			for c = 1 to length(out) do
				acc = remainder(acc + out[c], 1000000007)
			end for
			sp[r] = bench_now() - t0
			chk_p = acc
		end for
		pool_shutdown(pool)
		bench_report_parallel("par_03_mem", key & "_pool", "pool", nw, sp, base_med, chk_p, chk_1t, emit_csv)
	end for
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

	bench_header(sprintf("PAR-03: Per-Thread Isolated Heap & Memory Scaling (CPUs=%d, Target=%d)",
		{cpus, target_w}), cfg)
	sequence worker_counts = build_worker_list(target_w, cfg[CFG_SWEEP])

	integer n_alloc = bench_scaled_int(120000, scale, 12000)
	run_chunked_scaling("[1/2] Sequence Alloc + Aliased Slice + sprintf Churn",
		"alloc_slice_fmt", routine_id("alloc_worker"),
		n_alloc, worker_counts, warmup, runs, emit_csv)

	integer n_regex = bench_scaled_int(120000, scale, 12000)
	run_chunked_scaling("[2/2] Parallel PCRE Regex Parsing (std/regex.e)",
		"pcre_regex_parse", routine_id("regex_chunk_worker"),
		n_regex, worker_counts, warmup, runs, emit_csv)
end procedure

main()
