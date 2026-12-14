include std/unittest.e
include std/dll.e
include std/machine.e
include std/thread.e

-- Cross-platform C standard library (libc on Linux, msvcrt on Windows)
atom c_lib = 0
ifdef WINDOWS then
	c_lib = open_dll("msvcrt.dll")
elsedef
	c_lib = open_dll("libc.so.6")
	if c_lib = 0 then
		c_lib = open_dll("")
	end if
end ifdef

integer fn_abs   = define_c_func(c_lib, "+abs", {C_INT}, C_INT)
integer fn_qsort = define_c_func(c_lib, "+qsort", {C_POINTER, C_SIZE_T, C_SIZE_T, C_POINTER}, C_INT)

-- Callback for qsort (ascending 32-bit signed int comparator)
function cmp_int32_asc(atom pa, atom pb)
	integer a = peek4s(pa)
	integer b = peek4s(pb)
	if a < b then return -1 end if
	if a > b then return  1 end if
	return 0
end function

-- Callback for qsort (descending 32-bit signed int comparator)
function cmp_int32_desc(atom pa, atom pb)
	integer a = peek4s(pa)
	integer b = peek4s(pb)
	if a > b then return -1 end if
	if a < b then return  1 end if
	return 0
end function

-- Callback created on MAIN thread and shared across workers (ADR-009: symtab_index resolution!)
atom main_cb_asc = call_back({'+', routine_id("cmp_int32_asc")})

function ffi_worker(integer id, integer use_local_cb)
	-- 1. Concurrent c_func calls to shared define_c_func handle (no GIL)
	integer abs_ok = 1
	for i = 1 to 200 do
		integer v = -(id * 1000 + i)
		if c_func(fn_abs, {v}) != -v then
			abs_ok = 0
			exit
		end if
	end for

	-- 2. Concurrent define_c_func from inside a worker thread (tests chunked c_routine[])
	integer local_abs = define_c_func(c_lib, "+abs", {C_INT}, C_INT)
	integer local_abs_ok = (local_abs >= 0 and c_func(local_abs, {-777}) = 777)

	-- 3. Concurrent synchronous C callback via qsort()
	atom cb_ptr
	if use_local_cb then
		-- Callback created INSIDE the worker thread!
		cb_ptr = call_back({'+', routine_id("cmp_int32_desc")})
	else
		-- Callback created on MAIN thread!
		cb_ptr = main_cb_asc
	end if

	integer n = 32
	atom buf = allocate(n * 4)
	for i = 0 to n - 1 do
		-- Pseudo-shuffled values deterministic per worker
		integer val = remainder((i * 17 + id * 5), n) + 1
		poke4(buf + i * 4, val)
	end for

	object ignored = c_func(fn_qsort, {buf, n, 4, cb_ptr})
	if atom(ignored) then end if

	sequence sorted = {}
	for i = 0 to n - 1 do
		sorted = append(sorted, peek4s(buf + i * 4))
	end for
	free(buf)

	integer order_ok = 1
	for i = 2 to n do
		if use_local_cb then
			if sorted[i] > sorted[i - 1] then order_ok = 0 exit end if
		else
			if sorted[i] < sorted[i - 1] then order_ok = 0 exit end if
		end if
	end for

	return {abs_ok, local_abs_ok, order_ok}
end function

test_true("opened C runtime library", c_lib != 0)
test_true("defined abs()", fn_abs >= 0)
test_true("defined qsort()", fn_qsort >= 0)

-- Launch 6 concurrent FFI workers: 3 using main's callback + 3 creating callbacks inside workers
sequence tids = {}
for w = 1 to 6 do
	integer use_local = (w > 3)
	tids = append(tids, thread_create(routine_id("ffi_worker"), {w, use_local}, 1))
end for

for w = 1 to 6 do
	sequence r = thread_join(tids[w])
	test_equal(sprintf("ffi_worker %d JOIN_OK", {w}), JOIN_OK, r[1])
	test_equal(sprintf("ffi_worker %d abs + define_c_func + qsort callback OK", {w}),
		{1, 1, 1}, r[2])
end for

test_report()
