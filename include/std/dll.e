--****
-- # Dynamic Linking to External Code
--
-- Foreign Function Interface (FFI) for loading shared libraries (`.so`, `.dll`,
-- `.dylib`), binding C symbols and machine-code routines, and exposing Euphoria
-- functions as native C callbacks (`call_back()`).
--
-- - **Namespace:** `dll`
-- - **Include:** `include std/dll.e`
-- - **Thread-Safety:** Serialized (coordinate calls into non-reentrant C libraries with `std/thread.e` mutexes; foreign C threads invoking `call_back()` auto-attach cleanly)
-- - **Platforms:** Linux (x86, x64, ARMv7, ARM64), Windows (x86, x64), macOS, BSD
--
-- > [!WARNING]
-- > **32-bit `C_SIZE_T` on Windows x64:** `C_SIZE_T` is currently defined as
-- > `C_ULONG`, which is **32-bit** on Windows x64 (LLP64). Passing or receiving
-- > a 64-bit `size_t` with `C_SIZE_T` on Windows x64 truncates the upper 32 bits!
-- > Use `C_POINTER` (or `C_ULONGLONG`) under `ifdef BITS64` for 64-bit `size_t`.
--
-- > [!WARNING]
-- > **32-bit Windows `cdecl` `'+'` prefix:** On 32-bit Windows, Euphoria defaults
-- > to `stdcall`. Prefix `routine_name` with `'+'` (e.g. `"+printf"`) in
-- > `define_c_func()` / `define_c_proc()`, and pass `{'+', rid}` to `call_back()`,
-- > for `cdecl` functions. (On 64-bit Windows and Unix ABIs there is a single
-- > calling convention.)

namespace dll

include std/error.e
include std/machine.e
include std/types.e

--****
-- ## C Type Constants
--
-- C type constants passed to `define_c_func()` and `define_c_proc()` to
-- describe external parameter and return types.
--
-- > [!WARNING]
-- > On **Windows x64** (`BITS64`), `C_LONG`, `C_ULONG`, and `C_SIZE_T` are
-- > **32-bit**! Use `C_POINTER` (or `C_ULONGLONG`) for 64-bit `size_t` values.
--
-- **See Also:**
-- `define_c_proc()`, `define_c_func()`, `define_c_var()`, `sizeof()`

with define NO_CHANDLE

public constant
	--** char  8-bits
	C_CHAR    = #01000001,
	--** byte  8-bits
	C_BYTE    = #01000001,
	--** unsigned char 8-bits
	C_UCHAR   = #02000001,
	--** ubyte 8-bits
	C_UBYTE   = #02000001,
	--** short 16-bits
	C_SHORT   = #01000002,
	--** word 16-bits
	C_WORD   = #01000002,
	--** unsigned short 16-bits
	C_USHORT  = #02000002,
	--** int 32-bits
	C_INT     = #01000004,
	--** bool 32-bits
	C_BOOL    = C_INT,
	--** unsigned int 32-bits
	C_UINT    = #02000004,
	--** long 32-bits except on 64-bit *Unix*, where it is 64-bits
	C_LONG    = #01000008,
	--** unsigned long 32-bits except on 64-bit *Unix*, where it is 64-bits
	C_ULONG   = #02000008,
	--** `size_t`: alias of `C_ULONG` (32-bit on Windows x64; use `C_POINTER` under `ifdef BITS64` for 64-bit `size_t`).
	C_SIZE_T  = C_ULONG,
	--** any valid pointer
	C_POINTER = #03000001,
	--** longlong 64-bits
	C_LONGLONG  = #03000002,
	--** unsigned longlong 64-bits
	C_ULONGLONG  = #03000010,
	$
ifdef BITS32 then
public constant
	--** signed integer sizeof pointer
	C_LONG_PTR = C_LONG
elsedef
public constant
--**
-- Signed integer the same width as a pointer (`C_LONG` on 32-bit, `C_LONGLONG` on 64-bit).
	C_LONG_PTR = C_LONGLONG
end ifdef
public constant
	--** dword 32-bits
	C_DWORD   = C_UINT,
	--** float 32-bits
	C_FLOAT   = #03000004,
	--** double 64-bits
	C_DOUBLE  = #03000008,
	--** dwordlong 64-bits
	C_DWORDLONG  = C_LONGLONG,
	$
	
--****
-- ## External Euphoria Type Constants
--
-- Used for arguments to and return values from Euphoria shared libraries
-- (`.dll`, `.so`, or `.dylib`) built with `euc -dll`.

