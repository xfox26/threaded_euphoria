--****
-- Shared Benchmark Utilities (Portable across Euphoria 4.1 / 4.2 Single-Thread & Threaded)
--
-- Features:
--   * High-resolution monotonic wall-clock timer (`bench_now()`):
--       - Linux/Unix: `clock_gettime(CLOCK_MONOTONIC)` via `std/dll.e`
--       - Windows:    `QueryPerformanceCounter` via `kernel32.dll`
--       - Fallback:   built-in `time()`
--     Safe to call from worker threads (uses stack/local 16-byte buffer per call).
--   * Uniform CLI argument parsing:
--       --quick        (scale = 0.25, runs = 1)
--       --default      (scale = 1.0,  runs = 3)
--       --heavy        (scale = 4.0,  runs = 3)
--       --scale <num>  (positive scale multiplier)
--       --runs <int>   (number of timed runs, default 3)
--       --warmup <int> (number of untimed warmup runs, default 1)
--       --workers <n>  (explicit worker count override, 0 = auto)
--       --sweep        (enable multi-point scaling sweep where supported)
--       --csv          (emit machine-parseable BENCH_CSV lines)
--   * Statistics (min, median, mean) & formatted reporting.
--
-- IMPORTANT: Does NOT include `std/thread.e` so pure single-threaded benchmarks
-- execute identically on both upstream single-threaded Euphoria 4.2 and Threaded Euphoria.
--

namespace bench

include std/dll.e
include std/get.e
include std/machine.e
include std/sort.e

-- ---------------------------------------------------------------------------
-- High-resolution monotonic timer setup (initialized once at startup)
-- ---------------------------------------------------------------------------

integer g_timer_mode = 0 -- 0 = fallback time(), 1 = Linux clock_gettime, 2 = Win32 QPC
integer g_timer_fn   = -1
atom    g_qpc_freq   = 1.0

constant LINUX_CLOCK_MONOTONIC = 1

function peek_u64_as_atom(atom addr)
	atom lo = peek4u(addr)
	atom hi = peek4u(addr + 4)
	return hi * 4294967296.0 + lo
end function

function peek_s64_as_atom(atom addr)
	atom lo = peek4u(addr)
	atom hi = peek4s(addr + 4)
	return hi * 4294967296.0 + lo
end function

procedure init_hires_timer()
	ifdef WINDOWS then
		atom k32 = open_dll("kernel32.dll")
		if k32 != 0 then
			integer fn_freq = define_c_func(k32, "QueryPerformanceFrequency", {C_POINTER}, C_INT)
			integer fn_cnt  = define_c_func(k32, "QueryPerformanceCounter",   {C_POINTER}, C_INT)
			if fn_freq != -1 and fn_cnt != -1 then
				atom buf = allocate(8)
				if buf != 0 then
					integer ok = c_func(fn_freq, {buf})
					atom freq = peek_s64_as_atom(buf)
					free(buf)
					if ok != 0 and freq > 0 then
						g_qpc_freq   = freq
						g_timer_fn   = fn_cnt
						g_timer_mode = 2
					end if
				end if
			end if
		end if
	elsifdef LINUX or UNIX then
		atom libc = open_dll({"libc.so.6", "librt.so.1", ""})
		if libc != 0 then
			integer fn_cg = define_c_func(libc, "clock_gettime", {C_INT, C_POINTER}, C_INT)
			if fn_cg != -1 then
				atom buf = allocate(16)
				if buf != 0 then
					integer rc = c_func(fn_cg, {LINUX_CLOCK_MONOTONIC, buf})
					free(buf)
					if rc = 0 then
						g_timer_fn   = fn_cg
						g_timer_mode = 1
					end if
				end if
			end if
		end if
	end ifdef
end procedure

init_hires_timer()

public function bench_timer_name()
	if g_timer_mode = 1 then
		return "clock_gettime(CLOCK_MONOTONIC)"
	elsif g_timer_mode = 2 then
		return "QueryPerformanceCounter"
	end if
	return "builtin time()"
