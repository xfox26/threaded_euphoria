-- (c) Copyright - See License.txt
ifdef ETYPE_CHECK then
	with type_check
elsedef
	without type_check
end ifdef

include std/convert.e
include std/dll.e
include std/fenv.e as fenv
include std/mathcons.e
--****
-- # Scientific Notation Parsing
--
-- Convert scientific-notation decimal strings (e.g. `"3.1415e-2"`, `"-9.0E+3"`)
-- into Euphoria atoms or raw IEEE-754 floating-point byte sequences.
--
-- - **Namespace:** `scinot` (default file namespace)
-- - **Include:** `include std/scinot.e`
-- - **Thread-Safety:** Thread-safe (pure stateless parsing; `fenv` flags are per-thread)
--
-- Under Euphoria MT, `scientific_to_atom()` and `scientific_to_float()` delegate
-- directly to the built-in C parser (`M_PARSE_SCINOT = 356`, using native
-- `strtold`/`strtod` with full platform precision including IEEE-754 `binary128`
-- on `linux-arm64`), while keeping the pure-Euphoria fallback for older bootstrap builds.
--
-- > [!NOTE]
-- > Scientific-notation parsing converts decimal strings to **fixed-precision binary
-- > floating-point** atoms — **not** arbitrary-precision decimals. Precision depends
-- > on the target format and architecture:
-- > - `DOUBLE` (64-bit IEEE-754, native on 32-bit builds): ~15–17 decimal digits
-- >   (magnitude ~`4.94e-324` to `1.80e+308`).
-- > - `EXTENDED` (native on 64-bit builds): 80-bit x87 `long double` (~19–21 decimal
-- >   digits) on x86-64, or `binary128` on `linux-arm64`.
-- >
-- > For exact arbitrary-precision decimal arithmetic (e.g. financial calculations),
-- > keep values as scaled integers or use a dedicated decimal/bignum representation.
--
-- ### Valid Input Format
--
-- Optional sign (`+`/`-`), digits (with optional decimal point), `'e'` or `'E'`,
-- optional exponent sign (`+`/`-`), and integer exponent, with no whitespace:
--
-- ```text
-- 1e0
-- 3.1415e-2
-- -9.0E+3
-- ```

--****
-- ## Floating Point Types

public enum type floating_point
	--** Use the platform's native atom format (`DOUBLE` on 32-bit, `EXTENDED` on 64-bit).
	NATIVE,
	--** IEEE-754 64-bit `double` floating-point format.
	DOUBLE,
	--** Extended floating-point format (80-bit x87 on x86-64, `binary128` on `linux-arm64`).
	EXTENDED
end type

integer NATIVE_FORMAT

ifdef EU4_0 then
	NATIVE_FORMAT = DOUBLE
elsedef
	if sizeof( C_POINTER ) = 4 then
		NATIVE_FORMAT = DOUBLE
	else
		NATIVE_FORMAT = EXTENDED
	end if
end ifdef

-- taken from misc.e to avoid including
function reverse(sequence s)
-- reverse the top-level elements of a sequence.
-- Thanks to Hawke' for helping to make this run faster.
	integer lower, n, n2
	sequence t
	
	n = length(s)
	n2 = floor(n/2)+1
	t = repeat(0, n)
	lower = 1
	for upper = n to n2 by -1 do
		t[upper] = s[lower]
		t[lower] = s[upper]
		lower += 1
	end for
	return t
end function


function carry( sequence a, integer radix )
	atom q, r, b, rmax, i
	rmax = radix - 1
	i = 1
	while i <= length(a) do
		b = a[i]
		if b > rmax then
			q = floor( b / radix )
			r = remainder( b, radix )
			a[i] = r
			if i = length(a) then
				a &= 0
			end if
			a[i+1] += q
		end if
		i += 1
	end while
	
	return a
end function

function add( sequence a, sequence b )
	
	if length(a) < length(b) then
		a &= repeat( 0, length(b) - length(a) )
	elsif length(b) < length(a) then
		b &= repeat( 0, length(a) - length(b) )
	end if
	
	return a + b
	
