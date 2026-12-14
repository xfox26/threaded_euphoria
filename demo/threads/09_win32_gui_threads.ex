--****
-- Demo 09: Win32 Native GUI + Parallel Background Workers (`user32.dll` / `std/dll.e`)
-- Level: 9 (GUI Integration — Windows x64 & Windows x86, Zero External Dependencies)
--
-- Concepts covered:
--   * Golden Rule of GUI + Threads: ONLY the main UI thread touches Win32 HWNDs;
--     background OS worker threads never call `user32.dll` directly.
--   * Workers report live progress (`{worker_id, pct, detail}`) over a buffered channel
--     (`chan_send`) and check a shared cancellation flag (`shared_get`).
--   * The Win32 UI thread polls non-blockingly (`chan_try_recv`) on a 50ms `SetTimer`
--     tick and updates labels, progress bars, and the event log smoothly.
--   * A "Ping UI" button proves the window stays 100% responsive while 4 workers
--     execute CPU-bound work in parallel.
--   * Graceful shutdown on `WM_DESTROY` signals cancellation and joins all workers.
--
-- Usage (Windows):
--   eui.exe demo\threads\09_win32_gui_threads.ex
--   eui.exe -batch demo\threads\09_win32_gui_threads.ex --autotest
--
-- Cross-compile to a standalone Windows GUI binary (from Linux):
--   euc -plat WINDOWS -arch X86_64 -c source/build-windows-x64/eu.cfg -i include ^
--       demo/threads/09_win32_gui_threads.ex
--

include std/dll.e
include std/machine.e
include std/thread.e

ifdef not WINDOWS then
	printf(1, "Demo 09 (Win32 Native GUI + Threads) requires Windows (Windows x64 or Windows x86).\n")
	printf(1, "Run it on Windows with:\n")
	printf(1, "  eui.exe demo\\threads\\09_win32_gui_threads.ex\n")
	abort(0)
end ifdef

-- =========================================================================
-- 1. Win32 Constants & Dynamic DLL Imports (64-bit & 32-bit clean)
-- =========================================================================
constant
	CS_HREDRAW          = #0002,
	CS_VREDRAW          = #0001,
	WS_OVERLAPPEDWINDOW = #00CF0000,
	WS_VISIBLE          = #10000000,
	WS_CHILD            = #40000000,
	WS_BORDER           = #00800000,
	WS_VSCROLL          = #00200000,
	BS_PUSHBUTTON       = #00000000,
	LBS_NOINTEGRALHEIGHT = #00000100,
	SW_SHOW             = 5,
	COLOR_BTNFACE       = 15,
	IDC_ARROW           = 32512,
	DEFAULT_GUI_FONT    = 17,

	WM_CREATE           = #0001,
	WM_DESTROY          = #0002,
	WM_SETFONT          = #0030,
	WM_COMMAND          = #0111,
	WM_TIMER            = #0113,

	LB_ADDSTRING        = #0180,
	LB_RESETCONTENT     = #0184,
	LB_SETTOPINDEX      = #0197,
	LB_GETCOUNT         = #018B,

	TIMER_POLL_ID       = 1,
	TIMER_POLL_MS       = 50,

	ID_BTN_START        = 101,
	ID_BTN_CANCEL       = 102,
	ID_BTN_PING         = 103,

	NUM_WORKERS         = 4

atom k32   = open_dll("kernel32.dll")
atom u32   = open_dll("user32.dll")
atom gdi32 = open_dll("gdi32.dll")

integer c_GetModuleHandleA = define_c_func(k32, "GetModuleHandleA", {C_POINTER}, C_POINTER)
integer c_GetStockObject   = define_c_func(gdi32, "GetStockObject", {C_INT}, C_POINTER)
integer c_LoadCursorA      = define_c_func(u32, "LoadCursorA", {C_POINTER, C_POINTER}, C_POINTER)
integer c_RegisterClassExA = define_c_func(u32, "RegisterClassExA", {C_POINTER}, C_USHORT)
integer c_CreateWindowExA  = define_c_func(u32, "CreateWindowExA",
	{C_UINT, C_POINTER, C_POINTER, C_UINT, C_INT, C_INT, C_INT, C_INT,
	 C_POINTER, C_POINTER, C_POINTER, C_POINTER}, C_POINTER)
