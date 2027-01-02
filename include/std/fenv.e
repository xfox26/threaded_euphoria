--****
-- # Floating-Point Environment
--
-- Inspect, clear, and raise IEEE-754 floating-point exception status flags.
-- Under Euphoria MT, operations delegate directly to the built-in C runtime
-- (`M_FENV = 357`) instead of dynamically loading `libm`/MSVCRT.
--
-- - **Namespace:** `fenv` (default file namespace)
-- - **Include:** `include std/fenv.e`
-- - **Thread-Safety:** Isolated per thread (floating-point exception flags are thread-local)
-- - **Platforms:** Linux, Windows
--
-- > [!NOTE]
-- > IEEE-754 floating-point environment state (exception flags and hardware rounding
-- > modes) is **per-thread**. Clearing, raising, or testing flags in one OS thread
-- > never affects another thread. Floating-point precision also varies by architecture:
-- > 64-bit x86-64 uses 80-bit x87 extended precision (`long double`), 32-bit builds
-- > use 64-bit IEEE-754 `double`, and ARM64 uses `double`/`binary128` depending on ABI.

include std/dll.e
include std/utils.e

ifdef EUMT then
	constant EU_M_FENV = 357
	constant libm = 0
	constant feclearexcept = -1
	constant feraiseexcept = -1
	constant fetestexcept = -1
elsedef
	-- true if running wine
	constant wine = not equal(getenv("WINELOADERNOEXEC"),-1)
	constant libm = iff(wine, 0, open_dll({"libm.so.6", "libm.so", "msvcr120.dll", "ucrtbase.dll"}))
	constant feclearexcept = iff(wine, -1, define_c_func(libm, "feclearexcept", {C_INT}, C_INT))
	constant feraiseexcept = iff(wine, -1, define_c_func(libm, "feraiseexcept", {C_INT}, C_INT))
	constant fetestexcept = iff(wine, -1, define_c_func(libm, "fetestexcept", {C_INT}, C_INT))
end ifdef

--****
-- ## Types and Exception Flag Constants

--**
-- Type validating a sequence of floating-point exception flag characters.
--
-- Each element must be one of `'u'` (`FE_UNDERFLOW`), `'o'` (`FE_OVERFLOW`),
-- `'z'` (`FE_DIVBYZERO`), `'e'` (`FE_INEXACT`), or `'i'` (`FE_INVALID`).
--
-- **See Also:**
-- `FE_ALL_EXCEPT`, `clear()`, `raise()`, `test()`
public type fexcept_t(object s)
    if atom(s) then
    	return 0
    end if
    for i = 1 to length(s) do
    	integer ef = s[i]
    	if find(ef, "uozei") = 0 then
    		return 0
    	end if
    end for
    return 1
end type

--**
-- Inexact result exception flag (`'e'`). Also groups `FE_DIVBYZERO`, `FE_UNDERFLOW`,
-- `FE_OVERFLOW`, `FE_INVALID`, and `FE_ALL_EXCEPT`.
public constant FE_INEXACT = 'e',
	--** Division by zero exception flag (`'z'`).
	 FE_DIVBYZERO = 'z',
	--** Floating-point underflow exception flag (`'u'`).
	 FE_UNDERFLOW = 'u',
	--** Floating-point overflow exception flag (`'o'`).
	 FE_OVERFLOW  = 'o',
	--** Invalid floating-point operation exception flag (`'i'`).
	 FE_INVALID   = 'i',
	--** Sequence containing all five standard exception flags (`"eiouz"`).
	 FE_ALL_EXCEPT = "eiouz"

ifdef EUMT then
        -- Normalized platform-independent bitmask matching M_FENV (357)
        type enum c_fe by *2
                C_FE_INVALID = 1,
                C_FE_DIVBYZERO = 2,
                C_FE_OVERFLOW = 4,
                C_FE_UNDERFLOW = 8,
                C_FE_INEXACT = 16
        end type
elsifdef ARM or ARM64 then
        type enum c_fe by *2
                C_FE_INVALID = 1,
                C_FE_DIVBYZERO = 2,
                C_FE_OVERFLOW = 4,
                C_FE_UNDERFLOW = 8,
                C_FE_INEXACT= 16
        end type
elsedef
        type enum c_fe by *2
                C_FE_INVALID,
                C_FE_DIVBYZERO = 4,
                C_FE_OVERFLOW,
                C_FE_UNDERFLOW,
                C_FE_INEXACT
        end type
end ifdef

sequence conv_table = repeat(0, 'z')
conv_table[FE_INEXACT] = C_FE_INEXACT
conv_table[FE_DIVBYZERO] = C_FE_DIVBYZERO
conv_table[FE_OVERFLOW] = C_FE_OVERFLOW
conv_table[FE_UNDERFLOW] = C_FE_UNDERFLOW
conv_table[FE_INVALID] = C_FE_INVALID

