--****
-- # Bit Flags
--
-- Helpers for inspecting single-bit flags and formatting 32-bit flag bitmasks
-- as human-readable string lists.
--
-- - **Namespace:** `flags`
-- - **Include:** `include std/flags.e`
-- - **Thread-Safety:** Thread-safe (internal lookup table is a per-thread read-only map)
--
-- > [!NOTE]
-- > Internally, `std/flags.e` populates a module-local `std/map.e` lookup table
-- > at startup and never mutates it afterward. Because Euphoria MT gives each OS
-- > thread its own isolated copy of module globals and `eumem` heap, calling
-- > `which_bit()` and `flags_to_string()` from worker threads is completely safe.

namespace flags

include std/map.e

object one_bit_numbers = map:new()

map:put(one_bit_numbers, 0b0000_0000_0000_0000_0000_0000_0000_0001, 1)
map:put(one_bit_numbers, 0b0000_0000_0000_0000_0000_0000_0000_0010, 2)
map:put(one_bit_numbers, 0b0000_0000_0000_0000_0000_0000_0000_0100, 3)
map:put(one_bit_numbers, 0b0000_0000_0000_0000_0000_0000_0000_1000, 4)
map:put(one_bit_numbers, 0b0000_0000_0000_0000_0000_0000_0001_0000, 5)
map:put(one_bit_numbers, 0b0000_0000_0000_0000_0000_0000_0010_0000, 6)
map:put(one_bit_numbers, 0b0000_0000_0000_0000_0000_0000_0100_0000, 7)
map:put(one_bit_numbers, 0b0000_0000_0000_0000_0000_0000_1000_0000, 8)
map:put(one_bit_numbers, 0b0000_0000_0000_0000_0000_0001_0000_0000, 9)
map:put(one_bit_numbers, 0b0000_0000_0000_0000_0000_0010_0000_0000, 10)
map:put(one_bit_numbers, 0b0000_0000_0000_0000_0000_0100_0000_0000, 11)
map:put(one_bit_numbers, 0b0000_0000_0000_0000_0000_1000_0000_0000, 12)
map:put(one_bit_numbers, 0b0000_0000_0000_0000_0001_0000_0000_0000, 13)
map:put(one_bit_numbers, 0b0000_0000_0000_0000_0010_0000_0000_0000, 14)
map:put(one_bit_numbers, 0b0000_0000_0000_0000_0100_0000_0000_0000, 15)
map:put(one_bit_numbers, 0b0000_0000_0000_0000_1000_0000_0000_0000, 16)
map:put(one_bit_numbers, 0b0000_0000_0000_0001_0000_0000_0000_0000, 17)
map:put(one_bit_numbers, 0b0000_0000_0000_0010_0000_0000_0000_0000, 18)
map:put(one_bit_numbers, 0b0000_0000_0000_0100_0000_0000_0000_0000, 19)
map:put(one_bit_numbers, 0b0000_0000_0000_1000_0000_0000_0000_0000, 20)
map:put(one_bit_numbers, 0b0000_0000_0001_0000_0000_0000_0000_0000, 21)
map:put(one_bit_numbers, 0b0000_0000_0010_0000_0000_0000_0000_0000, 22)
map:put(one_bit_numbers, 0b0000_0000_0100_0000_0000_0000_0000_0000, 23)
map:put(one_bit_numbers, 0b0000_0000_1000_0000_0000_0000_0000_0000, 24)
map:put(one_bit_numbers, 0b0000_0001_0000_0000_0000_0000_0000_0000, 25)
map:put(one_bit_numbers, 0b0000_0010_0000_0000_0000_0000_0000_0000, 26)
map:put(one_bit_numbers, 0b0000_0100_0000_0000_0000_0000_0000_0000, 27)
map:put(one_bit_numbers, 0b0000_1000_0000_0000_0000_0000_0000_0000, 28)
map:put(one_bit_numbers, 0b0001_0000_0000_0000_0000_0000_0000_0000, 29)
map:put(one_bit_numbers, 0b0010_0000_0000_0000_0000_0000_0000_0000, 30)
map:put(one_bit_numbers, 0b0100_0000_0000_0000_0000_0000_0000_0000, 31)
map:put(one_bit_numbers, 0b1000_0000_0000_0000_0000_0000_0000_0000, 32)

--****
-- ## Routines

