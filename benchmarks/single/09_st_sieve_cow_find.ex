--****
-- Single-Thread Benchmark 09: Sieve of Eratosthenes (find_from + COW + variable-step FOR)
--
-- Purpose:
--   Cover patterns from demo/bench/sieve8k.ex that are absent from ST-01..ST-08:
--     1) sieve8k_cow_find:   find_from() + variable-step `for k = i2 to size by pos`
--                            + COW UNIQUE(seq) check hoisting on a 8192-element int seq
--     2) find_from_int_scan: Pure find_from() integer-sequence scan (detects speculative
--                            x87 fldz/fildll regression on the integer fast path)
--
-- Compatibility: Pure Euphoria 4.1/4.2 (NO std/thread.e dependency).
--
-- Usage:
--   eui single/09_st_sieve_cow_find.ex [--quick|--default|--heavy] [--scale N] [--runs N] [--csv]
--

include bench_common.e

constant ON = 1, OFF = 0

function probe_sieve(integer iterations, integer size)
	sequence all_on = repeat(ON, size)
	sequence flags = all_on
	integer count = 0
	for iter = 1 to iterations do
		count = 0
		flags = all_on
		integer pos = 2
		while pos <= size do
			pos = find(ON, flags, pos)
			if not pos then
				exit
			end if
			integer i2 = pos + pos
			for k = i2 to size by pos do
				flags[k] = OFF
			end for
			count += 1
			pos += 1
		end while
	end for
	return count
end function

function probe_find_from_scan(integer iterations, integer size)
	sequence flags = repeat(ON, size)
	integer pos = 2
	while pos <= size do
		pos = find(ON, flags, pos)
		if not pos then exit end if
		for k = pos + pos to size by pos do
			flags[k] = OFF
		end for
		pos += 1
	end while

	integer total = 0
	for iter = 1 to iterations do
		integer count = 0
		pos = 2
		while pos <= size do
			pos = find(ON, flags, pos)
			if not pos then exit end if
			count += 1
			pos += 1
		end while
		total = count
	end for
	return total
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

	bench_header("ST-09: Sieve8k (find_from + COW UNIQUE + variable-step FOR)", cfg)

	integer size = 8192
	integer iters_sieve = bench_scaled_int(2048, scale, 256)
	sequence r1 = run_bench_loop(routine_id("probe_sieve"), {iters_sieve, size}, warmup, runs)
	bench_report_single("st_09_sieve", "sieve8k_cow_find", r1[1], iters_sieve, "iters/s", r1[2], emit_csv)

	integer iters_find = bench_scaled_int(8192, scale, 1024)
	sequence r2 = run_bench_loop(routine_id("probe_find_from_scan"), {iters_find, size}, warmup, runs)
	bench_report_single("st_09_sieve", "find_from_int_scan", r2[1], iters_find, "scans/s", r2[2], emit_csv)

	printf(1, "\n")
end procedure

main()
