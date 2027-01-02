--****
-- # Pretty Printing
--
-- Format nested Euphoria objects with braces, indentation, line wrapping, and
-- optional ASCII string rendering for human-readable output and debugging.
--
-- - **Namespace:** `pretty`
-- - **Include:** `include std/pretty.e`
-- - **Thread-Safety:** Thread-safe (uses isolated per-thread module globals)

namespace pretty

-- pretty print variables
integer pretty_end_col, pretty_chars, pretty_start_col, pretty_level, 
		pretty_file, pretty_ascii, pretty_indent, pretty_ascii_min,
		pretty_ascii_max, pretty_line_count, pretty_line_max, pretty_dots,
		pretty_line_breaks, pretty_printing
sequence pretty_fp_format, pretty_int_format, pretty_line

procedure pretty_out(object text)
-- Output text, keeping track of line length.
-- Buffering lines speeds up Windows console output.
	pretty_line &= text
	if equal(text, '\n') and pretty_printing then
		puts(pretty_file, pretty_line)
		pretty_line = ""
		pretty_line_count += 1
	end if
	if atom(text) then
		pretty_chars += 1
	else
		pretty_chars += length(text)
	end if
end procedure

procedure cut_line(integer n)
-- check for time to do line break
	if not pretty_line_breaks then	
		pretty_chars = 0
		return
	end if
	if pretty_chars + n > pretty_end_col then
		pretty_out('\n')
		pretty_chars = 0
	end if
end procedure

procedure indent()
-- indent the display of a sequence
	if pretty_line_breaks = 0 then	
		pretty_chars = 0
		return
	elsif pretty_line_breaks = -1 then
		
		cut_line( 0 )
		
	else
		if pretty_chars > 0 then
			pretty_out('\n')
			pretty_chars = 0
		end if
		pretty_out(repeat(' ', (pretty_start_col-1) + 
								pretty_level * pretty_indent))	
	end if
	
end procedure

function esc_char(integer a)
-- show escaped characters
	switch a do
		case'\t' then
			return `\t`
			
		case'\n' then
			return `\n`
			
		case'\r' then
			return `\r`
			
		case'\\' then
			return `\\`
			
		case'"' then
			return `\"`
			
		case else
			return a
	end switch
end function

procedure rPrint(object a)
-- recursively print a Euphoria object  
	sequence sbuff
	integer multi_line, all_ascii
	
	if atom(a) then
		if integer(a) then
			sbuff = sprintf(pretty_int_format, a)
			if pretty_ascii then 
				if pretty_ascii >= 3 then 
					-- replace number with display character?
					if (a >= pretty_ascii_min and a <= pretty_ascii_max) then
						sbuff = '\'' & a & '\''  -- display char only
					
					elsif find(a, "\t\n\r\\") then
						sbuff = '\'' & esc_char(a) & '\''  -- display char only
					
					end if
				else -- pretty ascii 1 or 2
					 -- add display character to number?
					if (a >= pretty_ascii_min and a <= pretty_ascii_max) and pretty_ascii < 2 then
						sbuff &= '\'' & a & '\'' -- add to numeric display
					end if
				end if
			end if
		else    
			sbuff = sprintf(pretty_fp_format, a)
		end if
		pretty_out(sbuff)
	
	else
		-- sequence 
		cut_line(1)
		multi_line = 0
		all_ascii = pretty_ascii > 1
		for i = 1 to length(a) do
			if sequence(a[i]) and length(a[i]) > 0 then
				multi_line = 1
				all_ascii = 0
				exit
			end if
			if not integer(a[i]) or
			   (a[i] < pretty_ascii_min and 
				(pretty_ascii < 2 or not find(a[i], "\t\r\n\\"))) or 
				a[i] > pretty_ascii_max then
				all_ascii = 0
			end if
		end for
		
		if all_ascii then
			pretty_out('\"')
		else
			pretty_out('{')
		end if
		pretty_level += 1
		for i = 1 to length(a) do
			if multi_line then
				indent()
			end if
			if all_ascii then
				pretty_out(esc_char(a[i]))
			else    
				rPrint(a[i])
			end if
			if pretty_line_count >= pretty_line_max then
				if not pretty_dots then
					pretty_out(" ...")
				end if
				pretty_dots = 1
				return
			end if
			if i != length(a) and not all_ascii then
				pretty_out(',')
				cut_line(6)
			end if
		end for
		pretty_level -= 1
		if multi_line then
			indent()
		end if
		if all_ascii then
			pretty_out('\"')
		else
			pretty_out('}')
		end if
	end if
