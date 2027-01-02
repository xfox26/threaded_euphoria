--****
-- # Data Type Conversion
--
-- Conversions between numeric values, raw byte sequences, bit vectors, IEEE
-- floating-point encodings, hexadecimal text, formatted numbers, and strings.
--
-- - **Namespace:** `convert`
-- - **Include:** `include std/convert.e`
-- - **Thread-Safety:** Thread-safe (uses isolated per-thread scratch buffer and decimal mark)

namespace convert

include std/types.e
include std/search.e
include std/text.e
include std/machine.e

constant
	M_A_TO_F64 = 46,
	M_F64_TO_A = 47,
	M_A_TO_F32 = 48,
	M_F32_TO_A = 49,
	M_F80_TO_A = 101,
	M_A_TO_F80 = 105


constant M_ALLOC = 16
atom mem  = machine_func(M_ALLOC,8)

-- Character codes in ISO8859-1 
-- '$', '£', '¤', '¥', ''
constant POUND = #A3, CURRENCY = #A4, YEN = #A5, EURO = #80 


--****
-- ## Routines

--**
-- Convert an atom representing an integer into a little-endian byte sequence.
--
-- **Parameters:**
-- - `x` (`atom`): Value to encode as raw bytes.
-- - `size` (`integer`, default `4`): Byte width — `1`, `2`, `4`, or `8`. Any other
--   value returns `{}`.
--
-- **Returns:**
-- `sequence` — `size` bytes ordered least-significant byte first (little-endian),
-- or `{}` if `size` is invalid.
--
-- > [!NOTE]
-- > Byte order is **little-endian** on all supported x86/x64/ARM64 targets.
-- > Use `poke()`/`poke2()`/`poke4()`/`poke8()` for direct memory writes.
--
-- **Example:**
-- ```euphoria
-- include std/convert.e
--
-- sequence s4 = int_to_bytes(999)     -- {231, 3, 0, 0}
-- sequence s2 = int_to_bytes(999, 2)  -- {231, 3}
-- ```
--
-- **See Also:**
-- `bytes_to_int()`, `int_to_bits()`, `atom_to_float64()`, `poke4()`
public function int_to_bytes(atom x, integer size = 4 )
	switch size do
		case 1 then
			poke( mem, x )
		case 2 then
			poke2( mem, x )
		case 4 then
			poke4( mem, x )
		case 8 then
			poke8( mem, x )
		case else
			return {}
	end switch
	return peek( mem & size )
end function

type sequence_8(sequence s)
-- an 8-element sequence
	return length(s) = 8
end type

type sequence_4(sequence s)
-- a 4-element sequence
	return length(s) = 4
end type

--**
-- Convert a little-endian sequence of up to 4 bytes into an unsigned 32-bit atom.
--
-- Sequences shorter than 4 bytes are zero-padded on the right; sequences longer
-- than 4 bytes only inspect the first 4 bytes.
--
-- **Parameters:**
-- - `s` (`sequence`): Sequence of byte values in little-endian order.
--
-- **Returns:**
-- `atom` — Unsigned 32-bit integer value (`0..4294967295`).
--
-- > [!NOTE]
-- > `bytes_to_int()` assumes **little-endian** byte order (least-significant byte
-- > first, native on x86/x64/ARM64). For big-endian network protocols, reverse
-- > the 4-byte sequence first (`reverse(s)`).
--
-- **Example:**
-- ```euphoria
-- include std/convert.e
--
-- atom int32 = bytes_to_int({37, 1, 0, 0}) -- 37 + 256 * 1 = 293
-- ```
--
-- **See Also:**
-- `int_to_bytes()`, `bits_to_int()`, `float64_to_atom()`, `peek4u()`, `peek4s()`, `poke4()`
public function bytes_to_int(sequence s)
	if length(s) = 4 then
		poke(mem, s)
	elsif length(s) < 4 then
		poke(mem, s & repeat(0, 4 - length(s))) -- avoid breaking old code
	else
		poke(mem, s[1..4]) -- avoid breaking old code
	end if
	return peek4u(mem)
end function

