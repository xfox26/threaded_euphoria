--****
-- Single-Thread Benchmark 01: Pure CPU Compute (Integer, Floating-Point, Recursion)
--
-- Purpose:
--   Compare pure single-threaded compute performance between upstream Euphoria 4.2
--   and Threaded Euphoria 4.2 (`eui` and `euc`). Specifically probes:
--     A) Tight integer loops & VM dispatch (prime counting via trial division)
--     B) Floating-point math & NewDouble/FreeD TLS cache (Mandelbrot + trig sum)
--     C) Recursive call frames & private-block swapping (Tak function + recursive quicksort)
--
-- Compatibility: Pure Euphoria 4.1/4.2 (NO std/thread.e dependency).
--
-- Usage:
--   eui single/01_st_cpu_compute.ex [--quick|--default|--heavy] [--scale N] [--runs N] [--csv]
--

include bench_common.e
include workloads.e

function tak(integer x, integer y, integer z)
	if y >= x then
		return z
	end if
	return tak(tak(x - 1, y, z), tak(y - 1, z, x), tak(z - 1, x, y))
end function

function bench_trig_double(integer n)
	atom acc = 0.0
	for i = 1 to n do
		atom a = i * 0.0013
		atom s = sin(a)
		atom c = cos(a)
		acc += s * s + c * c + sqrt(a)
	end for
	return floor(acc)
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

function task_primes(integer limit_n)
	sequence res = count_primes_range(2, limit_n)
	return res[1] + res[2]
end function

function task_mandel(integer width, integer height, integer max_iter)
	return mandelbrot_rows(1, height, width, height, max_iter)
end function

function task_tak(integer reps)
	atom acc = 0
	for i = 1 to reps do
		acc += tak(18, 12, 6)
	end for
	return acc
end function

procedure main()
	sequence cfg = bench_parse_args()
	atom scale = cfg[CFG_SCALE]
	integer runs = cfg[CFG_RUNS]
	integer warmup = cfg[CFG_WARMUP]
	integer emit_csv = cfg[CFG_CSV]

	bench_header("ST-01: Pure CPU Compute (Int + Float/Double + Recursion)", cfg)

	-- A: Prime counting (integer loop)
	integer prime_limit = bench_scaled_int(120000, scale, 10000)
	sequence r1 = run_bench_loop(routine_id("task_primes"), {prime_limit}, warmup, runs)
	bench_report_single("st_01_cpu", "int_primes_trial_div", r1[1], prime_limit, "nums/s", r1[2], emit_csv)

	-- B: Mandelbrot (FP + NewDouble/FreeD TLS cache)
	integer m_width = 240
	integer m_height = bench_scaled_int(160, scale, 40)
	integer m_iter = 120
	sequence r2 = run_bench_loop(routine_id("task_mandel"), {m_width, m_height, m_iter}, warmup, runs)
	bench_report_single("st_01_cpu", "fp_mandelbrot_240xH", r2[1], m_width * m_height, "px/s", r2[2], emit_csv)

	-- C: Trigonometric double reduction (heavy double allocation/free)
	integer trig_n = bench_scaled_int(250000, scale, 25000)
	sequence r3 = run_bench_loop(routine_id("bench_trig_double"), {trig_n}, warmup, runs)
	bench_report_single("st_01_cpu", "fp_trig_double_cache", r3[1], trig_n, "ops/s", r3[2], emit_csv)

	-- D: Recursive Tak(18, 12, 6) (call frames & private_block stack)
	integer tak_reps = bench_scaled_int(12, scale, 2)
	sequence r4 = run_bench_loop(routine_id("task_tak"), {tak_reps}, warmup, runs)
	bench_report_single("st_01_cpu", "recursion_tak_18_12_6", r4[1], tak_reps * 63609, "calls/s", r4[2], emit_csv)

	printf(1, "\n")
end procedure

main()
