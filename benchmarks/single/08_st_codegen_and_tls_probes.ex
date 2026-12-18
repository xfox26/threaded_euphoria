--****
-- Single-Thread Benchmark 08: Codegen, Scratch-Local & Multi-Global TLS Probes
--
-- Purpose:
--   Regression-guard probes specifically targeting optimizations from Steps 1-5:
--     1) int_arith_branch_chain:   Tight integer arithmetic & comparisons (guards 793ba705/eba00e97)
--     2) int_floor_div_and_bits:   floor(a/b) + bitwise ops (guards block-local eudouble temp_dbl)
--     3) peek_poke_buffer_churn:   poke/poke4/peek/peek4u loops (guards block-local peek*/poke*_addr)
--     4) multi_global_rw_hotloop:  6 module globals mutated in a tight loop (guards _0eu_globals_t)
--     5) mixed_int_double_promote: Mixed int+double ops (guards block-local temp_d + NewDouble/FreeD)
--
-- Compatibility: Pure Euphoria 4.1/4.2 (NO std/thread.e dependency) — runs on OldBin & NewBin.
--
-- Usage:
--   eui single/08_st_codegen_and_tls_probes.ex [--quick|--default|--heavy] [--scale N] [--runs N] [--csv]
--

include std/machine.e
include bench_common.e

integer g_a = 1
integer g_b = 3
integer g_c = 7
integer g_d = 11
integer g_e = 17
integer g_f = 23

function probe_int_arith_chain(integer iters)
	integer x = 19
	integer y = 37
	integer z = 53
	for i = 1 to iters do
		x = x + y - 3
		if x > 500000 then
			x -= 500000
		end if
		y = y + 5
		if y > 10000 then
			y -= 9973
		end if
		z = z + (x > y) - (y > 5000)
		if z < 0 then
			z += 1000
		elsif z > 100000 then
			z -= 100000
		end if
	end for
	return x + y + z
end function

function probe_floor_div_bits(integer iters)
	integer acc = 17
	for i = 1 to iters do
		integer q1 = floor(i / 7)
		integer q2 = floor((-i) / 5)
		acc = xor_bits(acc + q1 - q2, and_bits(i, 255))
		if acc > 1000000 or acc < -1000000 then
			acc = and_bits(acc, 65535)
		end if
	end for
	return acc
end function

function probe_peek_poke(integer reps)
	atom buf = allocate(256)
	sequence init_bytes = repeat(0, 64)
	sequence init_dwords = repeat(0, 32)
	for i = 1 to 64 do
		init_bytes[i] = and_bits(i * 3 + 7, 255)
	end for
	for i = 1 to 32 do
		init_dwords[i] = i * 1021 + 17
	end for

	atom chk = 0
	for r = 1 to reps do
		poke(buf, init_bytes)
		poke4(buf + 64, init_dwords)
		sequence rb = peek({buf, 64})
		sequence rd = peek4u({buf + 64, 32})
		chk += rb[1] + rb[64] + rd[1] + rd[32]
		poke(buf, and_bits(r, 255))
		poke4(buf + 64, r)
		chk += peek(buf) + peek4u(buf + 64)
	end for

	free(buf)
	return remainder(chk, 100000000)
end function

function probe_multi_globals(integer iters)
	g_a = 1
	g_b = 3
	g_c = 7
	g_d = 11
	g_e = 17
	g_f = 23
	for i = 1 to iters do
		g_a += g_b
		if g_a > 500000 then g_a -= 500000 end if
		g_b += 1
		if g_b > 1000 then g_b = 1 end if
		g_c = xor_bits(g_c, g_a)
		g_d += and_bits(g_c, 63)
		if g_d > 500000 then g_d -= 500000 end if
		g_e += g_f
		if g_e > 500000 then g_e -= 500000 end if
		g_f = and_bits(g_d + g_e, 1023)
	end for
	return g_a + g_b + g_c + g_d + g_e + g_f
end function

function probe_mixed_int_double(integer iters)
	atom acc = 1.25
	for i = 1 to iters do
		integer k = and_bits(i, 127) + 1
		atom v = remainder(acc + k * 0.125, 1000.0)
		acc = v + 0.0625
	end for
	return floor(acc * 1000.0)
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

	bench_header("ST-08: Codegen, Scratch-Local & Multi-Global TLS Probes", cfg)

	integer n1 = bench_scaled_int(3000000, scale, 300000)
	sequence r1 = run_bench_loop(routine_id("probe_int_arith_chain"), {n1}, warmup, runs)
	bench_report_single("st_08_codegen", "int_arith_branch_chain", r1[1], n1, "iters/s", r1[2], emit_csv)

	integer n2 = bench_scaled_int(1500000, scale, 150000)
	sequence r2 = run_bench_loop(routine_id("probe_floor_div_bits"), {n2}, warmup, runs)
	bench_report_single("st_08_codegen", "int_floor_div_and_bits", r2[1], n2, "ops/s", r2[2], emit_csv)

	integer n3 = bench_scaled_int(40000, scale, 4000)
	sequence r3 = run_bench_loop(routine_id("probe_peek_poke"), {n3}, warmup, runs)
	bench_report_single("st_08_codegen", "peek_poke_buffer_churn", r3[1], n3, "reps/s", r3[2], emit_csv)

	integer n4 = bench_scaled_int(2500000, scale, 250000)
	sequence r4 = run_bench_loop(routine_id("probe_multi_globals"), {n4}, warmup, runs)
	bench_report_single("st_08_codegen", "multi_global_rw_hotloop", r4[1], n4, "iters/s", r4[2], emit_csv)

	integer n5 = bench_scaled_int(600000, scale, 60000)
	sequence r5 = run_bench_loop(routine_id("probe_mixed_int_double"), {n5}, warmup, runs)
	bench_report_single("st_08_codegen", "mixed_int_double_promote", r5[1], n5, "ops/s", r5[2], emit_csv)

	printf(1, "\n")
end procedure

main()