integer c_ShowWindow       = define_c_func(u32, "ShowWindow", {C_POINTER, C_INT}, C_INT)
integer c_UpdateWindow     = define_c_func(u32, "UpdateWindow", {C_POINTER}, C_INT)
integer c_DestroyWindow    = define_c_func(u32, "DestroyWindow", {C_POINTER}, C_INT)
integer c_GetMessageA      = define_c_func(u32, "GetMessageA", {C_POINTER, C_POINTER, C_UINT, C_UINT}, C_INT)
integer c_TranslateMessage = define_c_func(u32, "TranslateMessage", {C_POINTER}, C_INT)
integer c_DispatchMessageA = define_c_func(u32, "DispatchMessageA", {C_POINTER}, C_POINTER)
integer c_DefWindowProcA   = define_c_func(u32, "DefWindowProcA",
	{C_POINTER, C_UINT, C_POINTER, C_POINTER}, C_POINTER)
integer c_PostQuitMessage  = define_c_proc(u32, "PostQuitMessage", {C_INT})
integer c_SendMessageA     = define_c_func(u32, "SendMessageA",
	{C_POINTER, C_UINT, C_POINTER, C_POINTER}, C_POINTER)
integer c_SetWindowTextA   = define_c_func(u32, "SetWindowTextA", {C_POINTER, C_POINTER}, C_INT)
integer c_EnableWindow     = define_c_func(u32, "EnableWindow", {C_POINTER, C_INT}, C_INT)
integer c_SetTimer         = define_c_func(u32, "SetTimer",
	{C_POINTER, C_POINTER, C_UINT, C_POINTER}, C_POINTER)
integer c_KillTimer        = define_c_func(u32, "KillTimer", {C_POINTER, C_POINTER}, C_INT)

-- =========================================================================
-- 2. Shared Concurrency State (UI <-> Background Workers)
-- =========================================================================
atom g_progress_ch = chan_create(128)
atom g_cancel_sv   = shared_create(0)
atom g_done_sv     = shared_create(0)

sequence g_worker_tids = {}
integer  g_batch_active = 0
integer  g_ping_count   = 0
integer  g_autotest     = 0
integer  g_autotest_started = 0
integer  g_autotest_ok  = 0

-- UI control handles (ONLY accessed by main thread, tid = 0!)
atom h_main       = 0
atom h_btn_start  = 0
atom h_btn_cancel = 0
atom h_btn_ping   = 0
atom h_lbl_status = 0
atom h_lbl_ping   = 0
sequence h_worker_labels = repeat(0, NUM_WORKERS)
atom h_listbox    = 0
atom h_gui_font   = 0

-- =========================================================================
-- 3. Background Worker Thread (NO Win32 calls — pure computation + channel)
-- =========================================================================
function is_prime(integer n)
	if n < 2 then return 0 end if
	if n = 2 then return 1 end if
	if remainder(n, 2) = 0 then return 0 end if
	integer d = 3
	while d * d <= n do
		if remainder(n, d) = 0 then
			return 0
		end if
		d += 2
	end while
	return 1
end function

-- Counts primes in a range while streaming progress updates back to the UI.
function prime_range_worker(integer worker_id, integer range_start, integer range_end,
                            integer fast_mode, atom prog_ch, atom cancel_sv, atom done_sv)
	integer steps = 20
	integer span = range_end - range_start + 1
	integer chunk = floor(span / steps)
	if chunk < 1 then chunk = 1 end if

	integer found = 0
	integer cancelled = 0

	for s = 1 to steps do
		if shared_get(cancel_sv) != 0 then
			cancelled = 1
			exit
		end if

		integer lo = range_start + (s - 1) * chunk
		integer hi = lo + chunk - 1
		if s = steps or hi > range_end then
			hi = range_end
		end if

		for n = lo to hi do
			if is_prime(n) then
				found += 1
			end if
		end for

		integer pct = floor((s * 100) / steps)
		integer st = chan_send(prog_ch, {worker_id, pct, found, 0})
		if st = CHAN_CLOSED then
			exit
		end if

		-- Small delay in interactive mode so progress bars animate visibly
		if fast_mode then
			thread_sleep(0.005)
		else
			thread_sleep(0.04 + 0.015 * worker_id)
		end if
	end for

	if cancelled then
		integer st = chan_send(prog_ch, {worker_id, -1, found, 1})
		if st then end if
	else
		integer st = chan_send(prog_ch, {worker_id, 100, found, 2})
		if st then end if
	end if

	object done_now = shared_add(done_sv, 1)
	if done_now then end if
	return found
