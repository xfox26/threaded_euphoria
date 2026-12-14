--****
-- Demo 07: Hybrid M:N Cooperative `task_*` + Concurrent C FFI & Foreign-Thread Callbacks
-- Level: 7 (Advanced)
--
-- Concepts covered:
--   * Hybrid M:N concurrency: multiple OS threads each running their own independent
--     cooperative Euphoria `task_*` scheduler (Linux ucontext fibers / Win32 Fibers / eui VM)
--   * Concurrent C FFI calls (`open_dll`, `define_c_func`) and synchronous C callbacks
--     (`qsort` invoking an Euphoria `call_back` concurrently from multiple worker threads)
--   * Automatic foreign OS-thread attach: a raw OS thread spawned directly by C
--     (`pthread_create` on Linux / `CreateThread` on Windows) invoking an Euphoria callback!
--
-- Run:
--   eui demo/threads/07_hybrid_tasks_and_ffi.ex
--

include std/dll.e
include std/machine.e
include std/thread.e

-- =========================================================================
-- Part A: Hybrid M:N — OS threads each running cooperative task_* fibers
-- =========================================================================
integer g_coop_total = 0

procedure coop_subtask(integer tag, integer steps)
	for s = 1 to steps do
		g_coop_total += tag
		task_yield()
	end for
end procedure

function hybrid_os_worker(integer worker_id)
	g_coop_total = 0
	integer rid = routine_id("coop_subtask")

	atom tk1 = task_create(rid, {worker_id,     5})
	atom tk2 = task_create(rid, {worker_id * 2, 5})
	task_schedule(tk1, 1)
	task_schedule(tk2, 1)

	while task_status(tk1) = 1 or task_status(tk2) = 1 do
		task_yield()
	end while
	-- Expected: (worker_id + worker_id*2) * 5 = worker_id * 15
	return g_coop_total
end function

procedure demo_hybrid_tasks()
	printf(1, "Part A: Hybrid M:N (4 OS threads x 2 cooperative tasks each)\n")
	sequence tids = repeat(0, 4)
	integer rid = routine_id("hybrid_os_worker")
	for i = 1 to 4 do
		tids[i] = thread_create(rid, {i}, 1)
	end for

	integer sum = 0
	for i = 1 to 4 do
		sequence jr = thread_join(tids[i])
		printf(1, "  [OS worker #%d] cooperative subtotal = %d (expected %d)\n",
			{i, jr[2], i * 15})
		sum += jr[2]
	end for
	printf(1, "  Combined hybrid total = %d (expected 150)\n\n", {sum})
end procedure

-- =========================================================================
-- Part B: Concurrent C qsort() callbacks from multiple Euphoria workers
-- =========================================================================
function cmp_int32_asc(atom pa, atom pb)
	integer a = peek4s(pa)
	integer b = peek4s(pb)
	if a < b then return -1 end if
	if a > b then return  1 end if
	return 0
end function

function ffi_qsort_worker(integer worker_id, integer c_qsort, atom cmp_cb)
	integer count = 8
	atom buf = allocate(count * 4)
	for i = 0 to count - 1 do
		poke4(buf + i * 4, (count - i) * 10 + worker_id)
	end for

	c_proc(c_qsort, {buf, count, 4, cmp_cb})

	sequence sorted = repeat(0, count)
	for i = 0 to count - 1 do
		sorted[i + 1] = peek4s(buf + i * 4)
	end for
	free(buf)
	return sorted
end function