end function

-- Return monotonic wall-clock timestamp in seconds (thread-safe).
public function bench_now()
	if g_timer_mode = 1 then
		atom buf = allocate(16)
		if buf != 0 then
			integer rc = c_func(g_timer_fn, {LINUX_CLOCK_MONOTONIC, buf})
			atom sec = 0
			atom nsec = 0
			ifdef BITS64 then
				sec  = peek_s64_as_atom(buf)
				nsec = peek_s64_as_atom(buf + 8)
			elsedef
				sec  = peek4s(buf)
				nsec = peek4s(buf + 4)
			end ifdef
			free(buf)
			if rc = 0 then
				return sec + nsec * 1e-9
			end if
		end if
	elsif g_timer_mode = 2 then
		atom buf = allocate(8)
		if buf != 0 then
			integer ok = c_func(g_timer_fn, {buf})
			atom cnt = peek_s64_as_atom(buf)
			free(buf)
			if ok != 0 then
				return cnt / g_qpc_freq
			end if
		end if
	end if
	return time()
end function

-- ---------------------------------------------------------------------------
-- Uniform CLI Configuration
-- ---------------------------------------------------------------------------

public constant
	CFG_SCALE   = 1,
	CFG_RUNS    = 2,
	CFG_WARMUP  = 3,
	CFG_WORKERS = 4,
	CFG_SWEEP   = 5,
	CFG_CSV     = 6

function parse_num(sequence s, atom default_val)
	sequence r = value(s)
	if r[1] = GET_SUCCESS and atom(r[2]) then
		return r[2]
	end if
	return default_val
end function

public function bench_parse_args()
	sequence args = command_line()
	atom scale = 1.0
	integer runs = 3
	integer warmup = 1
	integer workers = 0
	integer sweep = 0
	integer csv = 0

	integer i = 3
	while i <= length(args) do
		sequence a = args[i]
		if equal(a, "--quick") then
			scale = 0.25
			runs = 1
			warmup = 0
		elsif equal(a, "--default") then
			scale = 1.0
			runs = 3
			warmup = 1
		elsif equal(a, "--heavy") then
			scale = 4.0
			runs = 3
			warmup = 1
		elsif equal(a, "--sweep") then
			sweep = 1
		elsif equal(a, "--csv") then
			csv = 1
		elsif equal(a, "--scale") and i < length(args) then
			i += 1
			atom v = parse_num(args[i], scale)
			if v > 0 then scale = v end if
		elsif equal(a, "--runs") and i < length(args) then
			i += 1
			atom v = parse_num(args[i], runs)
			if v >= 1 then runs = floor(v) end if
		elsif equal(a, "--warmup") and i < length(args) then
			i += 1
			atom v = parse_num(args[i], warmup)
			if v >= 0 then warmup = floor(v) end if
		elsif equal(a, "--workers") and i < length(args) then
			i += 1
			atom v = parse_num(args[i], workers)
			if v >= 1 then workers = floor(v) end if
		end if
		i += 1
	end while

	return {scale, runs, warmup, workers, sweep, csv}
end function

public function bench_scaled_int(atom base_val, atom scale, integer min_val = 1)
	integer v = floor(base_val * scale + 0.5)
	if v < min_val then
		return min_val
	end if
	return v
end function

-- ---------------------------------------------------------------------------
-- Statistics & Formatted Output
-- ---------------------------------------------------------------------------

public constant
	STAT_MIN    = 1,
	STAT_MEDIAN = 2,
	STAT_MEAN   = 3,
	STAT_MAX    = 4

public function bench_stats(sequence samples)
	integer n = length(samples)
	if n = 0 then
		return {0, 0, 0, 0}
	end if
	sequence s = sort(samples)
	atom total = 0
	for i = 1 to n do
		total += s[i]
	end for
	atom med
	if remainder(n, 2) = 1 then
		med = s[floor(n / 2) + 1]
	else
		med = (s[n / 2] + s[n / 2 + 1]) / 2.0
	end if
	return {s[1], med, total / n, s[n]}