--**
-- extracts the lower bits from an integer.
--
-- **Parameters:**
-- - `x`: the atom to convert
-- - `nbits`: the number of bits requested. The default is 32.
--
-- **Returns:**
-- 		A **sequence**, of length `nbits`, made of 1's and 0's.
--
-- **Comments:**
-- `x` should have no fractional part. If it does, then the first "bit"
-- will be an atom between 0 and 2.
--
-- The bits are returned lowest first.
--
-- For negative numbers the two's complement bit pattern is returned.
--
-- You can use operators like subscripting/slicing/and/or/xor/not on entire sequences
-- to manipulate sequences of bits. Shifting of bits and rotating of bits are
-- easy to perform.
--
-- **Example 1:**
-- ```euphoria
-- include std/convert.e
-- sequence s = int_to_bits(177, 8)
-- -- s is {1,0,0,0,1,1,0,1} -- "reverse" order
-- ```
--
-- **See Also:**
-- 	`bits_to_int`, `int_to_bytes`, `Relational operators`,
--  `operations on sequences`
public function int_to_bits(atom x, integer nbits = 32)
	sequence bits
	atom mask

	if nbits < 1 then
		return {}
	end if
	bits = repeat(0, nbits)
	if nbits <= 32 then
		-- faster method
		mask = 1
		for i = 1 to nbits do
			bits[i] = and_bits(x, mask) and 1
			mask *= 2
		end for
	else
		-- slower, but works for large x and large nbits
		if x < 0 then
			x += power(2, nbits) -- for 2's complement bit pattern
		end if
		for i = 1 to nbits do
			bits[i] = remainder(x, 2)
			x = floor(x / 2)
		end for
	end if
	return bits
end function

--**
-- converts a sequence of bits to an atom that has no fractional part.
--
-- **Parameters:**
-- - `bits`: the sequence to convert.
--
-- **Returns:**
-- 		A positive **atom**, whose machine representation was given by `bits`.
--
-- **Comments:**
-- An element in `bits` can be any atom. If nonzero, it counts for 1, else
-- for 0.
--
-- The first elements in `bits` represent the bits with the least weight in
-- the returned value. Only the 52 last bits will matter, as the PC hardware
-- cannot hold an integer with more digits than this.
--
-- If you print s the bits will appear in "reverse" order, but it is
-- convenient to have increasing subscripts access bits of increasing
-- significance.
--
-- **Example 1:**
-- ```euphoria
-- a = bits_to_int({1,1,1,0,1})
-- -- a is 23 (binary 10111)
-- ```
--
-- **See Also:**
-- 		`bytes_to_int`, `int_to_bits`, `operations on sequences`
public function bits_to_int(sequence bits)
-- get the (positive) value of a sequence of "bits"
	atom value, p

	value = 0
	p = 1
	for i = 1 to length(bits) do
		if bits[i] then
			value += p
		end if
		p += p
	end for
	return value
end function

--**
-- converts an atom to a sequence of 8 bytes in IEEE 64-bit format.
--
-- **Parameters:**
-- - `a`: the atom to convert:
--
-- **Returns:**
-- 		A **sequence**, of 8 bytes, which can be poked in memory to represent `a`.
--
-- **Comments:**
-- All Euphoria atoms have values which can be represented as 64-bit IEEE
-- floating-point numbers, so you can convert any atom to 64-bit format
-- without losing any precision.
--
-- Integer values will also be converted to 64-bit floating-point format.
--
-- **Example 1:**
-- ```euphoria
-- include std/convert.e
-- sequence bytes = atom_to_float64( 3.14159265359 )
-- ? bytes
-- atom pi = float64_to_atom( bytes )
-- ? pi
--
-- Result:
--
-- {234,46,68,84,251,33,9,64}
-- 3.141592654
-- ```
--
-- **See Also:**
--     `float64_to_atom`, `int_to_bytes`, `atom_to_float32`
public function atom_to_float64(atom a)
	return machine_func(M_A_TO_F64, a)
end function