--**
-- Euphoria type constants for `euc -dll` shared libraries.
public constant
	--** Euphoria `integer`
	E_INTEGER = #06000004,
	--** Euphoria `atom`
	E_ATOM    = #07000004,
	--** Euphoria `sequence`
	E_SEQUENCE= #08000004,
	--** Euphoria `object`
	E_OBJECT  = #09000004

--**
-- Return the size, in bytes, of a C data type constant.
--
-- **Parameters:**
-- - `data_type` (`atom`): A `C_*` type constant (e.g. `C_INT`, `C_POINTER`, `C_DOUBLE`).
--
-- **Returns:**
-- `integer` — Size in bytes on the current platform/architecture.
--
-- **See Also:**
-- `C_POINTER`, `C_LONG`, `C_SIZE_T`, `ADDRESS_LENGTH`
-- <built-in> function sizeof( atom data_type )

--****
-- ## Constants

--**
-- C `NULL` pointer value (`0`).
public constant NULL = 0

constant M_OPEN_DLL  = 50,
		 M_DEFINE_C  = 51,
		 M_DEFINE_VAR = 56

--****
-- ## Routines

--**
-- Open a Windows dynamic link library (`.dll`) or Unix shared library (`.so` / `.dylib`).
--
-- **Parameters:**
-- - `file_name` (`sequence`): Either a single library path/name, or a sequence
--   of candidate filenames to try in order (the first that loads is returned).
--   Pass `""` or `{}` to open the current process symbol namespace.
--
-- **Returns:**
-- `atom` — Opaque library handle/address (store in an `atom`, never `integer`),
-- or `0` if the library could not be found or loaded.
--
-- **Errors:**
-- Individual filenames should not exceed `1_024` characters.
--
-- **Notes:**
-- - Pass the returned handle to `define_c_proc()`, `define_c_func()`, or
--   `define_c_var()`.
-- - Opening the same library multiple times returns the same handle without
--   loading duplicate copies.
-- - Loaded libraries are released automatically when the process exits.
--
-- **Example:**
-- ```euphoria
-- include std/dll.e
--
-- atom libc = open_dll({"libc.so.6", "libc.so", "libc.dylib"})
-- if libc = 0 then
--     puts(2, "Couldn't open libc!\n")
-- end if
-- ```
--
-- **See Also:**
-- `define_c_func()`, `define_c_proc()`, `define_c_var()`, `c_func()`, `c_proc()`
public function open_dll(sequence file_name)
	if length(file_name) > 0 and types:string(file_name) then
		return machine_func(M_OPEN_DLL, file_name)
	end if

	-- We have a list of filenames to try, try each one, when one succeeds
	-- abort the search and return it's value
	for idx = 1 to length(file_name) do
		atom fh = machine_func(M_OPEN_DLL, file_name[idx])
		if not fh = 0 then
			return fh
		end if
	end for

	return 0
end function

--**
-- Look up the memory address of an exported variable or symbol in a shared library.
--
-- **Parameters:**
-- - `lib` (`atom`): Handle returned by `open_dll()`.
-- - `variable_name` (`sequence`): Exported C symbol name.
--
-- **Returns:**
-- `atom` — Memory address of `variable_name`, or `0` if not found.
--
-- Once you know the address and C layout, read or write it using `peek()` /
-- `poke()` (or typed variants in `std/machine.e`).
--
-- **See Also:**
-- `open_dll()`, `define_c_func()`, `define_c_proc()`, `std/machine.e`
public function define_c_var(atom lib, sequence variable_name)
	return machine_func(M_DEFINE_VAR, {lib, variable_name})
end function

