--****
-- Runtime Benchmark 05: `std/try.e` Isolated Error-Capture Overhead
--
-- Purpose:
--   Measure the practical cost of `std/try.e` (`try_call` / `try_or`), which
--   executes a routine inside an isolated worker thread to safely catch runtime
--   errors (`crash()` / `RTFatal`) with natural module-global rollback:
--     1) Direct function call baseline
--     2) `try_call()` success path (spawns + joins isolated worker)
--     3) `try_call()` caught `crash()` path (error capture + rollback)
--
-- Usage:
--   eui runtime/05_rt_try_isolation_cost.ex [--quick|--default|--heavy] [--csv]
--

include std/error.e
include std/try.e
include bench_common.e

function safe_compute(integer x)
	return x * x + 1
end function

function failing_compute(integer x)
	crash(sprintf("simulated failure for %d", {x}))
	return 0
end function

procedure main()
	sequence cfg = bench_parse_args()
	atom scale = cfg[CFG_SCALE]
	integer runs = cfg[CFG_RUNS]
	integer emit_csv = cfg[CFG_CSV]

	bench_header("RT-05: std/try.e Isolated Error-Capture Overhead", cfg)

	integer safe_rid = routine_id("safe_compute")
	integer fail_rid = routine_id("failing_compute")

	-- 1. Direct call baseline
	integer n_direct = bench_scaled_int(6000000, scale, 600000)
	sequence s_dir = repeat(0.0, runs)
	atom chk = 0
	for r = 1 to runs do
		atom t0 = bench_now()
		atom acc = 0
		for i = 1 to n_direct do
			acc = remainder(acc + safe_compute(i), 1000000007)
		end for
		s_dir[r] = bench_now() - t0
		chk = acc
	end for
	bench_report_single("rt_05_try", "direct_call_baseline", s_dir, n_direct, "calls/s", chk, emit_csv)

	-- 2. try_call() success path
	integer n_try = bench_scaled_int(200, scale, 40)
	sequence s_ok = repeat(0.0, runs)
	for r = 1 to runs do
		atom t0 = bench_now()
		atom acc = 0
		for i = 1 to n_try do
			sequence res = try_call(safe_rid, {i})
			if res[1] = TRY_OK then
				acc = remainder(acc + res[2], 1000000007)
			end if
		end for
		s_ok[r] = bench_now() - t0
		chk = acc
	end for
	sequence st_ok = bench_stats(s_ok)
	atom us_ok = (st_ok[STAT_MEDIAN] / n_try) * 1e6
	printf(1, "  [note] try_call_ok latency = %.0f us/call\n", {us_ok})
	bench_report_single("rt_05_try", "try_call_ok",
		s_ok, n_try, "calls/s", chk, emit_csv)

	-- 3. try_call() caught crash() path
	sequence s_err = repeat(0.0, runs)
	for r = 1 to runs do
		atom t0 = bench_now()
		integer caught = 0
		for i = 1 to n_try do
			sequence res = try_call(fail_rid, {i})
			if res[1] = TRY_ERROR then
				caught += 1
			end if
		end for
		s_err[r] = bench_now() - t0
		chk = caught
	end for
	sequence st_err = bench_stats(s_err)
	atom us_err = (st_err[STAT_MEDIAN] / n_try) * 1e6
	printf(1, "  [note] try_call_caught_err latency = %.0f us/call\n", {us_err})
	bench_report_single("rt_05_try", "try_call_caught_err",
		s_err, n_try, "calls/s", chk, emit_csv)

	printf(1, "\n")
end procedure

main()