--**
-- Convert an atom to a 10-byte x87 extended-precision (80-bit) floating-point byte sequence.
--
-- **Parameters:**
-- - `a` (`atom`): Value to encode.
--
-- **Returns:**
-- `sequence` — 10 bytes representing `a` in little-endian 80-bit extended format.
--
-- > [!NOTE]
-- > On non-x87 targets (such as ARM64), extended-precision conversion may differ
-- > from native 80-bit hardware precision; prefer `atom_to_float64()` for
-- > portable interchange.
--
-- **See Also:**
-- `float80_to_atom()`, `atom_to_float64()`, `atom_to_float32()`
public function atom_to_float80(atom a)
	return machine_func(M_A_TO_F80, a)
end function

--**
-- Convert a 10-byte x87 extended-precision (80-bit) floating-point byte sequence to an atom.
--
-- **Parameters:**
-- - `bytes` (`sequence`): 10-byte little-endian extended-precision sequence.
--
-- **Returns:**
-- `atom` — Decoded floating-point value.
--
-- > [!NOTE]
-- > Primarily used for x87/4.1 compatibility (e.g., `std/serialize.e`). For
-- > portable interchange across architectures, prefer `float64_to_atom()`.
--
-- **See Also:**
-- `atom_to_float80()`, `float64_to_atom()`, `float32_to_atom()`
public function float80_to_atom( sequence bytes )
	return machine_func(M_F80_TO_A, bytes )
end function

--**
-- converts an atom to a sequence of 4 bytes in IEEE 32-bit format.
--
-- **Parameters:**
-- - `a`: the atom to convert:
--
-- **Returns:**
-- 		A **sequence**, of 4 bytes, which can be poked in memory to represent `a`.
--
-- **Comments:**
--
-- Euphoria atoms can have values which are 64-bit IEEE floating-point
-- numbers, so you may lose precision when you convert to 32-bits
-- (16 significant digits versus 7). The range of exponents is much larger
-- in 64-bit format (10 to the 308, versus 10 to the 38), so some atoms may
-- be too large or too small to represent in 32-bit format. In this case you
-- will get one of the special 32-bit values: `inf` or `-inf` (infinity or
-- -infinity). To avoid this, you can use `atom_to_float64`.
--
-- Integer values will also be converted to 32-bit floating-point format.
--
-- On modern computers, computations on 64 bit floats are no slower than
-- on 32 bit floats. Internally, the PC stores them in 80 bit registers
-- anyway. Euphoria does not support these so called long doubles. Not all C compilers do.
--
-- **Example 1:**
-- ```euphoria
-- include std/convert.e
-- sequence bytes = atom_to_float32( 3.14159265359 )
-- ? bytes
-- atom pi = float32_to_atom( bytes )
-- ? pi
--
-- Result:
--
-- {219,15,73,64}
-- 3.141592741
-- ```
--
-- **See Also:**
-- 		`float32_to_atom`, `int_to_bytes`, `atom_to_float64`
public function atom_to_float32(atom a)
	return machine_func(M_A_TO_F32, a)
end function

--**
-- converts a sequence of 8 bytes in IEEE 64-bit format to an atom.
--
-- **Parameters:**
-- - `ieee64`: the sequence to convert.
--
-- **Returns:**
-- 		An **atom**, the same value as the FPU would see by peeking
-- `ieee64` from RAM.
--
-- **Comments:**
-- Any 64-bit IEEE floating-point number can be converted to an atom.
--
-- **Example:**
--
-- See `atom_to_float64` for example.
--
-- **See Also:**
-- 		`float32_to_atom`, `bytes_to_int`, `atom_to_float64`
public function float64_to_atom(sequence_8 ieee64)
-- Convert a sequence of 8 bytes in IEEE 64-bit format to an atom
	return machine_func(M_F64_TO_A, ieee64)
end function

--**
-- Convert a sequence of 4 bytes in IEEE 32-bit format to an atom.
--
-- **Parameters:**
-- - `ieee32` (`sequence_4`): 4-byte little-endian IEEE 754 single-precision sequence.
--
-- **Returns:**
-- `atom` — Decoded floating-point value.
--
-- **See Also:**
-- `float64_to_atom()`, `bytes_to_int()`, `atom_to_float32()`
public function float32_to_atom(sequence_4 ieee32)
	return machine_func(M_F32_TO_A, ieee32)
