--****
-- Single-Thread Benchmark 07: Surgical Bottleneck Probes (Old vs New / x86 vs x64)
--
-- Purpose:
--   Isolate individual VM / C-runtime costs so regressions between Old 4.2 and
--   New Threaded 4.2 (or between x86 and x64) can be traced to exact subsystems:
--     1) tight_int_loop:       Pure integer loop + dispatch (zero calls, zero alloc)
--     2) empty_call_overhead:  Millions of tiny function calls (fe.st / private_block swap in eui)
--     3) double_alloc_churn:   NewDouble / FreeD TLS free-list churn (floating-point heap ops)
--     4) seq_inplace_mutate:   In-place sequence read/write (Ref/DeRef + TLS globals check)
--     5) fpu_transcendental:   Trig/sqrt math (x87 80-bit long double vs 64-bit double)
--     6) string_concat_build:  Incremental string concatenation & reallocation
--
-- Compatibility: Pure Euphoria 4.1/4.2 (NO std/thread.e dependency).
--
-- Usage:
--   eui single/07_st_bottleneck_probes.ex [--quick|--default|--heavy] [--scale N] [--runs N] [--csv]
--

include bench_common.e

function probe_tight_int(integer iters)
	integer a = 1
	integer b = 7
	integer c = 13
	for i = 1 to iters do
		a += b
		if a > 1000000 then
			a -= 1000000
		end if
		b = xor_bits(b, c)
		c += 1
		if c > 1023 then
			c = 1
		end if
	end for
	return a + b + c
end function

function tiny_leaf(integer x, integer y)
	return x + y - 1
end function

function probe_call_overhead(integer calls)
	integer acc = 0
	for i = 1 to calls do
		acc = tiny_leaf(acc, remainder(i, 64))
		if acc > 1000000 then
			acc -= 1000000
		end if
	end for
	return acc
end function

function probe_double_churn(integer iters)
	atom a = 1.125
	atom b = 0.875
	atom acc = 0.0
	for i = 1 to iters do
		atom t = (a * 1.0000013 + b * 0.9999987) / 2.0
		a = b + 0.0000001
		b = t
		acc += t
	end for
	return floor(acc)
end function

function probe_seq_mutate(integer iters)
	sequence arr = repeat(1, 256)
	integer acc = 0
	for i = 1 to iters do
		integer idx = and_bits(i, 255) + 1
		integer v = arr[idx] + 1
		if v > 10000 then
			v = 1
		end if
		arr[idx] = v
		acc += v
		if acc > 100000000 then
			acc -= 100000000
		end if
	end for
	return acc
end function

function probe_fpu_math(integer iters)
	atom acc = 0.0
	for i = 1 to iters do
		atom x = i * 0.00037
		acc += sin(x) * cos(x) + sqrt(x + 1.0)
	end for
	return floor(acc)
end function

function probe_string_concat(integer reps)
	atom chk = 0
	for r = 1 to reps do
		sequence s = ""
		for i = 1 to 120 do
			s &= "abcd"
		end for
		chk += length(s) + s[1] + s[$]
	end for
	return chk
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

	bench_header("ST-07: Surgical Bottleneck Probes (VM, Calls, Doubles, Seqs, FPU)", cfg)

	integer n1 = bench_scaled_int(3000000, scale, 300000)
	sequence r1 = run_bench_loop(routine_id("probe_tight_int"), {n1}, warmup, runs)
	bench_report_single("st_07_probes", "tight_int_loop_dispatch", r1[1], n1, "iters/s", r1[2], emit_csv)

	integer n2 = bench_scaled_int(7500000, scale, 750000)
	sequence r2 = run_bench_loop(routine_id("probe_call_overhead"), {n2}, warmup, runs)
	bench_report_single("st_07_probes", "empty_call_frame_overhead", r2[1], n2, "calls/s", r2[2], emit_csv)

	integer n3 = bench_scaled_int(1500000, scale, 150000)
	sequence r3 = run_bench_loop(routine_id("probe_double_churn"), {n3}, warmup, runs)
	bench_report_single("st_07_probes", "double_alloc_free_churn", r3[1], n3, "ops/s", r3[2], emit_csv)

	integer n4 = bench_scaled_int(2500000, scale, 250000)
	sequence r4 = run_bench_loop(routine_id("probe_seq_mutate"), {n4}, warmup, runs)
	bench_report_single("st_07_probes", "seq_inplace_mutate_256", r4[1], n4, "ops/s", r4[2], emit_csv)

	integer n5 = bench_scaled_int(300000, scale, 30000)
	sequence r5 = run_bench_loop(routine_id("probe_fpu_math"), {n5}, warmup, runs)
	bench_report_single("st_07_probes", "fpu_sin_cos_sqrt_math", r5[1], n5, "ops/s", r5[2], emit_csv)

	integer n6 = bench_scaled_int(4000, scale, 400)
	sequence r6 = run_bench_loop(routine_id("probe_string_concat"), {n6}, warmup, runs)
	bench_report_single("st_07_probes", "string_concat_append_120x", r6[1], n6 * 120, "appends/s", r6[2], emit_csv)

	printf(1, "\n")
end procedure

main()
