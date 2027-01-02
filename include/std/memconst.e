--****
-- # Memory Constants
--
-- Cross-platform memory page protection constants used with `allocate_protect()`
-- and safe-mode memory checks in `std/machine.e`.
--
-- - **Namespace:** `memconst`
-- - **Include:** `include std/memconst.e` (also publicly re-exported by `std/machine.e`)
-- - **Thread-Safety:** Thread-safe (immutable constant definitions)
-- - **Platforms:** Linux, Windows, macOS, BSD, ARM

namespace memconst

--****
-- ## OS Memory Protection Constants
--
-- These constant names match Microsoft's Windows Memory Protection constants.
-- On Unix platforms, they map to the corresponding POSIX `PROT_*` bitmasks
-- (`mmap()` / `mprotect()`).

ifdef WINDOWS then
--**
-- Allow execution of code in this page.
	public constant PAGE_EXECUTE = #10

--**
-- Allow reading or executing data in this page.
	public constant PAGE_EXECUTE_READ = #20

--**
-- Allow executing, reading, or writing in this page.
	public constant PAGE_EXECUTE_READWRITE = #40

--**
-- Allow executing or copy-on-write modifications in this page.
	public constant PAGE_EXECUTE_WRITECOPY = #80

--**
-- Allow copy-on-write modifications in this page.
	public constant PAGE_WRITECOPY = #08

--**
-- Allow reading or writing in this page.
	public constant PAGE_READWRITE = #04

--**
-- Allow read-only access to this page.
	public constant PAGE_READONLY = #02

--**
-- Disallow all access to this page.
	public constant PAGE_NOACCESS = #01

elsedef
                                                                                 
	constant
		PROT_EXEC = 4,
		PROT_READ = 1,
		PROT_WRITE = 2,
		PROT_NONE = 0

	public constant PAGE_EXECUTE = PROT_EXEC,
		PAGE_EXECUTE_READ = or_bits( PROT_READ, PROT_EXEC ),
		PAGE_EXECUTE_READWRITE = or_bits( PROT_READ, or_bits( PROT_EXEC, PROT_WRITE ) ),
		PAGE_EXECUTE_WRITECOPY = or_bits( PROT_READ, or_bits( PROT_EXEC, PROT_WRITE ) ),
		PAGE_WRITECOPY = or_bits( PROT_READ, PROT_WRITE ),
		PAGE_READWRITE = or_bits( PROT_READ, PROT_WRITE ),
		PAGE_READONLY = PROT_READ,
		PAGE_NOACCESS = PROT_NONE

end ifdef

--****
-- ## Standard Library Memory Protection Constants
--
-- Portable aliases with consistent names and semantics across all platforms
-- (their underlying numeric values differ between Windows and Unix). Used with
-- `allocate_protect()`.
--
-- > [!CAUTION]
-- > Avoid combining write and execute permissions (`PAGE_READ_WRITE_EXECUTE`)
-- > unless strictly required (e.g. JIT code generation). Writeable-and-executable
-- > pages weaken DEP/W^X defenses against code-injection exploits.

--**
-- Disallow all access to this page (alias for `PAGE_NOACCESS`).
--
-- **See Also:**
-- `allocate_protect()`, `PAGE_NOACCESS`
public constant PAGE_NONE = PAGE_NOACCESS

--**
-- Allow reading or executing data in this page (alias for `PAGE_EXECUTE_READ`).
--
-- **See Also:**
-- `allocate_protect()`, `PAGE_EXECUTE_READ`
public constant PAGE_READ_EXECUTE = PAGE_EXECUTE_READ

--**
-- Allow reading or writing in this page (alias for `PAGE_READWRITE`).
--
-- **See Also:**
-- `allocate_protect()`, `PAGE_READWRITE`
public constant PAGE_READ_WRITE = PAGE_READWRITE

--**
-- Allow read-only access to this page (alias for `PAGE_READONLY`).
--
-- **See Also:**
-- `allocate_protect()`, `PAGE_READONLY`
public constant PAGE_READ = PAGE_READONLY