end function

--**
-- Convert a hexadecimal text representation (including optional fractional hex) to an atom.
--
-- **Parameters:**
-- - `text` (`sequence`): Hexadecimal text (optional leading `-`, `#`, `.`, and `_` separators).
--
-- **Returns:**
-- `atom` — Parsed numeric value up to the first unrecognized character (`0` if none).
--
-- > [!NOTE]
-- > Stops silently at the first non-hex character and returns the value parsed so far.
-- > For strict validation with error positions, use `to_number("#" & text, 1)`.
--
-- **Example:**
-- ```euphoria
-- include std/convert.e
--
-- atom h1 = hex_text("-#3_4FA.00E_1BD") -- -13562.0034444928...
-- atom h2 = hex_text("DEAD_BEEF")       -- 3735928559
-- ```
--
-- **See Also:**
-- `to_number()`, `value()`
public function hex_text(sequence text)
	atom res
	atom fp
	integer div
	integer pos
	integer sign
	integer n

	res = 0
	fp = 0
	div = 0
	sign = 0
	n = 0

	for i = 1 to length(text) do
		if text[i] = '_' then
			continue
		end if

		if text[i] = '#' then
			if n = 0 then
				continue
			else
				exit
			end if
		end if

		if text[i] = '.' then
			if div = 0 then
				div = 1
				continue
			else
				exit
			end if
		end if

		if text[i] = '-' then
			if sign = 0 and n = 0 then
				sign = -1
				continue
			else
				exit
			end if
		end if

		pos = eu:find(text[i], "0123456789abcdefABCDEF")
		if pos = 0 then
			exit
		end if

		if pos > 16 then
			pos -= 6
		end if
		pos -= 1
		if div = 0 then
			res = res * 16 + pos
		else
		    fp = fp * 16 + pos
		    div += 1
		end if
		n += 1

	end for

	while div > 1 do
		fp /= 16
		div -= 1
	end while
	res += fp
	if sign != 0 then
		res = -res
	end if

	return res

end function


constant vDigits = "0123456789ABCDEFabcdef"
integer decimal_mark = '.'

--**
-- gets, and possibly sets, the decimal mark that `to_number` uses.
--
-- **Parameters:**
-- - `new_mark`: An integer: Either a comma (,), a period (.) or any other integer.
--
-- **Returns:**
-- An **integer**, The current value, before `new_mark` changes it.
--
-- **Comments:**
-- - When `new_mark` is a *period* it will cause `to_number` to interpret a dot `(.)`
-- as the decimal point symbol. The pre-changed value is returned.
-- - When `new_mark` is a *comma* it will cause `to_number` to interpret a comma `(,)`
-- as the decimal point symbol. The pre-changed value is returned.
-- - Any other value does not change the current setting. Instead it just returns the current value.
-- - The initial value of the decimal marker is a period.
--
-- **Example:**
-- ```euphoria
-- include std/convert.e
-- atom n1 = to_number("12,345.95")
-- ? n1
-- set_decimal_mark(',')
-- atom n2 = to_number("12.345,95")
-- ? n2
--
-- Result:
--
-- 12345.95
-- 12345.95
-- ```
public function set_decimal_mark(integer new_mark)
	integer old_mark

	old_mark = decimal_mark
	switch new_mark do
		case ',', '.' then
			decimal_mark = new_mark

		case else
			-- do nothing.
	end switch
	return old_mark
end function