end function

-- =========================================================================
-- 4. Win32 UI Helpers (Main Thread Only)
-- =========================================================================
procedure set_text(atom hwnd, sequence txt)
	atom p = allocate_string(txt)
	integer r = c_func(c_SetWindowTextA, {hwnd, p})
	free(p)
	if r then end if
end procedure

procedure append_log(sequence line)
	atom p = allocate_string(line)
	atom r = c_func(c_SendMessageA, {h_listbox, LB_ADDSTRING, 0, p})
	free(p)
	atom cnt = c_func(c_SendMessageA, {h_listbox, LB_GETCOUNT, 0, 0})
	if cnt > 6 then
		atom r2 = c_func(c_SendMessageA, {h_listbox, LB_SETTOPINDEX, cnt - 6, 0})
		if r2 then end if
	end if
	if r then end if
end procedure

function make_ascii_bar(integer pct)
	if pct < 0 then pct = 0 end if
	if pct > 100 then pct = 100 end if
	integer filled = floor(pct / 5) -- 20 chars wide
	return "[" & repeat('#', filled) & repeat('-', 20 - filled) & "]"
end function

function create_child(sequence cls, sequence text, atom style,
                      integer x, integer y, integer w, integer h, atom parent, atom id)
	atom p_cls = allocate_string(cls)
	atom p_txt = allocate_string(text)
	atom hwnd = c_func(c_CreateWindowExA,
		{0, p_cls, p_txt, WS_CHILD + WS_VISIBLE + style, x, y, w, h, parent, id, 0, 0})
	free(p_cls)
	free(p_txt)
	if hwnd != 0 and h_gui_font != 0 then
		atom r = c_func(c_SendMessageA, {hwnd, WM_SETFONT, h_gui_font, 1})
		if r then end if
	end if
	return hwnd
end function

procedure start_worker_batch()
	if g_batch_active then
		return
	end if

	-- Drain any leftover messages from a previous batch
	while 1 do
		sequence old = chan_try_recv(g_progress_ch)
		if old[1] != CHAN_OK then
			exit
		end if
	end while

	shared_set(g_cancel_sv, 0)
	shared_set(g_done_sv, 0)
	g_worker_tids = repeat(0, NUM_WORKERS)
	g_batch_active = 1

	integer r1 = c_func(c_EnableWindow, {h_btn_start, 0})
	integer r2 = c_func(c_EnableWindow, {h_btn_cancel, 1})
	if r1 or r2 then end if

	set_text(h_lbl_status, sprintf("Running %d parallel OS workers (CPUs=%d)...",
		{NUM_WORKERS, thread_cpu_count()}))
	append_log("--- Started batch of 4 parallel prime-counting worker threads ---")

	integer rid = routine_id("prime_range_worker")
	integer slice_size = 15000
	if g_autotest then
		slice_size = 2000
	end if

	for i = 1 to NUM_WORKERS do
		integer lo = (i - 1) * slice_size + 1
		integer hi = i * slice_size
		set_text(h_worker_labels[i],
			sprintf("Worker #%d [%d..%d]: %s   0%%", {i, lo, hi, make_ascii_bar(0)}))
		g_worker_tids[i] = thread_create(rid,
			{i, lo, hi, g_autotest, g_progress_ch, g_cancel_sv, g_done_sv}, 1)
	end for
end procedure

procedure finish_worker_batch(integer silent)
	if not g_batch_active then
		return
	end if
	integer total_primes = 0
	for i = 1 to length(g_worker_tids) do
		sequence jr = thread_join(g_worker_tids[i])
		if jr[1] = JOIN_OK then
			total_primes += jr[2]
		end if
	end for
	g_worker_tids = {}
	g_batch_active = 0

	if not silent then
		integer r1 = c_func(c_EnableWindow, {h_btn_start, 1})
		integer r2 = c_func(c_EnableWindow, {h_btn_cancel, 0})
		if r1 or r2 then end if
		if shared_get(g_cancel_sv) != 0 then
			set_text(h_lbl_status, sprintf("Cancelled! Partial primes found: %d", {total_primes}))
			append_log(sprintf("Batch cancelled cleanly (partial primes=%d).", {total_primes}))
		else
			set_text(h_lbl_status, sprintf("Done! Total primes found across 4 workers: %d", {total_primes}))
			append_log(sprintf("Batch finished! Total primes=%d (UI remained responsive).", {total_primes}))
		end if
	end if

	if g_autotest then
		g_autotest_ok = (total_primes > 0)
		printf(1, "[Win32 GUI autotest] 4 workers completed cleanly, total_primes=%d, ui_pings=%d\n",
			{total_primes, g_ping_count})
		integer dr = c_func(c_DestroyWindow, {h_main})
		if dr then end if
	end if