end function

function borrow( sequence a, integer radix )
	for i = length(a) to 2 by -1 do
		if a[i] < 0 then
			a[i] += radix
			a[i-1] -= 1
		end if
	end for
	return a
end function

--****
-- ## Routines

--**
-- Convert a sequence of bits (each element `0` or `1`) into a sequence of bytes.
--
-- **Parameters:**
-- - `bits` (`sequence`): Bit sequence (padded with trailing zeroes to a multiple of 8).
--
-- **Returns:**
-- `sequence` — Sequence of 8-bit integer byte values (`0..255`).
--
-- **See Also:**
-- `bytes_to_bits()`, `convert:bits_to_int()`
public function bits_to_bytes( sequence bits )
	sequence bytes
	integer r
	r = remainder( length(bits), 8 )
	if r  then
		bits &= repeat( 0, 8 - r )
	end if
	
	bytes = {}
	for i = 1 to length(bits) by 8 do
		bytes &= bits_to_int( bits[i..i+7] )
	end for
	return bytes
end function

--**
-- Convert a sequence of bytes (`0..255`) into a sequence of bits (`0` or `1`).
--
-- **Parameters:**
-- - `bytes` (`sequence`): Byte values in the range `0..255`.
--
-- **Returns:**
-- `sequence` — Expanded bit sequence (`8 * length(bytes)` elements).
--
-- **See Also:**
-- `bits_to_bytes()`, `convert:int_to_bits()`
public  function bytes_to_bits( sequence bytes )
	sequence bits
	bits = {}
	for i = 1 to length(bytes) do
		bits &= int_to_bits( bytes[i], 8 )
	end for
	
	return bits
end function

function convert_radix( sequence number, integer from_radix, integer to_radix )
	sequence target, base
	
	base = {1}
	target = {0}
	for i = 1 to length(number) do
		target = carry( add( base * number[i], target ), to_radix )
		base *= from_radix
		base = carry( base, to_radix )
	end for
	
	return target
end function

function half( sequence decimal )
	sequence quotient
	atom q, Q
	
	quotient = repeat( 0, length(decimal) )
	for i = 1 to length( decimal ) do
		q = decimal[i] / 2
		Q = floor( q )
		quotient[i] +=  Q
		
		if q != Q then
			if length(quotient) = i then
				quotient &= 0
			end if
			quotient[i+1] += 5
		end if
	end for
	return reverse( carry( reverse( quotient ), 10 ) )
end function

function first_non_zero( sequence s )
	for i = 1 to length(s) do
		if  s[i] then
			return i
		end if
	end for
	return 0
end function

function decimals_to_bits( sequence decimals, integer size )
	sequence sub, bits
	integer bit, assigned
	sub = {5}
	bits = repeat( 0, size )
	bit = 1
	assigned = 0

	-- Check for the simple case of zero. It must be guaranteed that no element of decimals
	-- is itself negative when this function is called and that its length is less than size+2.
	if compare(decimals, bits) > 0 then 

		while (not assigned) or (bit < find( 1, bits ) + size + 1)  do
			if compare( sub, decimals ) <= 0 then
				assigned = 1
				if length( bits ) < bit then
					bits &= repeat( 0, bit - length(bits)) 
				end if
				
				bits[bit] += 1
				decimals = borrow( add( decimals, -sub ), 10 )
			end if
			sub = half( sub )
			
			bit += 1
		end while

	end if	
	return reverse(bits)
end function

function string_to_int( sequence s )
	integer int
	int = 0
	for i = 1 to length(s) do
		int *= 10
		int += s[i] - '0'
	end for
	return int
end function

function trim_bits( sequence bits )
		while length(bits) and not bits[$] do
			bits = remove( bits, length( bits ) )
		end while
		return bits
end function

