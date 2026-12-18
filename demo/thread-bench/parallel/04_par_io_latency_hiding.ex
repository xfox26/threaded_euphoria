--****
-- Parallel Benchmark 04: Concurrent File I/O, Hashing & `chan_select()` Fan-In
--
-- Purpose:
--   Compare single-threaded sequential file I/O + line processing against:
--     * Mode A: Reusable thread pool (`pool_create(N)`) reading and hashing files
--     * Mode B: Dedicated worker threads pushing results to per-worker channels
--               multiplexed by the main thread via `chan_select()` fan-in
--
--   Creates temporary synthetic data files in the OS temp directory and removes
--   all temporary files automatically upon completion.
--
-- Usage:
--   eui parallel/04_par_io_latency_hiding.ex [--quick|--default|--heavy] [--workers N] [--csv]
--

include std/filesys.e
include std/io.e
include std/thread.e
include bench_common.e

function get_temp_dir()
	ifdef WINDOWS then
		object t = getenv("TEMP")
		if sequence(t) and length(t) > 0 then
			return t
		end if
		return "."
	elsedef
		return "/tmp"
	end ifdef
end function

function make_temp_paths(integer num_files)
	sequence base_dir = get_temp_dir()
	sequence sep = "/"
	ifdef WINDOWS then
		sep = "\\"
	end ifdef
	sequence paths = repeat("", num_files)
	for i = 1 to num_files do
		paths[i] = sprintf("%s%seubench_io_%03d.dat", {base_dir, sep, i})
	end for
	return paths
end function

procedure generate_temp_files(sequence paths, integer lines_per_file)
	for f = 1 to length(paths) do
		integer fn = open(paths[f], "w")
		if fn = -1 then
			printf(2, "ERROR: Failed to create temp file: %s\n", {paths[f]})
			abort(1)
		end if
		for l = 1 to lines_per_file do
			printf(fn, "file=%03d line=%05d payload=0123456789abcdef value=%d\n",
				{f, l, remainder(f * 131 + l * 17, 10000)})
		end for
		close(fn)
	end for
end procedure

procedure cleanup_temp_files(sequence paths)
	for f = 1 to length(paths) do
		integer ig = delete_file(paths[f])
		if ig then end if
	end for
end procedure

-- Read a file completely and compute a deterministic byte+line hash
function process_one_file(sequence path)
	integer fn = open(path, "r")
	if fn = -1 then
		return -1
	end if
	atom chk = 0
	integer lines = 0
	while 1 do
		object line = gets(fn)
		if atom(line) then
			exit
		end if
		lines += 1
		atom h = length(line)
		for i = 1 to length(line) do
			h = remainder(h * 31 + line[i], 1000000007)
		end for
		chk = remainder(chk + h, 1000000007)
	end while
	close(fn)
	return remainder(chk + lines * 17, 1000000007)
end function

procedure fanin_worker(sequence paths, integer start_i, integer end_i, atom out_ch)
	for i = start_i to end_i do
		atom h = process_one_file(paths[i])
		integer st = chan_send(out_ch, h)
		if st = CHAN_CLOSED then exit end if
	end for
	chan_close(out_ch)
end procedure

procedure main()
	sequence cfg = bench_parse_args()
	atom scale = cfg[CFG_SCALE]
	integer runs = cfg[CFG_RUNS]
	integer warmup = cfg[CFG_WARMUP]
	integer emit_csv = cfg[CFG_CSV]
	integer cpus = thread_cpu_count()
	integer target_w = cfg[CFG_WORKERS]
	if target_w <= 0 then
		target_w = cpus
	end if

	integer num_files = 32
	integer lines_per_file = bench_scaled_int(1500, scale, 250)

	bench_header(sprintf("PAR-04: Concurrent File I/O & chan_select() Fan-In (%d files x %d lines, W=%d)",
		{num_files, lines_per_file, target_w}), cfg)

	sequence paths = make_temp_paths(num_files)
	generate_temp_files(paths, lines_per_file)

	-- 1T sequential baseline
	if warmup > 0 then
		for f = 1 to num_files do
			atom ig = process_one_file(paths[f])
			if ig then end if
		end for
	end if
	sequence s1 = repeat(0.0, runs)
	atom chk_1t = 0
	for r = 1 to runs do
		atom t0 = bench_now()
		atom acc = 0
		for f = 1 to num_files do
			acc = remainder(acc + process_one_file(paths[f]), 1000000007)
		end for
		s1[r] = bench_now() - t0
		chk_1t = acc
	end for
	sequence st1 = bench_stats(s1)
	atom base_med = st1[STAT_MEDIAN]
	bench_report_parallel("par_04_io", "file_io_hash_1t_seq", "seq", 1, s1, base_med, chk_1t, chk_1t, emit_csv)

	-- Mode A: Thread pool parallel read + hash
	integer proc_rid = routine_id("process_one_file")
	sequence pool = pool_create(target_w, num_files + target_w)
	sequence sp = repeat(0.0, runs)
	atom chk_p = 0
	for r = 1 to runs do
		atom t0 = bench_now()
		sequence out = pool_map(pool, proc_rid, paths)
		atom acc = 0
		for f = 1 to length(out) do
			acc = remainder(acc + out[f], 1000000007)
		end for
		sp[r] = bench_now() - t0
		chk_p = acc
	end for
	pool_shutdown(pool)
	bench_report_parallel("par_04_io", "file_io_hash_pool", "pool", target_w, sp, base_med, chk_p, chk_1t, emit_csv)

	-- Mode B: Per-worker channels + chan_select() fan-in collector
	integer fan_w = target_w
	if fan_w > 8 then fan_w = 8 end if
	integer fan_rid = routine_id("fanin_worker")
	sequence sf = repeat(0.0, runs)
	atom chk_f = 0
	for r = 1 to runs do
		atom t0 = bench_now()
		sequence chs = repeat(0, fan_w)
		sequence tids = repeat(0, fan_w)
		for w = 1 to fan_w do
			chs[w] = chan_create(8)
			integer f1 = floor(((w - 1) * num_files) / fan_w) + 1
			integer f2 = floor((w * num_files) / fan_w)
			tids[w] = thread_create(fan_rid, {paths, f1, f2, chs[w]}, 1)
		end for

		sequence active = chs
		atom acc = 0
		while length(active) > 0 do
			sequence sel = chan_select(active, -1)
			if sel[1] = SELECT_RECV then
				acc = remainder(acc + sel[3], 1000000007)
			elsif sel[1] = SELECT_CLOSED then
				integer idx = sel[2]
				active = active[1..idx - 1] & active[idx + 1..$]
			end if
		end while

		for w = 1 to fan_w do
			sequence jr = thread_join(tids[w])
			if length(jr) then end if
			chan_destroy(chs[w])
		end for
		sf[r] = bench_now() - t0
		chk_f = acc
	end for
	bench_report_parallel("par_04_io", "file_io_hash_chan_select", "select",
		fan_w, sf, base_med, chk_f, chk_1t, emit_csv)

	cleanup_temp_files(paths)
	printf(1, "\n")
end procedure

main()
