--****
-- # Operating System Helpers
--
-- Platform identification, process metadata, environment variables, shell
-- execution, and thread sleep utilities.
--
-- - **Namespace:** `os`
-- - **Include:** `include std/os.e`
-- - **Thread-Safety:** Thread-safe for read/query helpers; `setenv()` and `unsetenv()` mutate process-wide environment state and require external synchronization if used concurrently
-- - **Platforms:** Linux, Windows

namespace os

ifdef WINDOWS then
	include std/dll.e
end ifdef

include std/machine.e

--****
-- ## Operating System Constants

ifdef UNIX then

	--** Valid command-line switch prefix characters (`"-"` on POSIX, `"-/"` on Windows).
	public constant CMD_SWITCHES = "-"

elsifdef WINDOWS then

	--** Valid command-line switch prefix characters (`"-"` on POSIX, `"-/"` on Windows).
	public constant CMD_SWITCHES = "-/"

end ifdef

constant
	M_SLEEP     = 64,
	M_SET_ENV   = 73,
	M_UNSET_ENV = 74

--**
-- Platform constants returned by the built-in `platform()` function.
--
-- - `WIN32` / `WINDOWS` (`2`) — Host operating system is Windows.
-- - `LINUX` (`3`) — Host operating system is Linux.
-- - `OSX` (`4`) — Host operating system is macOS / OS X.
-- - `OPENBSD` (`6`) — Host operating system is OpenBSD.
-- - `NETBSD` (`7`) — Host operating system is NetBSD.
-- - `FREEBSD` (`8`) — Host operating system is FreeBSD.
--
-- > [!TIP]
-- > In most situations, prefer compile-time `ifdef` checks (`ifdef LINUX`,
-- > `ifdef WINDOWS`) over runtime `platform()` calls — they have zero runtime
-- > overhead and eliminate dead-branch compilation issues.
--
-- **See Also:**
-- `platform()`, `uname()`
public enum
	WIN32 = 2,
	WINDOWS = WIN32,
	LINUX,
	OSX,
	OPENBSD = 6,
	NETBSD,
	FREEBSD

--****
-- ## Environment

constant M_INSTANCE = 55

--**
-- Return the application `hInstance` on Windows or the Process ID (`pid`) on Unix.
--
-- **Returns:**
-- `atom` — `hInstance` handle on Windows, or PID on Unix/Linux.
--
-- **See Also:**
-- `get_pid()`
public function instance()
	return machine_func(M_INSTANCE, 0)
end function

ifdef WINDOWS then
	atom cur_pid = -1
end ifdef

--**
-- Return the OS Process ID (PID) of the current process.
--
-- **Returns:**
-- `atom` — Current process identifier.
--
-- **Example:**
-- ```euphoria
-- include std/os.e
--
-- atom mypid = get_pid()
-- ```
--
-- **See Also:**
-- `instance()`, `thread_self()`
public function get_pid()
	ifdef UNIX then
		return machine_func(M_INSTANCE, 0)
	elsifdef WINDOWS then
		if cur_pid = -1 then
			cur_pid = dll:define_c_func( dll:open_dll("kernel32.dll"), "GetCurrentProcessId", {}, dll:C_DWORD)
			if cur_pid >= 0 then
				cur_pid = c_func(cur_pid, {})
			end if
		end if
		
		return cur_pid
	end ifdef
end function

ifdef WINDOWS then
	constant M_UNAME = dll:define_c_func( dll:open_dll("kernel32.dll"), "GetVersionExA", { dll:C_POINTER }, dll:C_INT)
elsifdef UNIX then
	constant M_UNAME = 76
end ifdef