constant
	DOUBLE_SIGNIFICAND   =    52,
	DOUBLE_EXPONENT      =    11,
	DOUBLE_MIN_EXP       = -1023,
	DOUBLE_EXP_BIAS      =  1023,
	DOUBLE_MAX_EXP       =  1023,
	
	EXTENDED_SIGNIFICAND =     64,
	EXTENDED_EXPONENT    =     15,
	EXTENDED_MIN_EXP     = -16382,
	EXTENDED_EXP_BIAS    =  16383,
	EXTENDED_MAX_EXP     =  16384,
	-- not sure about this one.
	$


--**
-- Parse a scientific-notation string into raw IEEE-754 floating-point bytes.
--
-- **Parameters:**
-- - `s` (`sequence`): Scientific-notation string (e.g. `"1.23E4"`).
-- - `fp` (`floating_point`, default `NATIVE`): Target binary format:
--   - `NATIVE`: Platform native (`DOUBLE` on 32-bit, `EXTENDED` on 64-bit).
--   - `DOUBLE`: 64-bit IEEE-754 `double` (8 bytes).
--   - `EXTENDED`: 80-bit x87 extended float (10 bytes; platform `long double`).
--
-- **Returns:**
-- `sequence` — Raw byte sequence suitable for `float64_to_atom()` or `float80_to_atom()`.
--
-- **Note:**
-- Under Euphoria MT, overflow/underflow handling follows the C runtime `strtod`/`strtold`
-- and sets per-thread floating-point exception flags visible via `std/fenv.e`.
--
-- **See Also:**
-- `scientific_to_atom()`, `convert:float64_to_atom()`, `convert:float80_to_atom()`, `std/fenv.e`
public  function scientific_to_float( sequence s, floating_point fp = NATIVE )
	ifdef EUMT then
		if fp = NATIVE then
			fp = NATIVE_FORMAT
		end if
		if fp = DOUBLE then
			return atom_to_float64( machine_func(356, {s, 1}) )
		elsif fp = EXTENDED then
			return atom_to_float80( machine_func(356, {s, 2}) )
		end if
	end ifdef
	integer dp, e, exp
	sequence int_bits, frac_bits, mbits, ebits, sbits
	
	integer significand, exponent, min_exp, exp_bias, max_exp
	
	-- if true, this number might evaluate to zero although the user wrote a non-zero matissa
	integer almost_nothing = 0
	-- if true, the mbits has overflowed and we need to adjust exp
	integer carried = 0
	
	
	if fp = NATIVE then
		fp = NATIVE_FORMAT
	end if
	if fp = DOUBLE then
		significand = DOUBLE_SIGNIFICAND   --    52,
		exponent    = DOUBLE_EXPONENT      --    11,
		min_exp     = DOUBLE_MIN_EXP       -- -1023,
		exp_bias    = DOUBLE_EXP_BIAS      --  1023,
		max_exp     = DOUBLE_MAX_EXP       --  1023,
		
	elsif fp = EXTENDED then
		significand = EXTENDED_SIGNIFICAND
		exponent    = EXTENDED_EXPONENT
		min_exp     = EXTENDED_MIN_EXP
		exp_bias    = EXTENDED_EXP_BIAS
		max_exp     = EXTENDED_MAX_EXP
	end if
	integer base10_ceiling = floor((exponent+1+max_exp) * log(2) / log(10))
	integer base10_floor   = floor((min_exp+1-significand)*log(2)/log(10))
	
	-- Determine if negative or positive
	if s[1] = '-' then
		sbits = {1}
		s = remove( s, 1 )
	else
		sbits = {0}
		if s[1] = '+' then
			s = remove( s, 1 )
		end if
	end if
	
	-- find the decimal point (if exists) and the exponent
	dp = find('.', s)
	e = find( 'e', s )
	if not e then
		e = find('E', s )
	end if
	
	-- calculate the exponent
	exp = 0
	if s[e+1] = '-' then
		exp -= string_to_int( s[e+2..$] )
	else

		if s[e+1] = '+' then
			exp += string_to_int( s[e+2..$] )
		else
			exp += string_to_int( s[e+1..$] )
		end if
	end if
	
	if dp then
		-- remove the decimal point
		s = remove( s, dp )
		e -= 1
		
		-- Adjust the exponent, because we moved the decimal point:
		exp -= e - dp
	end if
	
	-- We split the integral and fractional parts, because they have to be
	-- calculated differently.
	
	-- strip off leading zeroes on the significand
	integer zx = 1
	while zx < length(s) and s[zx] = '0' do
		zx += 1
	end while
	if length(s) then
		s = remove( s, 1, zx-1)
		e -= zx-1
	end if
	
	s = s[1..e-1] - '0'
	
	-- If LHS only consists of zeros, then return zero.
	if not find(0, s = 0) then
		if fp = DOUBLE then
			return atom_to_float64(0)
		elsif fp = EXTENDED then
			return atom_to_float80(0)
		end if
	end if
	
	if exp + length(s) - 1 > base10_ceiling then
		-- make inf or -inf
		fenv:raise(fenv:FE_OVERFLOW)
		
		atom inf = PINF
		if equal( sbits, {1} ) then
			inf = MINF
		end if
		
		if fp = DOUBLE then
			return atom_to_float64( inf )
		else
			return atom_to_float80( inf )
		end if
		
	elsif exp + length(s) - 1 < base10_floor then
		-- make 0
		fenv:raise(FE_UNDERFLOW)
		if fp = DOUBLE then
			return atom_to_float64( 0 )
		else
			return atom_to_float80( 0 )
		end if
	elsif exp >= 0 then
		-- We have a large exponent, so it's all integral.  Pad it to account for 
		-- the positive exponent.
		int_bits = trim_bits( bytes_to_bits( convert_radix( repeat( 0, exp ) & reverse( s ), 10, #100 ) ) )
		frac_bits = {}
	elsif -exp > length(s) then
			-- all fractional
			int_bits = {}
			frac_bits = decimals_to_bits( repeat( 0, -exp-length(s) ) & s, significand ) 
		
	else
			-- some int, some frac
			int_bits = trim_bits( bytes_to_bits( convert_radix( reverse( s[1..$+exp] ), 10, #100 ) ) )
			frac_bits =  decimals_to_bits( s[$+exp+1..$], significand )
	end if
	
	if length(int_bits) > significand then
		-- Can disregard the fractional component, because the integral 
		-- component takes up all of the precision for which we have room.
		if fp = DOUBLE then
			-- the first 1 is implicit in a double
			mbits = int_bits[$-significand..$-1]
		else
			-- EXTENDED precision floats don't have an implicit bit
			mbits = int_bits[$-significand+1..$]
		end if
		
		if length(int_bits) > significand + 1 and int_bits[$-(significand+1)] then
			-- If the first bit that missed the precision is '1', then round up
			mbits[1] += 1
			mbits = carry( mbits, 2 )
			if length(mbits) = significand+1 then
				-- this only happens if mbits is now: { 0, 0, ..., 0, 0, 1 }
				-- and is heavy one because it was    { 1, 1, ....,1, 1 }
				--    1.000000000000 (implicit 1)
				-- +  0.111111111111 (mbits before)
				--    0.000000000001 (value to round off the number)
				--    --------------
				-- + 10.000000000000 (implicit 1)
				--    0.000000000000 (new mbits)
				if fp = DOUBLE then
					-- When fp is DOUBLE, mbits should be 52 zeroes and it so 
					-- happens mbits[1..$-1] is just that.
					mbits = mbits[1..$-1]
				elsif fp = EXTENDED then
					mbits = mbits[2..$]
				end if
				-- set carried flag so we increment exp later.
				carried = 1
			end if
		end if
		exp = length(int_bits)-1
			
	else
		if length(int_bits) then
			-- both fractional and integral
			exp = length(int_bits)-1
			
		else
			-- fractional only
			exp = - find( 1, reverse( frac_bits ) )
			if exp < min_exp then
				-- min_exp is the smallest exponent possible, so we may have to lose
				-- some precision.
				exp = min_exp
			end if
			
			if exp then
				-- Truncate it based on the exponent.
				frac_bits = remove( frac_bits, length(frac_bits) + exp + 2, length( frac_bits ) )
			end if
			
		end if
		
		-- Now we combine the integral and fracional parts, and pad them
		-- just to make the slice easier.
		mbits = frac_bits & int_bits
		mbits = repeat( 0, significand + 1 ) & mbits
			
		integer mbits_len = length(mbits)
		if exp > min_exp then
			-- normalized
			if mbits[$-(significand+1)] then
				-- If the first bit that missed the precision is '1', then round up
				mbits[$-significand] += 1
				mbits = carry( mbits, 2 )
				if length(mbits) = mbits_len + 1 then
					carried = 1
				end if
			end if
			if fp = DOUBLE then
				-- the first 1 is implicit in a double
				mbits = mbits[$-significand..$-1]
			else
				-- EXTENDED precision floats don't have an implicit bit
				mbits = remove( mbits, 1, length(mbits) - significand )
			end if
		else
			-- denormalized
			if mbits[$-significand] then
				-- If the first bit that missed the precision is '1', then round up
				mbits[$-significand] += 1
				mbits = carry( mbits, 2 )
				if length(mbits) = mbits_len + 1 then
					carried = 1
				end if
			end if
			mbits = remove( mbits, 1, length(mbits) - significand )
		end if
			
	end if
	
	exp += carried
	
	if exp > max_exp then
		-- we have exceeded exp's legal values for real numbers
		-- meaning that we cannot represent this number being parsed
		-- set to inf or -inf and raise an overflow floating point exception.
		-- This value is a special value for infinity.
		exp   = max_exp+1
		mbits = repeat(0, significand)
		fenv:raise(fenv:FE_OVERFLOW)
	end if

	-- Add the IEEE 754 specified exponent bias and turn it into bits
	ebits = int_to_bits( exp + exp_bias, exponent )
	
	if almost_nothing and not find(1, mbits & ebits) then
		-- the user wrote a non-zero value but in the end it is evaluated as 0.
		-- ebits is only all 0, in the subnormal or 0 cases
		-- mbits is only all 0, in the case of 0.
		-- but the case of 0 is handled about 120 lines above, so this 
		-- non-zero number when parsed turns out to be too small for EUPHORIA.
		fenv:raise(fenv:FE_UNDERFLOW)
	end if
	
	-- Combine everything and convert to bytes (float64 or float80)
	return bits_to_bytes( mbits & ebits & sbits )
end function

--**
-- Parse a scientific-notation string and return it as a Euphoria `atom`.
--
-- **Parameters:**
-- - `s` (`sequence`): Scientific-notation string (e.g. `"1.23E4"`).
-- - `fp` (`floating_point`, default `NATIVE`): Requested parsing precision:
--   - `NATIVE`: Platform native format.
--   - `DOUBLE`: 64-bit IEEE-754 `double`.
--   - `EXTENDED`: Extended floating point (80-bit x87 on x86-64, `binary128` on `linux-arm64`).
--
-- **Returns:**
-- `atom` — Parsed floating-point value rounded to the requested binary precision.
--
-- **Example:**
-- ```euphoria
-- include std/scinot.e
--
-- atom a = scientific_to_atom("3.1415e-2") -- 0.031415
-- ```
--
-- **See Also:**
-- `scientific_to_float()`, `convert:to_number()`, `std/fenv.e`, `std/mathcons.e`
public  function scientific_to_atom( sequence s, floating_point fp = NATIVE )
	ifdef EUMT then
		integer mode = 0
		if fp = DOUBLE then
			mode = 1
		elsif fp = EXTENDED then
			mode = 2
		end if
		return machine_func(356, {s, mode})
	elsedef
		if fp = NATIVE then
			fp = NATIVE_FORMAT
		end if
		sequence float = scientific_to_float( s, fp )
		if fp = DOUBLE then
			return float64_to_atom( float )
		elsif fp = EXTENDED then
			return float80_to_atom( float )
		end if
	end ifdef
end function