end procedure

procedure poll_worker_progress()
	-- Drain all queued progress messages without ever blocking the UI thread
	while 1 do
		sequence item = chan_try_recv(g_progress_ch)
		if item[1] != CHAN_OK then
			exit
		end if
		sequence msg = item[2]
		integer wid   = msg[1]
		integer pct   = msg[2]
		integer found = msg[3]
		integer state = msg[4] -- 0=running, 1=cancelled, 2=done

		if wid >= 1 and wid <= NUM_WORKERS then
			if state = 1 then
				set_text(h_worker_labels[wid],
					sprintf("Worker #%d: CANCELLED (partial primes=%d)", {wid, found}))
			elsif state = 2 then
				set_text(h_worker_labels[wid],
					sprintf("Worker #%d: %s 100%%  (primes=%d) [DONE]",
						{wid, make_ascii_bar(100), found}))
				append_log(sprintf("Worker #%d finished -> %d primes found.", {wid, found}))
			else
				set_text(h_worker_labels[wid],
					sprintf("Worker #%d: %s %3d%%  (primes=%d)",
						{wid, make_ascii_bar(pct), pct, found}))
			end if
		end if
	end while

	-- In autotest mode, trigger a UI ping while workers run to prove responsiveness
	if g_autotest then
		if not g_autotest_started then
			g_autotest_started = 1
			start_worker_batch()
		elsif g_batch_active then
			g_ping_count += 1
		end if
	end if

	if g_batch_active and shared_get(g_done_sv) >= NUM_WORKERS then
		finish_worker_batch(0)
	end if
end procedure