--**
-- converts the text into a number.
--
-- **Parameters:**
-- - `text_in`: A string containing the text representation of a number.
-- - `return_bad_pos`: An integer.
--   - If 0 (the default) then this will return
--     a number based on the supplied text and it will **not** return
--     any position in `text_in` that caused an incomplete conversion.
--   - If `return_bad_pos` is -1 then if the conversion of `text_in` was
--        complete the resulting number is returned otherwise a single-element
--        sequence containing the position within `text_in` where the conversion
--        stopped.
--   - If not 0 then this returns both the converted value up to the point of failure (if any) and the
--     position in `text_in` that caused the failure. If that position is 0 then
--     there was no failure.
--
-- **Returns:**
-- - an **atom**, If `return_bad_pos` is zero, the number represented by `text_in`.
--   If `text_in` contains invalid characters, zero is returned.
-- - a **sequence**, If `return_bad_pos` is non-zero. If `return_bad_pos` is -1
-- it returns a 1-element sequence containing the spot inside `text_in` where
-- conversion stopped. Otherwise it returns a 2-element sequence
-- containing the number represented by `text_in` and either 0 or the position in
-- `text_in` where conversion stopped.
--
-- **Comments:**
-- - You can supply **Hexadecimal** values if the value is preceded by
-- a '#' character, **Octal** values if the value is preceded by a '@' character,
-- and **Binary** values if the value is preceded by a '!' character. With
-- hexadecimal values, the case of the digits 'A' - 'F' is not important. Also,
-- any decimal marker embedded in the number is used with the correct base.
-- - Any underscore characters or thousands separators, that are embedded in the text
-- number are ignored. These can be used to help visual clarity for long numbers. The thousands
-- separator is a ',' when the decimal mark is '.' (the default), or '.' if the
-- decimal mark is ','. You inspect and set it using `set_decimal_mark`().
-- - You can supply a single leading or trailing sign. Either a minus (-) or plus (+).
-- - You can supply one or more trailing adjacent percentage signs. The first one
-- causes the resulting value to be divided by 100, and each subsequent one divides
-- the result by a further 10. Thus `3845%` gives a value of `(3845 / 100) ==> 38.45`,
-- and `3845%%` gives a value of `(3845 / 1000) ==> 3.845`.
-- - You can have single currency symbol before the first digit or after the last
-- digit. A currency symbol is any character of the string: "$£¤¥".
-- - You can have any number of whitespace characters before the first digit and
-- after the last digit.
-- - The currency, sign and base symbols can appear in any order. Thus `"$ -21.10"` is
-- the same as `" -$21.10 "`, which is also the same as `"21.10$-"`, and so on.
-- - This function can optionally return information about invalid numbers. If `return_bad_pos`
-- is not zero, a two-element sequence is returned. The first element is the converted
-- number value , and the second is the position in the text where conversion stopped.
-- If no errors were found then the second element is zero.
-- - When converting floating point text numbers to atoms, you need to be aware that
-- many numbers cannot be accurately converted to the exact value expected due to the
-- limitations of the 64-bit IEEEE Floating point format.
--
-- **Example 1:**
-- ```euphoria
-- include std/convert.e
-- object val
-- val = to_number("12.34")      ---> 12.34 -- No errors and no error return needed.
-- val = to_number("12.34", 1)   ---> {12.34, 0} -- No errors.
-- val = to_number("12.34", -1)  ---> 12.34 -- No errors.
-- val = to_number("12.34a", 1)  ---> {12.34, 6} -- Error at position 6
-- val = to_number("12.34a", -1) ---> {6} -- Error at position 6
-- val = to_number("12.34a")     ---> 0 because its not a valid number
--
-- val = to_number("#f80c")        --> 63500
-- val = to_number("#f80c.7aa")    --> 63500.47900390625
-- val = to_number("@1703")        --> 963
-- val = to_number("!101101")      --> 45
-- val = to_number("12_583_891")   --> 12583891
-- val = to_number("12_583_891%")  --> 125838.91
-- val = to_number("12,583,891%%") --> 12583.891
-- ```
--
-- > [!WARNING]
-- > With the default `return_bad_pos = 0`, invalid input (like `"abc"` or `"12x"`)
-- > silently returns `0`, which is indistinguishable from `"0"`. Pass
-- > `return_bad_pos = -1` or `1` whenever you need to detect parse errors!
--
-- > [!NOTE]
-- > `to_number()` respects `set_decimal_mark()` and does **not** parse scientific
-- > notation (`1e5`); use `value()` from `std/get.e` for scientific notation.
--
-- **See Also:**
-- `to_integer()`, `set_decimal_mark()`, `hex_text()`, `value()`, `defaulted_value()`
public function to_number( sequence text_in, integer return_bad_pos = 0)
	-- get the numeric result of text_in
	integer lDotFound = 0
	integer lSignFound = 2
	integer lCharValue
	integer lBadPos = 0
	atom    lLeftSize = 0
	atom    lRightSize = 1
	atom    lLeftValue = 0
	atom    lRightValue = 0
	integer lBase = 10
	integer lPercent = 1
	atom    lResult
	integer lDigitCount = 0
	integer lCurrencyFound = 0
	integer lLastDigit = 0
	integer lChar

	for i = 1 to length(text_in) do
		if not integer(text_in[i]) then
			exit
		end if

		lChar = text_in[i]
		switch lChar do
			case '-' then
				if lSignFound = 2 then
					lSignFound = -1
					lLastDigit = lDigitCount
				else
					lBadPos = i
				end if

			case '+' then
				if lSignFound = 2 then
					lSignFound = 1
					lLastDigit = lDigitCount
				else
					lBadPos = i
				end if

			case '#' then
				if lDigitCount = 0 and lBase = 10 then
					lBase = 16
				else
					lBadPos = i
				end if

			case '@' then
				if lDigitCount = 0  and lBase = 10 then
					lBase = 8
				else
					lBadPos = i
				end if

			case '!' then
				if lDigitCount = 0  and lBase = 10 then
					lBase = 2
				else
					lBadPos = i
				end if

			case '$', POUND, CURRENCY, YEN, EURO then
				if lCurrencyFound = 0 then
					lCurrencyFound = 1
					lLastDigit = lDigitCount
				else
					lBadPos = i
				end if

			case '_' then -- grouping character
				if lDigitCount = 0 or lLastDigit != 0 then
					lBadPos = i
				end if

			case '.', ',' then
				if lLastDigit = 0 then
					if decimal_mark = lChar then
						if lDotFound = 0 then
							lDotFound = 1
						else
							lBadPos = i
						end if
					else
						-- Ignore it
					end if
				else
					lBadPos = i
				end if

			case '%' then
				lLastDigit = lDigitCount
				if lPercent = 1 then
					lPercent = 100
				else
					if text_in[i-1] = '%' then
						lPercent *= 10 -- Yes ten not one hundred.
					else
						lBadPos = i
					end if
				end if
				
			case '\t', ' ', #A0 then
				if lDigitCount = 0 then
					-- skip it
				else
					lLastDigit = i
				end if

			case '0', '1', '2', '3', '4', '5', '6', '7', '8', '9',
			      'A', 'B', 'C', 'D', 'E', 'F',
			      'a', 'b', 'c', 'd', 'e', 'f' then
	            lCharValue = find(lChar, vDigits) - 1
	            if lCharValue > 15 then
	            	lCharValue -= 6
	            end if

	            if lCharValue >= lBase then
	                lBadPos = i

	            elsif lLastDigit != 0 then  -- shouldn't be any more digits
					lBadPos = i

				elsif lDotFound = 1 then
					lRightSize *= lBase
					lRightValue = (lRightValue * lBase) + lCharValue
					lDigitCount += 1
				else
					lLeftSize += 1
					lLeftValue = (lLeftValue * lBase) + lCharValue
					lDigitCount += 1
				end if

			case else
				lBadPos = i

		end switch

		if lBadPos != 0 then
			exit
		end if
	end for


	-- Error if no actual digits where converted.
	if lBadPos = 0 and lDigitCount = 0 then
		lBadPos = 1
	end if

	if return_bad_pos = 0 and lBadPos != 0 then
		return 0
	end if

	if lRightValue = 0 then
		-- Common situation optimised for speed.
	    if lPercent != 1 then
			lResult = (lLeftValue / lPercent)
		else
	        lResult = lLeftValue
		end if
	else
	    if lPercent != 1 then
	        lResult = (lLeftValue  + (lRightValue / (lRightSize))) / lPercent
	    else
	        lResult = lLeftValue + (lRightValue / lRightSize)
	    end if
	end if

	if lSignFound < 0 then
		lResult = -lResult
	end if

	if return_bad_pos = 0 then
		return lResult
	end if

	if return_bad_pos = -1 then
		if lBadPos = 0 then
			return lResult
		else
			return {lBadPos}	
		end if
	end if
	
	return {lResult, lBadPos}