end procedure

--****
-- ## Constants and Option Indices

ifdef UNIX then
	--** Default 10-element options sequence for `pretty_print()` and `pretty_sprint()` (`MAX_ASCII` is `126` on UNIX, `127` elsewhere).
	public constant PRETTY_DEFAULT = {1, 2, 1, 78, "%d", "%.10g", 32, 126, 1000000000, 1}
elsedef
	--** Default 10-element options sequence for `pretty_print()` and `pretty_sprint()` (`MAX_ASCII` is `126` on UNIX, `127` elsewhere).
	public constant PRETTY_DEFAULT = {1, 2, 1, 78, "%d", "%.10g", 32, 127, 1000000000, 1}
end ifdef

--** Option index constants for the 10-element `options` sequence passed to `pretty_print()` and `pretty_sprint()`.
public enum
	--** ASCII rendering mode (`0` = never, `1` = alongside ints, `2` = strings, `3` = strings & escaped chars).
	DISPLAY_ASCII = 1,
	--** Spaces to indent per nesting level (default `2`).
	INDENT,
	--** Starting column index for alignment (default `1`).
	START_COLUMN,
	--** Approximate column width for line wrapping (default `78`).
	WRAP,
	--** `sprintf()` format string for integers (default `"%d"`).
	INT_FORMAT,
	--** `sprintf()` format string for floating-point values (default `"%.10g"`).
	FP_FORMAT,
	--** Minimum byte value treated as printable ASCII (default `32`).
	MIN_ASCII,
	--** Maximum byte value treated as printable ASCII (default `126` on UNIX, `127` elsewhere).
	MAX_ASCII,
	--** Maximum number of output lines before truncating with `...` (default `1000000000`).
	MAX_LINES,
	--** Line break mode (`1` = break elements, `0` = single line, `-1` = break only to wrap).
	LINE_BREAKS

--****
-- ## Routines

procedure pretty( object x, sequence options )
	if length(options) < length( PRETTY_DEFAULT ) then
		options &= PRETTY_DEFAULT[length(options)+1..$]
	end if
	
	-- set options 
	pretty_ascii = options[DISPLAY_ASCII] 
	pretty_indent = options[INDENT]
	pretty_start_col = options[START_COLUMN]
	pretty_end_col = options[WRAP]
	pretty_int_format = options[INT_FORMAT]
	pretty_fp_format = options[FP_FORMAT]
	pretty_ascii_min = options[MIN_ASCII]
	pretty_ascii_max = options[MAX_ASCII]
	pretty_line_max = options[MAX_LINES]
	pretty_line_breaks = options[LINE_BREAKS]
	
	pretty_chars = pretty_start_col
	
	pretty_level = 0 
	pretty_line = ""
	pretty_line_count = 0
	pretty_dots = 0
	rPrint(x)
end procedure