--**
-- Allow reading, writing, or executing in this page (alias for `PAGE_EXECUTE_READWRITE`).
--
-- > [!WARNING]
-- > Prefer `allocate_code()` (`PAGE_EXECUTE`) instead of leaving pages both
-- > writable and executable.
--
-- **See Also:**
-- `allocate_protect()`, `allocate_code()`, `PAGE_EXECUTE_READWRITE`
public constant PAGE_READ_WRITE_EXECUTE = PAGE_EXECUTE_READWRITE

--**
-- Allow executing or copy-on-write modifications (alias for `PAGE_EXECUTE_WRITECOPY`).
--
-- **See Also:**
-- `allocate_protect()`, `PAGE_EXECUTE_WRITECOPY`
public constant PAGE_WRITE_EXECUTE_COPY = PAGE_EXECUTE_WRITECOPY 

--**
-- Allow copy-on-write modifications (alias for `PAGE_WRITECOPY`).
--
-- **See Also:**
-- `allocate_protect()`, `PAGE_WRITECOPY`
public constant PAGE_WRITE_COPY = PAGE_WRITECOPY



--**
-- @nodoc@
export constant MEMORY_PROTECTION = {
	PAGE_EXECUTE,
	PAGE_EXECUTE_READ,
	PAGE_EXECUTE_READWRITE,
	PAGE_EXECUTE_WRITECOPY,
	PAGE_WRITECOPY,
	PAGE_READWRITE,
	PAGE_READONLY,
	PAGE_NOACCESS
}

--**
-- @nodoc@
public type valid_memory_protection_constant( object x )
	return find( x, MEMORY_PROTECTION )
end type

--**
-- @nodoc@
export function test_read( valid_memory_protection_constant protection )
	-- does this protection allow for reading?
	ifdef UNIX then
		-- take advantage of the use of bit fields in UNIX for protections
		return and_bits(PROT_READ,protection) != 0
	elsedef
		return find( protection, { PAGE_EXECUTE_READ, PAGE_EXECUTE_READWRITE,  
				PAGE_READWRITE,	PAGE_READONLY } )
	end ifdef			
end function

--**
-- @nodoc@
export function test_write( valid_memory_protection_constant protection )
	-- does this protection allow for writing?
	ifdef UNIX then
		-- take advantage of the use of bit fields in UNIX for protections
		return and_bits(PROT_WRITE,protection) != 0
	elsedef
		return find( protection, { PAGE_EXECUTE_READWRITE,
				PAGE_EXECUTE_WRITECOPY,
			PAGE_WRITECOPY,
		PAGE_READWRITE})
	end ifdef
end function

--**
-- @nodoc@
export function test_exec( valid_memory_protection_constant protection )
	-- does this protection allow for executing?
	ifdef UNIX then
		-- take advantage of the use of bit fields in UNIX for protections
		return and_bits(PROT_EXEC,protection) != 0
	elsedef
		return find(protection,{PAGE_EXECUTE,
			PAGE_EXECUTE_READ,
			PAGE_EXECUTE_READWRITE,
			PAGE_EXECUTE_WRITECOPY})
	end ifdef
end function

--**
-- @nodoc@
export type valid_wordsize( object i )
	return find(i, {1,2,4})
end type

--**
-- @nodoc@
export integer DEP_really_works = 0
--**
-- @nodoc@
export integer use_DEP = 1

--**
-- @nodoc@
-- Windows constants
export constant MEM_COMMIT = #1000,
		MEM_RESERVE = #2000,
		MEM_RESET = #80000,
		MEM_RELEASE = #8000

--**
-- @nodoc@
export integer FREE_RID		

--**
-- @nodoc@
public enum A_READ = 1, A_WRITE = 2, A_EXECUTE = 3

--**
-- @nodoc@
export constant
        M_ALLOC = 16,
        M_FREE = 17

--**
-- @nodoc@
export atom kernel_dll, memDLL_id, 
	VirtualAlloc_rid, VirtualLock_rid, VirtualUnlock_rid,
	VirtualProtect_rid, GetLastError_rid, GetSystemInfo_rid