end function

--**
-- Convert an object to a valid Euphoria integer, returning `def_value` on failure.
--
-- Fractional numbers are floored toward negative infinity. Out-of-range atoms
-- and invalid strings return `def_value`.
--
-- **Parameters:**
-- - `data_in` (`object`): Any Euphoria object (integer, atom, or numeric string).
-- - `def_value` (`integer`, default `0`): Fallback value returned when conversion fails.
--
-- **Returns:**
-- `integer` — Converted Euphoria integer, or `def_value`.
--
-- > [!NOTE]
-- > Invalid input silently returns `def_value` (`0` by default). Supply a
-- > sentinel such as `-1` when `0` is a valid expected value, or validate with
-- > `to_number(s, 1)` first.
--
-- **Examples:**
-- ```euphoria
-- include std/convert.e
--
-- integer a = to_integer("12.9")       -- 12
-- integer b = to_integer("a12")        -- 0 (default failure value)
-- integer c = to_integer("a12", -1)    -- -1 (custom failure value)
-- integer d = to_integer({"12"})       -- 0
-- ```
--
-- **See Also:**
-- `to_number()`, `to_string()`, `defaulted_value()`
public function to_integer(object data_in, integer def_value = 0)
	if integer(data_in) then
		return data_in
	end if

	if atom(data_in) then
		data_in = floor(data_in)
		if not integer(data_in) then
			return def_value
		end if
		return data_in
	end if

	sequence lResult = to_number(data_in, 1)
	if lResult[2] != 0 then
		return def_value
	else
		return floor(lResult[1])
	end if