end function

public function bench_iff(integer cond, object a, object b)
	if cond then
		return a
	end if
	return b
end function

public function bench_platform_name()
	ifdef WINDOWS then
		ifdef BITS64 then
			return "Windows-x64"
		elsedef
			return "Windows-x86"
		end ifdef
	elsifdef LINUX then
		ifdef BITS64 then
			return "Linux-x64"
		elsedef
			return "Linux-x86"
		end ifdef
	elsedef
		return "Unix"
	end ifdef
end function

public procedure bench_header(sequence title, sequence cfg)
	printf(1, "========================================================================\n")
	printf(1, "  %s\n", {title})
	printf(1, "========================================================================\n")
	printf(1, "Platform : %s | Timer: %s\n", {bench_platform_name(), bench_timer_name()})
	printf(1, "Config   : scale=%.2f | runs=%d | warmup=%d\n\n",
		{cfg[CFG_SCALE], cfg[CFG_RUNS], cfg[CFG_WARMUP]})
end procedure

public procedure bench_emit_csv(sequence suite, sequence name, sequence mode,
	integer workers, sequence st, atom metric_val, sequence metric_unit, atom checksum)
	printf(1, "BENCH_CSV|%s|%s|%s|%d|%.6f|%.6f|%.6f|%.2f|%s|%.0f\n",
		{suite, name, mode, workers, st[STAT_MEDIAN], st[STAT_MIN], st[STAT_MEAN],
		 metric_val, metric_unit, checksum})
end procedure

public procedure bench_report_single(sequence suite, sequence name, sequence samples,
	atom ops_count, sequence ops_unit, atom checksum, integer emit_csv)
	sequence st = bench_stats(samples)
	atom med = st[STAT_MEDIAN]
	if med <= 1e-9 then med = 1e-9 end if
	atom rate = ops_count / med
	printf(1, "  %-34s | med=%8.4fs  min=%8.4fs  | %11.1f %s | chk=%.0f\n",
		{name, st[STAT_MEDIAN], st[STAT_MIN], rate, ops_unit, checksum})
	if emit_csv then
		bench_emit_csv(suite, name, "single", 1, st, rate, ops_unit, checksum)
	end if
end procedure

public procedure bench_report_parallel(sequence suite, sequence name, sequence mode,
	integer workers, sequence samples, atom baseline_med, atom checksum,
	atom expected_checksum, integer emit_csv, atom rel_tol = 0.0)
	sequence st = bench_stats(samples)
	atom med = st[STAT_MEDIAN]
	if med <= 1e-9 then med = 1e-9 end if
	atom speedup = baseline_med / med
	atom eff = (speedup / workers) * 100.0
	atom diff = checksum - expected_checksum
	if diff < 0 then diff = -diff end if
	atom limit = expected_checksum * rel_tol
	if limit < 0 then limit = -limit end if
	integer ok = (checksum = expected_checksum) or (rel_tol > 0 and diff <= limit)
	sequence chk_tag = "OK"
	if checksum != expected_checksum and ok then
		chk_tag = "OK~FP"
	elsif not ok then
		chk_tag = sprintf("MISMATCH(%.0f!=%.0f)", {checksum, expected_checksum})
	end if
	printf(1, "  %-28s | W=%3d | med=%8.4fs  min=%8.4fs | %5.2fx (%5.1f%% eff) | [%s]\n",
		{name, workers, st[STAT_MEDIAN], st[STAT_MIN], speedup, eff, chk_tag})
	if emit_csv then
		bench_emit_csv(suite, name, mode, workers, st, speedup, "x", checksum)
	end if
	if not ok then
		printf(2, "ERROR: Checksum mismatch in %s (%s): got %.0f, expected %.0f\n",
			{name, mode, checksum, expected_checksum})
		abort(1)
	end if
end procedure