--**
-- Bind an external C function or machine-code routine to call as a procedure via `c_proc()`.
--
-- **Parameters:**
-- - `lib` (`object`): Library handle from `open_dll()`, `0` (global process
--   symbol lookup such as `RTLD_DEFAULT` on Unix), or `""` / `{}` for a raw
--   machine-code address.
-- - `routine_name` (`object`): Symbol name string in `lib`, or executable RAM
--   address (or `{'+', address}` for `cdecl` machine code on 32-bit Windows).
-- - `arg_types` (`sequence`): Sequence of `C_*` (or `E_*`) type constants.
--
-- **Returns:**
-- `integer` — C routine ID for `c_proc()`, or `-1` if the symbol could not be found.
--
-- **Errors:**
-- `routine_name` should not exceed `1_024` characters. Passing a non-executable
-- address under `SAFE` mode crashes immediately.
--
-- > [!WARNING]
-- > On **32-bit Windows**, Euphoria assumes `stdcall` by default. Prefix symbol
-- > names with `'+'` (e.g. `"+free"`) or pass `{'+', address}` for `cdecl`
-- > routines.
--
-- > [!WARNING]
-- > On **Windows x64**, `C_SIZE_T` is 32-bit (`C_ULONG`); use `C_POINTER` under
-- > `ifdef BITS64` for 64-bit `size_t` parameters.
--
-- > [!NOTE]
-- > C structs cannot be passed by value directly; pass a pointer to allocated
-- > memory (`C_POINTER`). Any return value from the C function is ignored when
-- > bound with `define_c_proc()`.
--
-- **Example:**
-- ```euphoria
-- atom user32 = open_dll("user32.dll")
-- integer ShowWindow = define_c_proc(user32, "ShowWindow", {C_POINTER, C_INT})
-- if ShowWindow = -1 then
--     puts(2, "ShowWindow not found!\n")
-- end if
-- ```
--
-- **See Also:**
-- `c_proc()`, `define_c_func()`, `c_func()`, `open_dll()`, `C_SIZE_T`, `C_POINTER`
public function define_c_proc(object lib, object routine_name, 
							  sequence arg_types)
	if atom(routine_name) and not machine:safe_address(routine_name, 1, machine:A_EXECUTE) then
        error:crash("A C function is being defined from Non-executable memory.")
	end if			
	return machine_func(M_DEFINE_C, {lib, routine_name, arg_types, 0})
end function

--**
-- Bind an external C function or machine-code routine that returns a value via `c_func()`.
--
-- **Parameters:**
-- - `lib` (`object`): Library handle from `open_dll()`, `0` (global process
--   symbol lookup such as `RTLD_DEFAULT` on Unix), or `""` / `{}` for a raw
--   machine-code address.
-- - `routine_name` (`object`): Symbol name string in `lib`, or executable RAM
--   address (or `{'+', address}` for `cdecl` machine code on 32-bit Windows).
-- - `arg_types` (`sequence`): Sequence of `C_*` (or `E_*`) type constants.
-- - `return_type` (`atom`): `C_*` (or `E_*`) return type constant.
--
-- **Returns:**
-- `integer` — C routine ID for `c_func()`, or `-1` if the symbol could not be found.
--
-- **Errors:**
-- `routine_name` should not exceed `1_024` characters. Passing a non-executable
-- address under `SAFE` mode crashes immediately.
--
-- > [!WARNING]
-- > On **32-bit Windows**, Euphoria assumes `stdcall` by default. Prefix symbol
-- > names with `'+'` (e.g. `"+strlen"`) or pass `{'+', address}` for `cdecl`
-- > routines.
--
-- > [!WARNING]
-- > On **Windows x64**, `C_SIZE_T` is 32-bit (`C_ULONG`); use `C_POINTER` under
-- > `ifdef BITS64` for 64-bit `size_t` parameters or return values.
--
-- > [!NOTE]
-- > When testing `pthread_create()` via FFI under ThreadSanitizer (TSan) on
-- > Linux, resolve it via `define_c_func(0, "pthread_create", ...)` so TSan's
-- > interceptor tracks the spawned foreign thread.
--
-- C structs cannot be passed or returned by value directly; pass/return a
-- `C_POINTER` to allocated memory. For Euphoria shared libraries built with
-- `euc -dll`, use `E_INTEGER`, `E_ATOM`, `E_SEQUENCE`, or `E_OBJECT`.
--
-- **Example:**
-- ```euphoria
-- atom user32 = open_dll("user32.dll")
-- integer LoadIcon = define_c_func(user32, "LoadIconA",
--                                  {C_POINTER, C_POINTER}, C_POINTER)
-- if LoadIcon = -1 then
--     puts(2, "LoadIconA could not be found!\n")
-- end if
-- ```
--
-- **See Also:**
-- `c_func()`, `define_c_proc()`, `c_proc()`, `open_dll()`, `C_SIZE_T`, `C_POINTER`, `demo/callmach.ex`
public function define_c_func(object lib, object routine_name,
							  sequence arg_types, atom return_type)
	  if atom(routine_name) and not machine:safe_address(routine_name, 1, machine:A_EXECUTE) then
	      error:crash("A C function is being defined from Non-executable memory.")
	  end if			
	  return machine_func(M_DEFINE_C, {lib, routine_name, arg_types, return_type})
end function

