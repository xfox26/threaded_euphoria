--****
-- Single-Thread Benchmark 02: Memory Allocator, Slicing (COW) & sprintf() Buffers
--
-- Purpose:
--   Measure single-threaded overhead of the memory and string subsystems modified
--   for thread-safety in Threaded Euphoria:
--     A) Sequence allocation, append, and nested structure churn (TLS EMalloc/EFree)
--     B) Heavy slicing on aliased sequences (ref > 1) testing fixed RHS_Slice()
--     C) Intensive sprintf() formatting testing TLS `collect` buffer in be_w.c
--
-- Compatibility: Pure Euphoria 4.1/4.2 (NO std/thread.e dependency).
--
-- Usage:
--   eui single/02_st_memory_sequences.ex [--quick|--default|--heavy] [--scale N] [--runs N] [--csv]
--

include bench_common.e
include workloads.e

function task_alloc_append(integer count)
	atom chk = 0
	for i = 1 to count do
		sequence s = {}
		for k = 1 to 24 do
			s = append(s, i + k)
		end for
		sequence nested = {s, s[1..12], repeat(i, 8)}
		chk = remainder(chk + length(nested[1]) + nested[2][1] + nested[3][8], 1000000007)
	end for
	return chk
end function

function task_aliased_slices(integer count)
	-- Create a shared base sequence with ref > 1
	sequence base = repeat(0, 256)
	for i = 1 to 256 do
		base[i] = i * 3 + 7
	end for
	sequence alias_a = base
	sequence alias_b = base
	atom chk = 0
	for i = 1 to count do
		integer lo = remainder(i * 13, 180) + 1
		integer hi = lo + 63
		sequence sl1 = alias_a[lo..hi]
		sequence sl2 = alias_b[lo + 5..hi + 5]
		chk = remainder(chk + sl1[1] + sl1[$] + sl2[1] + sl2[$], 1000000007)
	end for
	return chk
end function

function task_sprintf_storm(integer count)
	atom chk = 0
	for i = 1 to count do
		sequence s = sprintf("req=%06d user=u%04d lat=%.3f ok=%d tag=%s",
			{i, remainder(i, 9999), i * 0.125, remainder(i, 2), "BENCH"})
		chk = remainder(chk + length(s) + s[1] + s[$], 1000000007)
	end for
	return chk
end function

function task_mixed_churn(integer count)
	return alloc_transform_chunk(1, count)
end function

function run_bench_loop(integer rid, sequence args, integer warmup, integer runs)
	for w = 1 to warmup do
		object ig = call_func(rid, args)
		if atom(ig) then end if
	end for
	sequence samples = repeat(0.0, runs)
	atom last_chk = 0
	for r = 1 to runs do
		atom t0 = bench_now()
		last_chk = call_func(rid, args)
		samples[r] = bench_now() - t0
	end for
	return {samples, last_chk}
end function

procedure main()
	sequence cfg = bench_parse_args()
	atom scale = cfg[CFG_SCALE]
	integer runs = cfg[CFG_RUNS]
	integer warmup = cfg[CFG_WARMUP]
	integer emit_csv = cfg[CFG_CSV]

	bench_header("ST-02: Memory Allocator, Aliased Slicing (RHS_Slice) & sprintf", cfg)

	integer n_alloc = bench_scaled_int(40000, scale, 4000)
	sequence r1 = run_bench_loop(routine_id("task_alloc_append"), {n_alloc}, warmup, runs)
	bench_report_single("st_02_mem", "seq_alloc_append_nested", r1[1], n_alloc, "seqs/s", r1[2], emit_csv)

	integer n_slice = bench_scaled_int(150000, scale, 15000)
	sequence r2 = run_bench_loop(routine_id("task_aliased_slices"), {n_slice}, warmup, runs)
	bench_report_single("st_02_mem", "aliased_rhs_slice_cow", r2[1], n_slice * 2, "slices/s", r2[2], emit_csv)

	integer n_fmt = bench_scaled_int(60000, scale, 6000)
	sequence r3 = run_bench_loop(routine_id("task_sprintf_storm"), {n_fmt}, warmup, runs)
	bench_report_single("st_02_mem", "sprintf_tls_collect_storm", r3[1], n_fmt, "fmts/s", r3[2], emit_csv)

	integer n_mix = bench_scaled_int(30000, scale, 3000)
	sequence r4 = run_bench_loop(routine_id("task_mixed_churn"), {n_mix}, warmup, runs)
	bench_report_single("st_02_mem", "mixed_alloc_slice_sprintf", r4[1], n_mix, "items/s", r4[2], emit_csv)

	printf(1, "\n")
end procedure

main()