sequence rev = repeat(0, C_FE_INEXACT)
rev[C_FE_INEXACT]   = FE_INEXACT
rev[C_FE_DIVBYZERO] = FE_DIVBYZERO
rev[C_FE_OVERFLOW]  = FE_OVERFLOW
rev[C_FE_UNDERFLOW] = FE_UNDERFLOW
rev[C_FE_INVALID]   = FE_INVALID


function e_to_c(fexcept_t ee)
-- convert our sequence style flag set to
-- the C bitwise combo set.function conv(fexcept_t ee)
	integer ce = 0
	for i = 1 to length(ee) do
		ce = or_bits(ce, conv_table[ee[i]])
	end for
	return ce
end function

-- convert the C bitwise combo set to
-- our sequence style flag set.
function c_to_e(integer ce)
	sequence ee = {}
	integer i = 1
	while i <= C_FE_INEXACT do
		if and_bits(ce, i) = i then
			ee = append(ee, rev[i])
		end if
		i *= 2
	end while
	return ee
end function

--****
-- ## Routines

--**
-- Clear one or more floating-point exception flags for the calling thread.
--
-- **Parameters:**
-- - `e_p` (`object`): A single `FE_*` character constant (e.g. `FE_OVERFLOW`) or
--   a `fexcept_t` sequence of flags (e.g. `FE_ALL_EXCEPT`).
--
-- **Returns:**
-- `integer` — `0` on success, or non-zero (`-1` if unavailable on legacy fallback builds).
--
-- **Example:**
-- ```euphoria
-- include std/fenv.e as fenv
--
-- fenv:clear(FE_ALL_EXCEPT)
-- ```
--
-- **See Also:**
-- `raise()`, `test()`, `FE_ALL_EXCEPT`, `std/scinot.e`
public function clear(object e_p)
	fexcept_t ee
	if integer(e_p) then
		ee = {e_p}
	else
		ee = e_p
	end if
	ifdef EUMT then
		return machine_func(EU_M_FENV, {0, e_to_c(ee)})
	elsedef
		if feclearexcept != -1 then
			return c_func(feclearexcept, {e_to_c(ee)})
		else
			return -1
		end if
	end ifdef
end function

--**
-- Raise one or more floating-point exception flags for the calling thread.
--
-- **Parameters:**
-- - `e_p` (`object`): A single `FE_*` character constant or a `fexcept_t` sequence of flags.
--
-- **Returns:**
-- `integer` — `0` on success, or non-zero (`-1` if unavailable on legacy fallback builds).
--
-- **Example:**
-- ```euphoria
-- include std/fenv.e as fenv
--
-- fenv:raise(FE_OVERFLOW)
-- ```
--
-- **See Also:**
-- `clear()`, `test()`, `FE_ALL_EXCEPT`, `std/scinot.e`
public function raise(object e_p)
	fexcept_t ee
	if integer(e_p) then
		ee = {e_p}
	else
		ee = e_p
	end if
	ifdef EUMT then
		return machine_func(EU_M_FENV, {1, e_to_c(ee)})
	elsedef
		if feraiseexcept = -1 then
			return -1
		end if
		return c_func(feraiseexcept, {e_to_c(ee)})
	end ifdef
end function


--**
-- Test which of the specified floating-point exception flags are currently set
-- in the calling thread.
--
-- **Parameters:**
-- - `e_p` (`object`): A single `FE_*` character constant or a `fexcept_t` sequence of flags.
--
-- **Returns:**
-- `object` — If `e_p` is an `integer`, returns the raw C bitmask (`integer`, `0` if
-- unset, non-zero if set). If `e_p` is a `sequence`, returns a `sequence` of the
-- `FE_*` flag characters that are currently set.
--
-- **Example:**
-- ```euphoria
-- include std/fenv.e as fenv
--
-- fenv:clear(FE_ALL_EXCEPT)
-- fenv:raise(FE_INEXACT)
-- sequence active = fenv:test(FE_ALL_EXCEPT) -- "e"
-- ```
--
-- **See Also:**
-- `clear()`, `raise()`, `FE_ALL_EXCEPT`, `fexcept_t`
public function test(object e_p)
	fexcept_t ee
	if integer(e_p) then
		ee = {e_p}
	else
		ee = e_p
	end if
	integer ce
	ifdef EUMT then
		ce = machine_func(EU_M_FENV, {2, e_to_c(ee)})
	elsedef
		if fetestexcept = -1 then
			return 0
		end if
		ce = c_func(fetestexcept, {e_to_c(ee)})
	end ifdef
	sequence ans = c_to_e(ce)
	if integer(e_p) then
		return ce
	end if
	return ans
end function
	 
	 
	 
    	