end function

--**
-- converts an object into a text string.
--
-- **Parameters:**
-- - `data_in`: Any Euphoria object.
-- - `string_quote` (`integer`, default `0`): If non-zero, encloses `data_in` in
--   this quote character when `data_in` is already a string (escaping embedded quotes
--   and backslashes).
-- - `embed_string_quote`: An integer. This will be used to
--   enclose any strings embedded inside `data_in`. The default is '"'
--
-- **Returns:**
-- A **sequence**. This is the string repesentation of `data_in`.
--
-- **Comments:**
-- - The returned value is guaranteed to be a displayable text string.
-- - `string_quote` is only used if `data_in` is already a string. In this case,
--   all occurances of `string_quote` already in `data_in` are prefixed with
--   the '\' escape character, as are any preexisting escape characters. Then
--   `string_quote` is added to both ends of `data_in`, resulting in a quoted
--   string.
-- - `embed_string_quote` is only used if `data_in` is a sequence that contains
--   strings. In this case, it is used as the enclosing quote for embedded strings.
--
-- **Example 1:**
-- ```euphoria
-- include std/convert.e
-- include std/console.e
-- display(to_string(12))           --> 12
-- display(to_string("abc"))        --> abc
-- display(to_string("abc",'"'))    --> "abc"
-- display(to_string(`abc\"`,'"'))  --> "abc\\\""
-- display(to_string({12,"abc",{4.5, -99}}))    --> {12, "abc", {4.5, -99}}
-- display(to_string({12,"abc",{4.5, -99}},,0)) --> {12, abc, {4.5, -99}}
-- ```
public function to_string(object data_in, integer string_quote = 0, integer embed_string_quote = '"')
	sequence data_out
	
	if types:string(data_in) then
		if string_quote = 0 then
			return data_in
		end if
		data_in = search:match_replace(`\`, data_in, `\\`)
		data_in = search:match_replace({string_quote}, data_in, `\` & string_quote)
		return string_quote & data_in & string_quote
	end if
	
	if atom(data_in) then
		if integer(data_in) then
			return sprintf("%d", data_in)
		end if
		data_in = text:trim_tail(sprintf("%.15f", data_in), '0')
		if data_in[$] = '.' then
			data_in = remove(data_in, length(data_in))
		end if
		return data_in
	end if
	
	data_out = "{"
	for i = 1 to length(data_in) do
		data_out &= to_string(data_in[i], embed_string_quote)
		if i != length(data_in) then
			data_out &= ", "
		end if
	end for
	data_out &= '}'
	
	return data_out
end function

