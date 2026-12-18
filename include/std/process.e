--****
-- == Asynchronous Subprocesses (No Temp Files)
--
-- <<LEVELTOC level=2 depth=4>>
--
-- === General Notes
--
-- Ergonomic, deadlock-free subprocess execution built on top of ##std/pipeio.e##
-- and ##std/thread.e##. Two dedicated reader threads drain ##stdout## and ##stderr##
-- concurrently into a unified channel, supporting real-time streaming and timeouts
-- natively on Linux and Windows without creating temporary files.
--

namespace process

public include std/thread.e
include std/dll.e
include std/machine.e
include std/pipeio.e

public constant
	PROC_OK        =  0,
	PROC_TIMEOUT   = -1,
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

--**
-- Run ##cmd## asynchronously with concurrent ##stdout## and ##stderr## capture,
-- optional timeout, and optional streaming callback.
--
-- Parameters:
-- 		# ##cmd## : command string executed via system shell (##/bin/sh -c## on Linux, ##CreateProcess## on Windows).
-- 		# ##timeout_sec## : max seconds to wait (default ##-1## = no timeout).
-- 		# ##on_chunk_rid## : optional ##routine_id## of ##procedure(integer stream_tag, sequence data)##
-- 		  where ##stream_tag## is ##1## for stdout and ##2## for stderr.
--
-- Returns:
-- A 4-element **sequence** ##{status, exit_code, stdout_data, stderr_data}## where:
-- * ##status## is ##PROC_OK## (0), ##PROC_TIMEOUT## (-1), or ##PROC_SPAWN_ERR## (-2).
-- * ##exit_code## is the child process exit code (or ##-1## on spawn error/timeout).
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