--**
-- Retrieve operating system identification details for the host platform.
--
-- **Returns:**
-- `sequence` — OS metadata starting with the OS name, `{"UNKNOWN"}` on
-- unsupported platforms, or `{}` if an internal error occurred.
--
-- On **Unix/Linux**, returns the 5 fields of POSIX `struct utsname`:
-- 1. OS / kernel name (`sysname`)
-- 2. Local hostname (`nodename`)
-- 3. Kernel release (`release`)
-- 4. Kernel build version (`version`)
-- 5. Hardware architecture (`machine`, e.g., `x86_64`, `aarch64`)
--
-- On **Windows**, returns 7 elements from `GetVersionExA`:
-- 1. Windows platform (`"WinNT"`, `"Win9x"`, `"Win32s"`, `"WinCE"`, or `"Unknown Windows"`)
-- 2. OS name string (e.g., `"WinXP"`, `"Vista"`, `"Windows7"`, `"Windows8"`, or `"Windows M.m"`)
-- 3. Service pack / CSD version string (`szCSDVersion`, often `""`)
-- 4. Platform number (`dwPlatformId`)
-- 5. Build number (`dwBuildNumber`)
-- 6. Minor OS version (`dwMinorVersion`)
-- 7. Major OS version (`dwMajorVersion`)
--
-- > [!NOTE]
-- > On Windows 8.1, 10, and 11, `GetVersionExA` reports version `6.2` (`"Windows8"`)
-- > unless the executable embeds a Windows compatibility manifest.
--
-- **See Also:**
-- `platform()`, `is_win_nt()`
public function uname()
	ifdef WINDOWS then
		atom buf
		sequence sbuf
		integer maj, mine, build, plat
		buf = machine:allocate(148)
		poke4(buf, 148)
		if c_func(M_UNAME, {buf}) then
			maj = peek4u(buf+4)
			mine = peek4u(buf+8)
			build = peek4u(buf+12)
			plat = peek4u(buf+16)
			sbuf = {}
			if plat = 0 then
				sbuf = append(sbuf, "Win32s")
				sbuf = append(sbuf, sprintf("Windows %d.%d", {maj,mine}))
			elsif plat = 1 then
				sbuf = append(sbuf, "Win9x")
				if mine = 0 then
					sbuf = append(sbuf, "Win95")
				elsif mine = 10 then
					sbuf = append(sbuf, "Win98")
				elsif mine = 90 then
					sbuf = append(sbuf, "WinME")
				else
					sbuf = append(sbuf, sprintf("Windows %d.%d", {maj,mine}))
				end if
			elsif plat = 2 then
				sbuf = append(sbuf, "WinNT")
				if maj = 6 then
					if mine = 0 then
						sbuf = append(sbuf, "Vista") -- or Win2008
					elsif mine = 1 then
						sbuf = append(sbuf, "Windows7") -- or Win2008 R2
					elsif mine = 2 then
						sbuf = append(sbuf, "Windows8") -- or Win2012
					else
						sbuf = append(sbuf, sprintf("Windows %d.%d", {maj,mine}))
					end if
				elsif maj = 5 then
					if mine = 0 then
						sbuf = append(sbuf, "Win2K")
					elsif mine = 1 then
						sbuf = append(sbuf, "WinXP")
					elsif mine = 2 then
						sbuf = append(sbuf, "Win2003") -- according to http://msdn.microsoft.com/en-us/library/windows/desktop/ms724834%28v=vs.85%29.aspx
					else
						sbuf = append(sbuf, sprintf("Windows %d.%d", {maj,mine}))
					end if
				elsif maj = 4 and mine = 0 then
					sbuf = append(sbuf, "WinNT 4.0")
				elsif maj = 3 and mine = 51 then
					sbuf = append(sbuf, "WinNT 3.51")
				elsif maj = 3 and mine = 50 then --is it 50 or 5?
					sbuf = append(sbuf, "WinNT 3.5")
				elsif maj = 3 and mine = 1 then
					sbuf = append(sbuf, "WinNT 3.1")
				else
					sbuf = append(sbuf, sprintf("WinNT %d.%d", {maj,mine}))
				end if
			elsif plat = 3 then
				sbuf = append(sbuf, "WinCE")
				sbuf = append(sbuf, sprintf("WinCE %d.%d", {maj,mine}))
			else
				sbuf = append(sbuf, "Unknown Windows")
				sbuf = append(sbuf, sprintf("Version %d.%d", {maj,mine}))
			end if
			sbuf = append(sbuf, peek_string(buf+20))
			sbuf &= {plat, build, mine, maj}
			machine:free( buf )
			return sbuf
		else
			machine:free( buf )
			return {}
		end if
	elsifdef UNIX then
		object o = machine_func(M_UNAME, {})
		if atom(o) then
			return {}
		else
			return o
		end if
	elsedef
		return {"UNKNOWN"} --TODO
	end ifdef