--**
-- Test whether `theValue` has exactly one bit set among its lowest 32 bits.
--
-- **Parameters:**
-- - `theValue` (`object`): Value to inspect.
--
-- **Returns:**
-- `integer` — `1`..`32` indicating the single set bit position (`1` is LSB,
-- `32` is MSB `0x80000000`), or `0` if zero bits, multiple bits, or an invalid
-- non-bitmask value were passed.
--
-- **Example:**
-- ```euphoria
-- include std/flags.e
--
-- ? which_bit(2)          -- 2
-- ? which_bit(0)          -- 0
-- ? which_bit(3)          -- 0
-- ? which_bit(4)          -- 3
-- ? which_bit(17)         -- 0
-- ? which_bit(1.7)        -- 0
-- ? which_bit(-2)         -- 0
-- ? which_bit("one")      -- 0
-- ? which_bit(0x80000000) -- 32
-- ```
--
-- **See Also:**
-- `flags_to_string()`, `math:powof2()`, `std/math.e`
public function which_bit( object theValue )
	return map:get(one_bit_numbers, theValue, 0)
end function

--**
-- Convert one or more 32-bit flag values into lists of human-readable flag names.
--
-- **Parameters:**
-- - `flag_bits` (`object`): Either a single 32-bit flag value (`atom`) or a flat
--   sequence of flag values to decode.
-- - `flag_names` (`sequence`): Sequence of `{FlagValue, FlagName}` pairs, where
--   `FlagValue` is a bitmask atom and `FlagName` is a string.
-- - `expand_flags` (`integer`, default `0`): If `0`, match `flag_bits` exactly
--   against `flag_names`. If non-zero, expand multi-bit values to all matching
--   single-bit entries.
--
-- **Returns:**
-- `sequence` — When `flag_bits` is an atom, a sequence of matching name strings.
-- When `flag_bits` is a sequence, a sequence of name-string sequences (one per element).
-- Unmatched entries yield `{"?"}`.
--
-- **Comments:**
-- - Only one level of nesting is supported when `flag_bits` is a sequence; nested
--   sub-sequences produce `{"?"}`.
--
-- **Example:**
-- ```euphoria
-- include std/flags.e
-- include std/console.e
--
-- sequence s = {
--     {#00000000, "WS_OVERLAPPED"},
--     {#80000000, "WS_POPUP"},
--     {#40000000, "WS_CHILD"},
--     {#04000000, "WS_CLIPSIBLINGS"},
--     {#44000000, "WS_CLIPPINGCHILD"},
--     {#00C00000, "WS_CAPTION"},
--     {#00800000, "WS_BORDER"},
--     {#00400000, "WS_DLGFRAME"}
-- }
-- display(flags_to_string(#44000000, s))    -- {"WS_CLIPPINGCHILD"}
-- display(flags_to_string(#44000000, s, 1)) -- {"WS_CHILD", "WS_CLIPSIBLINGS"}
-- display(flags_to_string({#00C00000, 2, 0}, s, 1))
-- -- {{"WS_BORDER", "WS_DLGFRAME"}, {"?"}, {"WS_OVERLAPPED"}}
-- ```
--
-- **See Also:**
-- `which_bit()`, `and_bits()`, `or_bits()`
public function flags_to_string(object flag_bits, sequence flag_names, integer expand_flags = 0 )
	-- s is a sequence of strings
    sequence s = {}
    if sequence(flag_bits) then
    	-- We have a list of flag values.
		for i = 1 to length(flag_bits) do
			-- N.B. Only one level of nesting is allowed.
			if not sequence(flag_bits[i]) then
				-- call recursively.
				flag_bits[i] = flags_to_string(flag_bits[i], flag_names, expand_flags)
			else
				-- By definition, this cannot be a flag value.
				flag_bits[i] = {"?"}
			end if
		end for
		s = flag_bits
	else
		integer has_one_bit
		
		-- See how many bits are set in this flag.
		has_one_bit = which_bit(flag_bits)
		for i = 1 to length(flag_names) do
			-- cache entry for performance.
			atom current_flag = flag_names[i][1]
			
			if flag_bits = 0 then
				-- Special case: no bits are set on therefore we must
				-- have an exact equality match.
				if current_flag = 0 then
					s = append(s,flag_names[i][2])
					exit
				end if
			elsif has_one_bit then
				-- Only one bit is set, so do a simple equality test.
				if current_flag = flag_bits then
					s = append(s,flag_names[i][2])
					exit
				end if
			elsif not expand_flags then
				-- We are not expanding the bits, so only need a simple equality test.
				if current_flag = flag_bits then
					s = append(s,flag_names[i][2])
					exit
				end if
			else
				-- Only look at entries that have a single bit set.
				if which_bit(current_flag) then
					-- Now see if the parameter has the same bit set.
					if and_bits( current_flag, flag_bits ) = current_flag then
						s = append(s,flag_names[i][2])
					end if
				end if
			end if
		end for
    end if
    
    -- If we didn't find anything, show that.
    if length(s) = 0 then
		s = append(s,"?")
    end if

    return s
end function
