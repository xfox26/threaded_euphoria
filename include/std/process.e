--****
-- # Asynchronous Subprocesses (No Temp Files)
--
-- Ergonomic, deadlock-free subprocess execution built on top of `std/pipeio.e`
-- and `std/thread.e`. Two dedicated reader threads drain `stdout` and `stderr`
-- concurrently into a unified channel, supporting real-time streaming and timeouts
-- natively on Linux and Windows without creating temporary files.
--
-- - **Namespace:** `process`
-- - **Include:** `include std/process.e`
-- - **Thread-Safety:** Thread-safe (uses per-call channels/threads and isolated thread-local wait API cache)
-- - **Platforms:** Linux (POSIX `waitpid` / `/bin/sh -c`), Windows (`WaitForSingleObject` / `CreateProcessA`)
--
-- > [!TIP]
-- > Prefer `process_run()` over raw `std/pipeio.e` whenever you need to capture
-- > both `stdout` and `stderr`, enforce a timeout, or stream chunks in real time.

namespace process

public include std/thread.e
include std/dll.e
include std/machine.e
include std/pipeio.e

--****
-- ## Constants

public constant
	--** Subprocess completed and its pipes reached EOF before any timeout.
	PROC_OK        =  0,
	--** Subprocess exceeded `timeout_sec` and was terminated via `pipeio:kill()`.
	PROC_TIMEOUT   = -1,
	--** Failed to allocate pipes or spawn the child process.
	PROC_SPAWN_ERR = -2

constant
	MSG_DATA = 1,
	MSG_EOF  = 2

integer g_wait_inited = 0
integer g_fn_waitpid = -1
integer g_fn_wait_obj = -1
integer g_fn_exit_code = -1
integer g_fn_close_handle = -1

procedure init_wait_api()
	if g_wait_inited then
		return
	end if
	g_wait_inited = 1
	ifdef WINDOWS then
		atom k32 = open_dll("kernel32.dll")
		if k32 != 0 then
			g_fn_wait_obj = define_c_func(k32, "WaitForSingleObject", {C_POINTER, C_UINT}, C_UINT)
			g_fn_exit_code = define_c_func(k32, "GetExitCodeProcess", {C_POINTER, C_POINTER}, C_INT)
			g_fn_close_handle = define_c_func(k32, "CloseHandle", {C_POINTER}, C_INT)
		end if
	elsifdef UNIX then
		g_fn_waitpid = define_c_func(0, "waitpid", {C_INT, C_POINTER, C_INT}, C_INT)
	end ifdef
end procedure