end function

--**
-- Report whether the host OS belongs to the Windows NT family.
--
-- **Returns:**
-- `integer`:
-- - `1` on Windows NT-based systems (`WinNT`, 2000, XP, Vista, 7, 8, 10, 11)
-- - `0` on older non-NT Windows (`Win9x`, `Win32s`, `WinCE`)
-- - `-1` on non-Windows platforms
--
-- **See Also:**
-- `uname()`, `platform()`
public function is_win_nt()
	ifdef WINDOWS then
		sequence s
		s = uname()
		return equal(s[1], "WinNT")
	elsedef
		return -1
	end ifdef
end function

--**
-- Return the value of environment variable `var_name`.
--
-- **Parameters:**
-- - `var_name` (`sequence`): Name of the environment variable to query.
--
-- **Returns:**
-- `object` — Variable value as a string sequence, or `-1` if not defined.
--
-- > [!NOTE]
-- > Case sensitivity of `var_name` depends on the host OS (case-sensitive on
-- > Linux/POSIX, case-insensitive on Windows).
--
-- **Example:**
-- ```euphoria
-- object path = getenv("PATH")
-- if sequence(path) then
--     puts(1, path & "\n")
-- end if
-- ```
--
-- **See Also:**
-- `setenv()`, `unsetenv()`, `command_line()`
-- <built-in> function getenv(sequence var_name)

--**
-- Set or overwrite environment variable `name` to `val`.
--
-- **Parameters:**
-- - `name` (`sequence`): Environment variable name.
-- - `val` (`sequence`): Value string to assign.
-- - `overwrite` (`integer`, default `1`): Non-zero to overwrite an existing value,
--   or `0` to preserve it.
--
-- **Returns:**
-- `integer` — Status code from the OS runtime (`0` indicates success on POSIX).
--
-- > [!WARNING]
-- > Environment variables are **process-wide** (not per-thread). Synchronize calls
-- > to `setenv()` / `unsetenv()` with a mutex from `std/thread.e` if worker threads
-- > concurrently call `getenv()` or spawn subprocesses.
--
-- **Example:**
-- ```euphoria
-- include std/os.e
--
-- integer rc = setenv("MY_APP_MODE", "dev")
-- ```
--
-- **See Also:**
-- `getenv()`, `unsetenv()`, `mutex_lock()`
public function setenv(sequence name, sequence val, integer overwrite=1)
	return machine_func(M_SET_ENV, {name, val, overwrite})
end function

--**
-- Remove environment variable `env` from the process environment.
--
-- **Parameters:**
-- - `env` (`sequence`): Name of the environment variable to unset.
--
-- **Returns:**
-- `integer` — Status code from the OS runtime (`0` indicates success on POSIX).
--
-- > [!WARNING]
-- > Environment variables are **process-wide**. Avoid calling `unsetenv()`
-- > concurrently with `getenv()` or subprocess creation without external locking.
--
-- **Example:**
-- ```euphoria
-- include std/os.e
--
-- integer rc = unsetenv("MY_APP_MODE")
-- ```
--
-- **See Also:**
-- `setenv()`, `getenv()`
public function unsetenv(sequence env)
	return machine_func(M_UNSET_ENV, {env})
end function

--**
-- Return the integer identifier of the host platform.
--
-- **Returns:**
-- `integer` — One of `WIN32` (`WINDOWS`), `LINUX`, `OSX`, `OPENBSD`, `NETBSD`,
-- or `FREEBSD`.
--
-- > [!TIP]
-- > Prefer compile-time `ifdef` blocks (`ifdef WINDOWS`, `ifdef LINUX`) over
-- > runtime `platform()` checks whenever possible.
--
-- **Example:**
-- ```euphoria
-- ifdef WINDOWS then
--     puts(1, "Running on Windows\n")
-- elsedef
--     puts(1, "Running on POSIX\n")
-- end ifdef
-- ```
--
-- **See Also:**
-- `uname()`, `is_win_nt()`
-- <built-in> function platform()