procedure demo_concurrent_ffi()
	printf(1, "Part B: Concurrent C qsort() with Euphoria call_back across 4 workers\n")

	atom libc = 0
	ifdef WINDOWS then
		libc = open_dll("msvcrt.dll")
	elsedef
		libc = open_dll("libc.so.6")
	end ifdef

	integer c_qsort = define_c_proc(libc, "+qsort", {C_POINTER, C_SIZE_T, C_SIZE_T, C_POINTER})
	atom cmp_cb = call_back({'+', routine_id("cmp_int32_asc")})

	sequence tids = repeat(0, 4)
	integer wrid = routine_id("ffi_qsort_worker")
	for w = 1 to 4 do
		tids[w] = thread_create(wrid, {w, c_qsort, cmp_cb}, 1)
	end for

	for w = 1 to 4 do
		sequence jr = thread_join(tids[w])
		sequence arr = jr[2]
		printf(1, "  [FFI worker #%d] qsort result: {%d, %d, ..., %d}\n",
			{w, arr[1], arr[2], arr[$]})
	end for
	printf(1, "\n")
end procedure

-- =========================================================================
-- Part C: Foreign OS-thread callback auto-attach (C thread -> Euphoria CB)
-- =========================================================================
atom g_foreign_sv = shared_create(0)

function foreign_c_entry(atom arg)
	object updated = shared_add(g_foreign_sv, arg)
	integer sent = thread_send(0, {thread_self(), arg, updated})
	if sent then end if
	return arg * 2
end function

procedure demo_foreign_auto_attach()
	printf(1, "Part C: Foreign OS thread auto-attach (C thread invoking Euphoria callback)\n")

	atom cb = call_back(routine_id("foreign_c_entry"))
	atom ret_val = 0

	ifdef WINDOWS then
		atom k32 = open_dll("kernel32.dll")
		integer c_create = define_c_func(k32, "CreateThread",
			{C_POINTER, C_SIZE_T, C_POINTER, C_POINTER, C_UINT, C_POINTER}, C_POINTER)
		integer c_wait   = define_c_func(k32, "WaitForSingleObject", {C_POINTER, C_UINT}, C_UINT)
		integer c_code   = define_c_func(k32, "GetExitCodeThread", {C_POINTER, C_POINTER}, C_INT)
		integer c_close  = define_c_func(k32, "CloseHandle", {C_POINTER}, C_INT)

		atom h = c_func(c_create, {0, 0, cb, 21, 0, 0})
		atom wr = c_func(c_wait, {h, #FFFFFFFF})
		atom out_buf = allocate(8)
		integer ok = c_func(c_code, {h, out_buf})
		ret_val = peek4u(out_buf)
		free(out_buf)
		integer cl = c_func(c_close, {h})
		if wr or ok or cl then end if
	elsedef
		integer c_create = define_c_func(0, "pthread_create",
			{C_POINTER, C_POINTER, C_POINTER, C_POINTER}, C_INT)
		integer c_join   = define_c_func(0, "pthread_join", {C_POINTER, C_POINTER}, C_INT)
		if c_create = -1 or c_join = -1 then
			atom libp = open_dll("libc.so.6")
			c_create = define_c_func(libp, "pthread_create",
				{C_POINTER, C_POINTER, C_POINTER, C_POINTER}, C_INT)
			c_join   = define_c_func(libp, "pthread_join", {C_POINTER, C_POINTER}, C_INT)
		end if

		atom th_buf = allocate(16)
		atom rv_buf = allocate(16)
		integer rc1 = c_func(c_create, {th_buf, 0, cb, 21})
		integer rc2 = c_func(c_join, {peek_pointer(th_buf), rv_buf})
		ret_val = peek_pointer(rv_buf)
		free(th_buf)
		free(rv_buf)
		if rc1 or rc2 then end if
	end ifdef

	sequence mb = thread_recv()
	printf(1, "  Foreign OS thread auto-attached with tid=%d, sent arg=%d -> shared=%d, return=%d\n",
		{mb[1], mb[2], shared_get(g_foreign_sv), ret_val})

	shared_destroy(g_foreign_sv)
end procedure

procedure main()
	printf(1, "=== Demo 07: Hybrid M:N Tasks & Concurrent C FFI / Foreign Auto-Attach ===\n\n")
	demo_hybrid_tasks()
	demo_concurrent_ffi()
	demo_foreign_auto_attach()
	printf(1, "\nDemo 07 completed successfully.\n")
end procedure

main()
