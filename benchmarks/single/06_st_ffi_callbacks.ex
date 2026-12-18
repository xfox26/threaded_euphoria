--****
-- Single-Thread Benchmark 06: Native C FFI (`c_func`) & `call_back()` Overhead
--
-- Purpose:
--   Measure the single-threaded cost of C foreign function calls and C-to-Euphoria
--   callbacks, verifying zero regression from Threaded Euphoria's lock-free chunked
--   `c_routine` table and stack-local callback argument passing (ADR-009):
--     A) Tight `c_func` loop calling native C `sin()` / `abs()`
--     B) Native C `qsort()` invoking a Euphoria `call_back()` comparator
--
-- Compatibility: Pure Euphoria 4.1/4.2 (NO std/thread.e dependency), Linux & Windows.
--
-- Usage:
--   eui single/06_st_ffi_callbacks.ex [--quick|--default|--heavy] [--scale N] [--runs N] [--csv]
--

include std/dll.e
include std/machine.e
include bench_common.e
include workloads.e

integer fn_c_abs = -1
integer fn_c_qsort = -1

function cmp_i32(atom pa, atom pb)
	integer a = peek4s(pa)
	integer b = peek4s(pb)
	if a < b then return -1 end if
	if a > b then return 1 end if
	return 0
end function

procedure init_ffi()
	atom libc = 0
	ifdef WINDOWS then
		libc = open_dll("msvcrt.dll")
	elsedef
		libc = open_dll({"libc.so.6", ""})
	end ifdef
	if libc = 0 then
		printf(2, "ERROR: Unable to open C runtime library.\n")
		abort(1)
	end if
	-- Use explicit '+' cdecl prefix so 32-bit Windows msvcrt.dll matches cleanly
	fn_c_abs   = define_c_func(libc, "+abs",   {C_INT}, C_INT)
	fn_c_qsort = define_c_proc(libc, "+qsort", {C_POINTER, C_POINTER, C_POINTER, C_POINTER})
	if fn_c_abs = -1 or fn_c_qsort = -1 then
		printf(2, "ERROR: Unable to bind abs/qsort from C runtime.\n")
		abort(1)
	end if
end procedure

function task_cfunc_calls(integer iters)
	atom acc = 0
	for i = 1 to iters do
		integer v = c_func(fn_c_abs, {-(remainder(i, 10000) + 1)})
		acc = remainder(acc + v, 1000000007)
	end for
	return acc
end function

function task_qsort_callback(integer n_elems, atom cb_addr)
	atom buf = allocate(n_elems * 4)
	integer s = 9876543
	for i = 0 to n_elems - 1 do
		s = lcg_next(s)
		poke4(buf + i * 4, remainder(s, 1000000))
	end for
	c_proc(fn_c_qsort, {buf, n_elems, 4, cb_addr})
	integer first_v = peek4s(buf)
	integer mid_v   = peek4s(buf + floor(n_elems / 2) * 4)
	integer last_v  = peek4s(buf + (n_elems - 1) * 4)
	free(buf)
	if first_v > mid_v or mid_v > last_v then
		printf(2, "ERROR: qsort result out of order!\n")
		abort(1)
	end if
	return first_v + mid_v + last_v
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

	init_ffi()
	atom cb_addr = call_back({'+', routine_id("cmp_i32")})

	bench_header("ST-06: Native C FFI (c_func) & call_back() Overhead", cfg)

	integer n_calls = bench_scaled_int(500000, scale, 50000)
	sequence r1 = run_bench_loop(routine_id("task_cfunc_calls"), {n_calls}, warmup, runs)
	bench_report_single("st_06_ffi", "c_func_libc_abs", r1[1], n_calls, "calls/s", r1[2], emit_csv)

	integer n_qsort = bench_scaled_int(25000, scale, 2500)
	sequence r2 = run_bench_loop(routine_id("task_qsort_callback"), {n_qsort, cb_addr}, warmup, runs)
	bench_report_single("st_06_ffi", "c_qsort_with_callback", r2[1], n_qsort, "elems/s", r2[2], emit_csv)

	printf(1, "\n")
end procedure

main()