--**
-- Call an external C, machine-code, or Euphoria DLL function by routine ID.
--
-- **Parameters:**
-- - `rid` (`integer`): C routine ID returned by `define_c_func()` (**not** `routine_id()`).
-- - `args` (`sequence`, default `{}`): Argument list matching the bound prototype.
--
-- **Returns:**
-- `object` — Return value converted according to the `return_type` passed to `define_c_func()`.
--
-- **Errors:**
-- Passing an invalid `rid` or mismatched arguments triggers a runtime error (or
-- native crash in C).
--
-- Fractional values passed for integer C parameters are truncated toward zero
-- (e.g. `5.9` → `5`, `-5.9` → `-5`).
--
-- **Example:**
-- ```euphoria
-- atom user32 = open_dll("user32.dll")
-- integer BeginPaint = define_c_func(user32, "BeginPaint",
--                                    {C_POINTER, C_POINTER}, C_POINTER)
-- atom hdc = c_func(BeginPaint, {hwnd, ps})
-- ```
--
-- **See Also:**
-- `c_proc()`, `define_c_func()`, `define_c_proc()`, `open_dll()`
-- <built-in> function c_func(integer rid, sequence args={})

--**
-- Call an external C, machine-code, or Euphoria DLL void procedure by routine ID.
--
-- **Parameters:**
-- - `rid` (`integer`): C routine ID returned by `define_c_proc()` (**not** `routine_id()`).
-- - `args` (`sequence`, default `{}`): Argument list matching the bound prototype.
--
-- **Errors:**
-- Passing an invalid `rid` or mismatched arguments triggers a runtime error (or
-- native crash in C).
--
-- Fractional values passed for integer C parameters are truncated toward zero.
--
-- **Example:**
-- ```euphoria
-- atom user32 = open_dll("user32.dll")
-- integer GetClientRect = define_c_proc(user32, "GetClientRect",
--                                       {C_POINTER, C_POINTER})
-- c_proc(GetClientRect, {hwnd, rect})
-- ```
--
-- **See Also:**
-- `c_func()`, `define_c_proc()`, `define_c_func()`, `open_dll()`
-- <built-in> procedure c_proc(integer rid, sequence args={})

constant M_CALL_BACK = 52

--**
-- Create a native C function-pointer callback that invokes a Euphoria routine.
--
-- **Parameters:**
-- - `id` (`object`): Either a `routine_id()` value, or `{'+', id}` on 32-bit
--   Windows to request the `cdecl` calling convention.
--
-- **Returns:**
-- `atom` — Executable native function pointer (32-bit or 64-bit, matching the
-- host architecture) suitable for passing to C APIs (e.g. `qsort`, Win32 window
-- procedures, signal handlers, or C library worker threads).
--
-- > [!WARNING]
-- > **32-bit Windows `cdecl` callbacks:** Default callbacks use `stdcall`. Pass
-- > `{'+', rid}` when a 32-bit Windows C API expects a `cdecl` callback. On Unix
-- > and 64-bit Windows, pass the plain `rid` integer.
--
-- > [!NOTE]
-- > **Foreign C-thread auto-attach:** Whenever `call_back()` registers a
-- > callback, Euphoria MT refreshes a baseline snapshot of module globals. If an
-- > external C thread (not created by `std/thread.e`) invokes that callback,
-- > the runtime automatically attaches a thread-local Euphoria state (TLS, heap,
-- > and isolated globals) so the callback executes safely without races.
--
-- > [!NOTE]
-- > **ARMv7 & ARM64 native trampolines:** Euphoria MT 1.0.0 uses dedicated
-- > native machine-code trampolines on `linux-arm` (92-byte ARMv7 AAPCS) and
-- > `linux-arm64` (88-byte AArch64), supporting full 0..9-argument forwarding.
--
-- Callbacks must be Euphoria functions (or types) accepting `0` to `9`
-- arguments. Declare parameters as `atom` unless tighter checks are intended.
-- If the C caller expects `void`, return `0`.
--
-- **See Also:**
-- `routine_id()`, `define_c_func()`, `define_c_proc()`, `std/thread.e`
public function call_back(object id)
		return machine_func(M_CALL_BACK, id)
end function

ifdef EU4_0 then
--**
-- @nodoc@
	public function sizeof(integer x)
		switch x with fallthru do
			case C_CHAR, C_BYTE, C_UCHAR, C_UBYTE then
				return 1
			case C_SHORT, C_WORD, C_USHORT then
				return 2
			-- In 4.0 everything is x86-32
			case E_OBJECT, E_ATOM, E_SEQUENCE, E_INTEGER then
			case C_INT, C_LONG, C_ULONG then
			case C_SIZE_T, C_POINTER, C_FLOAT then
				return 4
			case C_DOUBLE, C_DWORDLONG, C_LONGLONG then
				return 8
		end switch
	end function
end ifdef
