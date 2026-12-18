--****
-- Single-Thread Benchmark 03: Module Globals (EU_TLS) vs Local Variables
--
-- Purpose:
--   Surgically measure the cost of `_Thread_local` (EU_TLS) storage for
--   module/file-level globals in translated C (`euc`) and interpreter (`eui`):
--     A) Tight integer loop reading/writing local private variables (stack/frame)
--     B) Identical loop reading/writing module-level global variables (EU_TLS in threaded euc)
--     C) Sequence indexing through a module-level global sequence vs local sequence
--   Reports both raw timings and the Global/Local ratio so single-thread vs
--   threaded comparisons immediately reveal any TLS access penalty.
--
-- Compatibility: Pure Euphoria 4.1/4.2 (NO std/thread.e dependency).
--
-- Usage:
--   eui single/03_st_globals_tls.ex [--quick|--default|--heavy] [--scale N] [--runs N] [--csv]
--

include bench_common.e

-- Module-level globals (stored in EU_TLS in Threaded Euphoria euc)
integer g_a = 0
integer g_b = 1
integer g_c = 2
atom    g_acc = 0.0
sequence g_table = repeat(0, 64)

procedure init_table()
	for i = 1 to 64 do
		g_table[i] = i * 7 + 3
	end for
end procedure

function loop_local_int(integer iters)
	integer a = 1
	integer b = 3
	integer c = 5
	for i = 1 to iters do
		a = remainder(a + b + i, 1000003)
		b = remainder(b + c + 1, 1000003)
		c = remainder(c + a + 2, 1000003)
	end for
	return a + b + c
end function

function loop_global_int(integer iters)
	g_a = 1
	g_b = 3
	g_c = 5
	for i = 1 to iters do
		g_a = remainder(g_a + g_b + i, 1000003)
		g_b = remainder(g_b + g_c + 1, 1000003)
		g_c = remainder(g_c + g_a + 2, 1000003)
	end for
	return g_a + g_b + g_c
end function

function loop_local_seq(integer iters)
	sequence tbl = g_table
	atom acc = 0
	for i = 1 to iters do
		integer idx = remainder(i, 64) + 1
		integer v = tbl[idx]
		tbl[idx] = remainder(v + 3, 100000)
		acc += v
	end for
	return remainder(acc, 1000000007)
end function

function loop_global_seq(integer iters)
	init_table()
	g_acc = 0
	for i = 1 to iters do
		integer idx = remainder(i, 64) + 1
		integer v = g_table[idx]
		g_table[idx] = remainder(v + 3, 100000)
		g_acc += v
	end for
	return remainder(g_acc, 1000000007)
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

	init_table()
	bench_header("ST-03: Module Globals (EU_TLS) vs Local Variables", cfg)

	integer n_int = bench_scaled_int(2500000, scale, 250000)
	sequence rl_int = run_bench_loop(routine_id("loop_local_int"),  {n_int}, warmup, runs)
	sequence rg_int = run_bench_loop(routine_id("loop_global_int"), {n_int}, warmup, runs)
	bench_report_single("st_03_tls", "int_loop_local_privates", rl_int[1], n_int, "iters/s", rl_int[2], emit_csv)
	bench_report_single("st_03_tls", "int_loop_module_globals", rg_int[1], n_int, "iters/s", rg_int[2], emit_csv)

	sequence sl_int = bench_stats(rl_int[1])
	sequence sg_int = bench_stats(rg_int[1])
	atom int_ratio = sg_int[STAT_MEDIAN] / bench_iff(sl_int[STAT_MEDIAN] > 1e-9, sl_int[STAT_MEDIAN], 1e-9)

	integer n_seq = bench_scaled_int(1500000, scale, 150000)
	init_table()
	sequence rl_seq = run_bench_loop(routine_id("loop_local_seq"),  {n_seq}, warmup, runs)
	sequence rg_seq = run_bench_loop(routine_id("loop_global_seq"), {n_seq}, warmup, runs)
	bench_report_single("st_03_tls", "seq_loop_local_privates", rl_seq[1], n_seq, "iters/s", rl_seq[2], emit_csv)
	bench_report_single("st_03_tls", "seq_loop_module_globals", rg_seq[1], n_seq, "iters/s", rg_seq[2], emit_csv)

	sequence sl_seq = bench_stats(rl_seq[1])
	sequence sg_seq = bench_stats(rg_seq[1])
	atom seq_ratio = sg_seq[STAT_MEDIAN] / bench_iff(sl_seq[STAT_MEDIAN] > 1e-9, sl_seq[STAT_MEDIAN], 1e-9)

	printf(1, "\n  TLS Overhead Ratios (global_med / local_med):\n")
	printf(1, "    Integer globals vs locals  : %.3fx\n", {int_ratio})
	printf(1, "    Sequence globals vs locals : %.3fx\n\n", {seq_ratio})
end procedure

main()