--**
-- Print a Euphoria object to a file or device with braces `{ ... }`, indentation,
-- and optional ASCII/string display to show its nested structure.
--
-- **Parameters:**
-- - `fn` (`integer`): Open file or device number to write to (e.g. `1` for stdout).
-- - `x` (`object`): Euphoria object to format and print.
-- - `options` (`sequence`, default `PRETTY_DEFAULT`): Up to 10-element options
--   sequence. Passing `{}` or a shorter sequence fills omitted trailing elements
--   from `PRETTY_DEFAULT`.
--
-- **Options (`options` indices via public enum):**
-- - `DISPLAY_ASCII` (`1`): ASCII display mode:
--   - `0` — never show ASCII characters
--   - `1` — show ASCII characters alongside integers in printable range (default)
--   - `2` — show as `"string"` when all elements are printable ASCII integers
--   - `3` — show strings, and quoted chars (only) for printable ASCII and `\t`, `\r`, `\n`, `\\`
-- - `INDENT` (`2`): Spaces to indent per nesting level (default `2`).
-- - `START_COLUMN` (`3`): Starting cursor column (default `1`).
-- - `WRAP` (`4`): Approximate column at which to wrap lines (default `78`).
-- - `INT_FORMAT` (`5`): `sprintf()` format for integers (default `"%d"`).
-- - `FP_FORMAT` (`6`): `sprintf()` format for floating-point values (default `"%.10g"`).
-- - `MIN_ASCII` (`7`): Minimum printable ASCII value (default `32`).
-- - `MAX_ASCII` (`8`): Maximum printable ASCII value (default `126` on UNIX, `127` elsewhere).
-- - `MAX_LINES` (`9`): Maximum lines before truncating with `...` (default `1000000000`).
-- - `LINE_BREAKS` (`10`): `1` = break between elements (default), `0` = no line breaks,
--   `-1` = line breaks only when wrapping at `WRAP`.
--
-- > [!NOTE]
-- > Start printing in column 1 (after a newline) unless you pass the current
-- > column in `options[START_COLUMN]` so closing braces align properly.
-- > `PRETTY_DEFAULT` uses `MAX_ASCII = 126` on UNIX and `127` on Windows.
--
-- > [!TIP]
-- > You can customize `options` cleanly by copying `PRETTY_DEFAULT` and assigning
-- > named indices (e.g., `opts[DISPLAY_ASCII] = 2`, `opts[LINE_BREAKS] = -1`).
-- > To format into a string instead of writing to a file, use `pretty_sprint()`.
--
-- **Examples:**
-- ```euphoria
-- include std/pretty.e
--
-- pretty_print(1, "ABC", {})
-- -- Output: {65'A',66'B',67'C'}
--
-- pretty_print(1, {"Euphoria", "Programming", "Language"}, {2})
-- -- Output:
-- -- {
-- --   "Euphoria",
-- --   "Programming",
-- --   "Language"
-- -- }
--
-- puts(1, "word_list = ") -- moves cursor to column 13
-- pretty_print(1,
--     {{"Euphoria", 8, 5.3},
--      {"Programming", 11, -2.9},
--      {"Language", 8, 9.8}},
--     {2, 4, 13, 78, "%03d", "%.3f"}) -- first 6 of 10 options
-- ```
--
-- **See Also:**
-- `pretty_sprint()`, `PRETTY_DEFAULT`, `DISPLAY_ASCII`, `LINE_BREAKS`,
-- `print()`, `sprint()`, `printf()`, `sprintf()`
public procedure pretty_print(integer fn, object x, sequence options = PRETTY_DEFAULT )
	pretty_printing = 1
	pretty_file = fn
	pretty( x, options )
	puts(pretty_file, pretty_line)
end procedure

--**
-- Format a Euphoria object into a human-readable string using braces `{ ... }`,
-- indentation, and multiple lines.
--
-- Behaves identically to `pretty_print()` but returns the formatted string instead
-- of writing to a file or device.
--
-- **Parameters:**
-- - `x` (`object`): Euphoria object to format.
-- - `options` (`sequence`, default `PRETTY_DEFAULT`): Up to 10-element options
--   sequence (see `pretty_print()` for index constants and defaults).
--
-- **Returns:**
-- `sequence` — Human-readable character sequence representing `x`.
--
-- **Example:**
-- ```euphoria
-- include std/pretty.e
--
-- sequence text = pretty_sprint({"alpha", 42}, {2})
-- ```
--
-- **See Also:**
-- `pretty_print()`, `PRETTY_DEFAULT`, `sprint()`, `sprintf()`
public function pretty_sprint(object x, sequence options = PRETTY_DEFAULT )
	pretty_printing = 0
	pretty( x, options )
	return pretty_line
end function