--****
-- ## Interacting with the OS

--**
-- Pass command string `command` to the operating system command interpreter.
--
-- **Parameters:**
-- - `command` (`sequence`): Command string executed by the OS shell.
-- - `mode` (`integer`, default `0`): Graphics-mode restore behavior:
--   - `0` — restore previous graphics mode and clear screen.
--   - `1` — beep and wait for a keypress before restoring graphics mode.
--   - `2` — do not restore graphics mode or clear screen (standard for CLI tools).
--
-- > [!TIP]
-- > `system()` starts a command shell and supports I/O redirection, but cannot
-- > return captured output directly. For capturing `stdout`/`stderr` with timeouts
-- > and no temporary files, use `process_run()` from `std/process.e`.
--
-- > [!NOTE]
-- > Keep `command` under `1_024` characters for portability across legacy runtimes.
--
-- **Example:**
-- ```euphoria
-- system("eui myprog.ex < indata.txt > outdata.txt", 2)
-- ```
--
-- **See Also:**
-- `system_exec()`, `process_run()`, `std/process.e`, `command_line()`, `getenv()`
-- <built-in> procedure system(sequence command, integer mode=0)

--**
-- Execute an executable command directly without invoking a shell and return its exit code.
--
-- **Parameters:**
-- - `command` (`sequence`): Executable path and arguments.
-- - `mode` (`integer`, default `0`): Screen/graphics-mode handling (`0`, `1`, or `2`;
--   see `system()`).
--
-- **Returns:**
-- `integer` — Child exit code (typically `0` for success, `1..255` for failure),
-- or `-1` if the program could not be executed.
--
-- > [!NOTE]
-- > On Windows, `system_exec()` runs only `.exe`/`.com` executables directly (not
-- > `.bat` scripts or shell built-ins like `DIR`) and does not support shell
-- > redirection. Use `system()` or `process_run()` from `std/process.e` when you
-- > need shell features or captured output.
--
-- **Example:**
-- ```euphoria
-- integer exit_code = system_exec("eui myprog.ex indata.txt outdata.txt", 2)
-- if exit_code != 0 then
--     printf(2, "Process failed with code %d\n", {exit_code})
-- end if
-- ```
--
-- **See Also:**
-- `system()`, `process_run()`, `std/process.e`, `abort()`
-- <built-in> function system_exec(sequence command, integer mode=0)

--****
-- ## Miscellaneous

--**
-- Suspend the calling OS thread for `t` seconds.
--
-- **Parameters:**
-- - `t` (`atom`): Number of seconds to sleep (negative values return immediately;
--   fractional seconds are supported).
--
-- > [!NOTE]
-- > **`sleep()` vs `thread_sleep()` vs `task_delay()`:**
-- > - `sleep()` and `thread_sleep()` (`std/thread.e`) suspend only the **calling
-- >   OS thread** — other native OS threads created with `thread_create()` continue
-- >   running uninterrupted.
-- > - However, if you use cooperative multitasking (`std/task.e`), `sleep()` blocks
-- >   **all cooperative tasks** on the calling OS thread. To pause only the current
-- >   cooperative task, call `task_delay()` or `task_schedule(task_self(), {i, i})`
-- >   followed by `task_yield()`.
--
-- **Example:**
-- ```euphoria
-- include std/os.e
--
-- puts(1, "Waiting 1.5 seconds...\n")
-- sleep(1.5)
-- puts(1, "Done.\n")
-- ```
--
-- **See Also:**
-- `thread_sleep()`, `task_delay()`, `task_schedule()`, `task_yield()`, `std/thread.e`, `std/task.e`
public procedure sleep(atom t)
-- go to sleep for t seconds
-- allowing other processes to run
	if t >= 0 then
		machine_proc(M_SLEEP, t)
	end if
end procedure

