include std/unittest.e
include std/dll.e
include std/machine.e
include std/thread.e

-- Shared handles initialized in main BEFORE registering call_back()
-- Foreign OS threads must automatically receive this snapshot and attach cleanly!
atom g_counter_sv = shared_create(0)

function foreign_thread_cb(atom arg)
	-- Verify we can call std/thread.e primitives & allocate Euphoria objects safely
	atom my_tid = thread_self()
	object new_val = shared_add(g_counter_sv, arg)
	integer sent = thread_send(0, {my_tid, arg, new_val})
	if sent != 1 then
		return 0
	end if
	return arg * 3
end function

procedure test_foreign_os_thread_callback()
	atom cb_addr = call_back(routine_id("foreign_thread_cb"))
	test_true("callback address valid", cb_addr != 0)

	ifdef WINDOWS then
		atom k32 = open_dll("kernel32.dll")
		test_true("opened kernel32.dll", k32 != 0)
		integer c_create_thread = define_c_func(k32, "CreateThread",
			{C_POINTER, C_SIZE_T, C_POINTER, C_POINTER, C_UINT, C_POINTER}, C_POINTER)
		integer c_wait_single = define_c_func(k32, "WaitForSingleObject",
			{C_POINTER, C_UINT}, C_UINT)
		integer c_get_exit_code = define_c_func(k32, "GetExitCodeThread",
			{C_POINTER, C_POINTER}, C_INT)
		integer c_close_handle = define_c_func(k32, "CloseHandle",
			{C_POINTER}, C_INT)

		sequence handles = repeat(0, 4)
		for i = 1 to 4 do
			handles[i] = c_func(c_create_thread, {0, 0, cb_addr, i * 10, 0, 0})
			test_true(sprintf("CreateThread #%d succeeded", {i}), handles[i] != 0)
		end for

		atom code_buf = allocate(8)
		integer exit_sum = 0
		for i = 1 to 4 do
			atom wr = c_func(c_wait_single, {handles[i], #FFFFFFFF})
			test_equal(sprintf("WaitForSingleObject #%d", {i}), 0, wr)
			poke4(code_buf, 0)
			integer ok = c_func(c_get_exit_code, {handles[i], code_buf})
			test_true(sprintf("GetExitCodeThread #%d ok", {i}), ok != 0)
			exit_sum += peek4u(code_buf)
			integer closed = c_func(c_close_handle, {handles[i]})
			if closed then end if
		end for
		free(code_buf)

		-- Return values: 30 + 60 + 90 + 120 = 300
		test_equal("foreign Win32 threads returned exact sum 300", 300, exit_sum)
	elsedef
		-- Linux/POSIX: resolve pthread_create via RTLD_DEFAULT (0) first so
		-- runtime interceptors (such as ThreadSanitizer) track the spawned thread,
		-- falling back to libc.so.6 / libpthread.so.0 if needed.
		integer c_pthread_create = define_c_func(0, "pthread_create",
			{C_POINTER, C_POINTER, C_POINTER, C_POINTER}, C_INT)
		integer c_pthread_join = define_c_func(0, "pthread_join",
			{C_POINTER, C_POINTER}, C_INT)
		if c_pthread_create = -1 or c_pthread_join = -1 then
			atom libp = open_dll("libc.so.6")
			if libp = 0 then
				libp = open_dll("libpthread.so.0")
			end if
			test_true("opened libc/libpthread", libp != 0)
			c_pthread_create = define_c_func(libp, "pthread_create",
				{C_POINTER, C_POINTER, C_POINTER, C_POINTER}, C_INT)
			c_pthread_join = define_c_func(libp, "pthread_join",
				{C_POINTER, C_POINTER}, C_INT)
		end if
		test_true("resolved pthread_create", c_pthread_create >= 0)
		test_true("resolved pthread_join", c_pthread_join >= 0)

		sequence th_bufs = repeat(0, 4)
		for i = 1 to 4 do
			th_bufs[i] = allocate(16)
			integer rc = c_func(c_pthread_create, {th_bufs[i], 0, cb_addr, i * 10})
			test_equal(sprintf("pthread_create #%d succeeded", {i}), 0, rc)
		end for

		atom retval_buf = allocate(16)
		integer ret_sum = 0
		for i = 1 to 4 do
			atom pth = peek_pointer(th_bufs[i])
			integer rc = c_func(c_pthread_join, {pth, retval_buf})
			test_equal(sprintf("pthread_join #%d succeeded", {i}), 0, rc)
			ret_sum += peek_pointer(retval_buf)
			free(th_bufs[i])
		end for
		free(retval_buf)

		-- Return values: 30 + 60 + 90 + 120 = 300
		test_equal("foreign pthreads returned exact sum 300", 300, ret_sum)
	end ifdef

	-- Verify shared_add accumulated 10 + 20 + 30 + 40 = 100
	test_equal("shared_add from 4 foreign C threads = 100", 100, shared_get(g_counter_sv))

	-- Verify all 4 foreign threads delivered messages to main's mailbox with distinct tid > 0
	integer arg_sum = 0
	for i = 1 to 4 do
		sequence msg = thread_recv()
		test_true("foreign callback tid > 0", msg[1] > 0)
		arg_sum += msg[2]
	end for
	test_equal("all 4 foreign mailbox messages received", 100, arg_sum)

	shared_destroy(g_counter_sv)
end procedure

test_foreign_os_thread_callback()

test_report()