function wait_for_exit(process p)
	init_wait_api()
	ifdef WINDOWS then
		atom hproc = p[PID]
		if g_fn_wait_obj >= 0 and g_fn_exit_code >= 0 then
			atom ignored = c_func(g_fn_wait_obj, {hproc, #FFFFFFFF})
			if ignored then end if
			atom buf = allocate(4)
			integer exit_code = -1
			if c_func(g_fn_exit_code, {hproc, buf}) != 0 then
				exit_code = peek4s(buf)
			end if
			free(buf)
			if g_fn_close_handle >= 0 then
				ignored = c_func(g_fn_close_handle, {hproc})
			end if
			return exit_code
		end if
		return -1
	elsifdef UNIX then
		atom pid = p[PID]
		if g_fn_waitpid >= 0 then
			atom status_buf = allocate(4)
			poke4(status_buf, 0)
			integer rc = c_func(g_fn_waitpid, {pid, status_buf, 0})
			integer st = peek4s(status_buf)
			free(status_buf)
			if rc > 0 then
				-- POSIX WIFEXITED / WEXITSTATUS / WTERMSIG
				integer sig = and_bits(st, #7F)
				if sig = 0 then
					return and_bits(floor(st / 256), #FF)
				end if
				return 128 + sig
			end if
		end if
		return -1
	end ifdef
	return -1
end function

procedure pipe_reader_worker(atom fd, integer stream_tag, atom out_ch)
	while 1 do
		sequence chunk = pipeio:read(fd, 4096)
		if length(chunk) = 0 then
			exit
		end if
		integer rc = chan_send(out_ch, {MSG_DATA, stream_tag, chunk})
		if rc != CHAN_OK then
			exit
		end if
	end while
	integer ignored = chan_send(out_ch, {MSG_EOF, stream_tag, ""})
	if ignored then end if
end procedure

--****
-- ## Routines

--**
-- Run `cmd` asynchronously with concurrent `stdout` and `stderr` capture,
-- optional timeout, and optional streaming callback.
--
-- Two dedicated OS reader threads continuously drain `stdout` and `stderr` into
-- a 64-slot buffered channel (`chan_create(64)`), preventing classic single-thread
-- pipe buffer deadlocks even on large outputs. The child's `stdin` pipe is closed
-- immediately so interactive tools do not hang waiting for input.
--
-- **Parameters:**
-- - `cmd` (`sequence`): Command line to execute (`/bin/sh -c` on Linux/POSIX;
--   `CreateProcessA` directly on Windows).
-- - `timeout_sec` (`atom`, default `-1`): Maximum seconds to wait (`< 0` means no timeout).
-- - `on_chunk_rid` (`integer`, default `-1`): Optional `routine_id` of
--   `procedure(integer stream_tag, sequence data)`, invoked on the **calling thread**
--   for each chunk received (`stream_tag = 1` for `stdout`, `2` for `stderr`).
--
-- **Returns:**
-- `sequence` — A 4-element sequence `{status, exit_code, stdout_data, stderr_data}`:
-- - `status` (`integer`): `PROC_OK` (`0`), `PROC_TIMEOUT` (`-1`), or `PROC_SPAWN_ERR` (`-2`).
-- - `exit_code` (`integer`): Child exit status (`-1` on spawn error or if waiting fails).
--   On POSIX, signal termination is reported as `128 + signal`.
-- - `stdout_data` (`sequence`): Captured standard output bytes.
-- - `stderr_data` (`sequence`): Captured standard error bytes (or an error message
--   when `status = PROC_SPAWN_ERR`).
--
-- > [!NOTE]
-- > **Cross-platform differences:** On Linux/POSIX, `cmd` is passed to `/bin/sh -c`.
-- > On Windows, `cmd` is passed directly to `CreateProcessA` (so shell built-ins
-- > like `dir` require `cmd /c dir`). Because `std/process.e` delegates pipe setup
-- > to `std/pipeio.e`, note that capturing `STDERR` from another Euphoria executable
-- > inherits `std/pipeio.e`'s `STDERR` caveat.
--
-- > [!WARNING]
-- > `on_chunk_rid` executes synchronously inside the selector loop on the calling
-- > thread; keep callbacks fast so the 64-slot reader channel does not stall.
-- > On timeout, `pipeio:kill()` terminates the direct child process (`SIGTERM` on
-- > POSIX, `TerminateProcess` on Windows); detached grandchild processes may outlive it.
--
-- **Example:**
-- ```euphoria
-- include std/process.e
--
-- sequence res = process_run("echo hello", 5.0)
-- if res[1] = PROC_OK and res[2] = 0 then
--     puts(1, res[3]) -- "hello\n"
-- elsif res[1] = PROC_TIMEOUT then
--     puts(2, "Command timed out\n")
-- end if
-- ```
--
-- **See Also:**
-- `PROC_OK`, `PROC_TIMEOUT`, `PROC_SPAWN_ERR`, `std/pipeio.e`, `std/thread.e`, `cancel_create()`
public function process_run(sequence cmd, atom timeout_sec = -1, integer on_chunk_rid = -1)
	object pipes = pipeio:create()
	if atom(pipes) then
		return {PROC_SPAWN_ERR, -1, "", "failed to create pipes"}
	end if

	object p = pipeio:exec(cmd, pipes)
	if atom(p) then
		integer ignored = 0
		ignored = pipeio:close(pipes[PARENT][STDIN])
		ignored = pipeio:close(pipes[PARENT][STDOUT])
		ignored = pipeio:close(pipes[PARENT][STDERR])
		return {PROC_SPAWN_ERR, -1, "", "failed to spawn process"}
	end if

	-- Close child stdin immediately so interactive tools don't hang waiting for input
	integer ignored = pipeio:close(p[STDIN])
	if ignored then end if

	atom out_ch = chan_create(64)
	atom t_out = thread_create(routine_id("pipe_reader_worker"), {p[STDOUT], 1, out_ch}, 1)
	atom t_err = thread_create(routine_id("pipe_reader_worker"), {p[STDERR], 2, out_ch}, 1)

	sequence tok = cancel_create(timeout_sec)
	sequence stdout_buf = ""
	sequence stderr_buf = ""
	integer eof_count = 0
	integer timed_out = 0

	while eof_count < 2 do
		sequence sel = chan_select({{SELECT_RECV, out_ch}, {SELECT_RECV, cancel_chan(tok)}}, 0.05)
		if sel[1] = SELECT_RECV and sel[2] = 1 then
			sequence msg = sel[3]
			if msg[1] = MSG_EOF then
				eof_count += 1
			else
				integer tag = msg[2]
				sequence data = msg[3]
				if tag = 1 then
					stdout_buf &= data
				else
					stderr_buf &= data
				end if
				if on_chunk_rid >= 0 then
					call_proc(on_chunk_rid, {tag, data})
				end if
			end if
		elsif sel[1] = SELECT_CLOSED and sel[2] = 2 then
			timed_out = 1
			exit
		elsif timeout_sec >= 0 and cancel_is_set(tok) then
			timed_out = 1
			exit
		end if
	end while

	if timed_out then
		pipeio:kill(p)
		chan_close(out_ch)
	end if

	sequence r1 = thread_join(t_out)
	sequence r2 = thread_join(t_err)
	if length(r1) or length(r2) then end if

	ignored = pipeio:close(p[STDOUT])
	ignored = pipeio:close(p[STDERR])
	integer exit_code = wait_for_exit(p)

	chan_destroy(out_ch)
	cancel_destroy(tok)

	if timed_out then
		return {PROC_TIMEOUT, exit_code, stdout_buf, stderr_buf}
	end if
	return {PROC_OK, exit_code, stdout_buf, stderr_buf}
end function
