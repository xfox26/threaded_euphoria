--****
-- Single-Thread Benchmark 04: Real-World Standard Library Workloads
--
-- Purpose:
--   Measure representative single-threaded standard library workloads on both
--   upstream Euphoria 4.2 and Threaded Euphoria 4.2:
--     A) std/regex.e (PCRE matching & capture extraction over synthetic logs)
--     B) std/map.e   (hash map insert, lookup, update, and remove churn)
--     C) std/sort.e  (sorting large sequences of strings and structured records)
--
-- Compatibility: Pure Euphoria 4.1/4.2 (NO std/thread.e dependency).
--
-- Usage:
--   eui single/04_st_stdlib_realworld.ex [--quick|--default|--heavy] [--scale N] [--runs N] [--csv]
--

include std/map.e
include std/regex.e as re
include std/sort.e
include bench_common.e
include workloads.e

function task_regex(integer lines_count)
	re:regex pat = re:new("([A-Z]+)\\s+id=([0-9]+)\\s+lat=([0-9]+\\.[0-9]+)\\s+path=(/[a-z0-9_/]+)")
	sequence sample_lines = {
		"INFO id=10492 lat=12.45 path=/api/v2/orders",
		"WARN id=20811 lat=184.20 path=/api/v2/payments/retry",
		"ERROR id=30999 lat=512.05 path=/auth/token/refresh",
		"INFO id=41200 lat=3.14 path=/health/ready"
	}
	atom chk = 0
	for i = 1 to lines_count do
		sequence line = sample_lines[remainder(i - 1, 4) + 1]
		object m = re:find(pat, line)
		if sequence(m) then
			-- Sum match start/end indices
			chk = remainder(chk + m[1][1] + m[1][2] + length(m), 1000000007)
		end if
	end for
	return chk
end function

function task_map_ops(integer n_keys)
	map m = map:new(n_keys)
	atom chk = 0
	for i = 1 to n_keys do
		sequence k = sprintf("key_%06d", {i})
		map:put(m, k, i * 3 + 1)
	end for
	for i = 1 to n_keys do
		sequence k = sprintf("key_%06d", {i})
		integer v = map:get(m, k, 0)
		chk = remainder(chk + v, 1000000007)
	end for
	for i = 1 to n_keys by 2 do
		sequence k = sprintf("key_%06d", {i})
		map:remove(m, k)
	end for
	chk = remainder(chk + map:size(m), 1000000007)
	return chk
end function

function task_sort_records(integer n_items)
	sequence items = repeat(0, n_items)
	integer s = 1234567
	for i = 1 to n_items do
		s = lcg_next(s)
		integer key = remainder(s, 1000000)
		items[i] = {key, sprintf("rec_%06d", {key}), i}
	end for
	sequence sorted = sort(items)
	atom chk = sorted[1][1] + sorted[floor(n_items / 2)][1] + sorted[$][1]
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

	bench_header("ST-04: Real-World Standard Library (regex, map, sort)", cfg)

	integer n_re = bench_scaled_int(40000, scale, 4000)
	sequence r1 = run_bench_loop(routine_id("task_regex"), {n_re}, warmup, runs)
	bench_report_single("st_04_stdlib", "pcre_regex_find_captures", r1[1], n_re, "matches/s", r1[2], emit_csv)

	integer n_map = bench_scaled_int(15000, scale, 2000)
	sequence r2 = run_bench_loop(routine_id("task_map_ops"), {n_map}, warmup, runs)
	bench_report_single("st_04_stdlib", "std_map_put_get_remove", r2[1], n_map * 2.5, "ops/s", r2[2], emit_csv)

	integer n_sort = bench_scaled_int(20000, scale, 2500)
	sequence r3 = run_bench_loop(routine_id("task_sort_records"), {n_sort}, warmup, runs)
	bench_report_single("st_04_stdlib", "std_sort_records", r3[1], n_sort, "items/s", r3[2], emit_csv)

	printf(1, "\n")
end procedure

main()