-- =========================================================================
-- 5. Win32 Window Procedure (runs on main UI thread)
-- =========================================================================
function wnd_proc(atom hwnd, atom uMsg, atom wParam, atom lParam)
	if uMsg = WM_CREATE then
		h_main = hwnd
		h_gui_font = c_func(c_GetStockObject, {DEFAULT_GUI_FONT})

		h_btn_start = create_child("BUTTON", "Start 4 Parallel Workers",
			BS_PUSHBUTTON, 16, 14, 175, 30, hwnd, ID_BTN_START)
		h_btn_cancel = create_child("BUTTON", "Cancel",
			BS_PUSHBUTTON, 200, 14, 85, 30, hwnd, ID_BTN_CANCEL)
		h_btn_ping = create_child("BUTTON", "Ping UI (Responsiveness)",
			BS_PUSHBUTTON, 295, 14, 185, 30, hwnd, ID_BTN_PING)

		integer dis = c_func(c_EnableWindow, {h_btn_cancel, 0})
		if dis then end if

		h_lbl_status = create_child("STATIC",
			sprintf("Ready. Host CPUs: %d. Click 'Start 4 Parallel Workers'.", {thread_cpu_count()}),
			0, 16, 54, 464, 22, hwnd, 0)
		h_lbl_ping = create_child("STATIC", "UI Ping count: 0",
			0, 16, 78, 464, 20, hwnd, 0)

		for i = 1 to NUM_WORKERS do
			h_worker_labels[i] = create_child("STATIC",
				sprintf("Worker #%d: %s   0%%  (idle)", {i, make_ascii_bar(0)}),
				0, 16, 104 + (i - 1) * 26, 464, 22, hwnd, 0)
		end for

		h_listbox = create_child("LISTBOX", "",
			WS_BORDER + WS_VSCROLL + LBS_NOINTEGRALHEIGHT,
			16, 214, 464, 120, hwnd, 0)

		append_log("Win32 GUI initialized on main thread (tid=0).")
		append_log("Background workers communicate via chan_send() + shared_add().")

		atom tr = c_func(c_SetTimer, {hwnd, TIMER_POLL_ID, TIMER_POLL_MS, 0})
		if tr then end if
		return 0

	elsif uMsg = WM_COMMAND then
		integer ctrl_id = and_bits(wParam, #FFFF)
		if ctrl_id = ID_BTN_START then
			start_worker_batch()
			return 0
		elsif ctrl_id = ID_BTN_CANCEL then
			shared_set(g_cancel_sv, 1)
			set_text(h_lbl_status, "Cancelling workers...")
			return 0
		elsif ctrl_id = ID_BTN_PING then
			g_ping_count += 1
			set_text(h_lbl_ping, sprintf("UI Ping count: %d (GUI thread is responsive!)", {g_ping_count}))
			return 0
		end if

	elsif uMsg = WM_TIMER then
		if wParam = TIMER_POLL_ID then
			poll_worker_progress()
			return 0
		end if

	elsif uMsg = WM_DESTROY then
		integer kr = c_func(c_KillTimer, {hwnd, TIMER_POLL_ID})
		if kr then end if
		if g_batch_active then
			shared_set(g_cancel_sv, 1)
			finish_worker_batch(1)
		end if
		c_proc(c_PostQuitMessage, {0})
		return 0
	end if

	return c_func(c_DefWindowProcA, {hwnd, uMsg, wParam, lParam})
end function

-- =========================================================================
-- 6. Register Window Class (portable Win64 / Win32 struct layout) & Run Loop
-- =========================================================================
procedure main()
	sequence args = command_line()
	for i = 3 to length(args) do
		if equal(args[i], "--autotest") then
			g_autotest = 1
		end if
	end for

	atom hInst = c_func(c_GetModuleHandleA, {0})
	atom cb_wndproc = call_back(routine_id("wnd_proc"))
	atom p_cls = allocate_string("ThreadedEuWin32Demo")
	atom p_title = allocate_string("Threaded Euphoria - Win32 GUI + Background Workers")
	atom h_cursor = c_func(c_LoadCursorA, {0, IDC_ARROW})

	atom wc = 0
	ifdef BITS64 then
		-- sizeof(WNDCLASSEXA) = 80 bytes on Windows x64
		wc = allocate(80)
		mem_set(wc, 0, 80)
		poke4(wc + 0,  80)
		poke4(wc + 4,  CS_HREDRAW + CS_VREDRAW)
		poke8(wc + 8,  cb_wndproc)
		poke8(wc + 24, hInst)
		poke8(wc + 40, h_cursor)
		poke8(wc + 48, COLOR_BTNFACE + 1)
		poke8(wc + 64, p_cls)
	elsedef
		-- sizeof(WNDCLASSEXA) = 48 bytes on Windows x86
		wc = allocate(48)
		mem_set(wc, 0, 48)
		poke4(wc + 0,  48)
		poke4(wc + 4,  CS_HREDRAW + CS_VREDRAW)
		poke4(wc + 8,  cb_wndproc)
		poke4(wc + 20, hInst)
		poke4(wc + 28, h_cursor)
		poke4(wc + 32, COLOR_BTNFACE + 1)
		poke4(wc + 40, p_cls)
	end ifdef

	atom reg = c_func(c_RegisterClassExA, {wc})
	free(wc)
	if reg = 0 then
		printf(2, "ERROR: RegisterClassExA failed.\n")
		abort(1)
	end if

	atom hwnd = c_func(c_CreateWindowExA, {
		0, p_cls, p_title, WS_OVERLAPPEDWINDOW,
		120, 120, 515, 390,
		0, 0, hInst, 0
	})
	free(p_cls)
	free(p_title)

	if hwnd = 0 then
		printf(2, "ERROR: CreateWindowExA failed.\n")
		abort(1)
	end if

	if not g_autotest then
		integer sr = c_func(c_ShowWindow, {hwnd, SW_SHOW})
		integer ur = c_func(c_UpdateWindow, {hwnd})
		if sr or ur then end if
	end if

	-- Standard Win32 message loop (64 bytes safely holds MSG on both x86 and x64)
	atom msg_buf = allocate(64)
	mem_set(msg_buf, 0, 64)
	while c_func(c_GetMessageA, {msg_buf, 0, 0, 0}) > 0 do
		integer tr = c_func(c_TranslateMessage, {msg_buf})
		atom dr = c_func(c_DispatchMessageA, {msg_buf})
		if tr or dr then end if
	end while
	free(msg_buf)

	chan_destroy(g_progress_ch)
	shared_destroy(g_cancel_sv)
	shared_destroy(g_done_sv)

	if g_autotest and not g_autotest_ok then
		printf(2, "[Win32 GUI autotest] FAILED!\n")
		abort(1)
	end if
end procedure

main()
