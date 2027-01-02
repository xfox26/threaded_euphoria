--****
-- # Syntax Coloring
--
-- Splits lines of Euphoria source code into colored token segments for editors,
-- pretty-printers, and terminal renderers. Re-exports `euphoria/tokenize.e`.
--
-- Configure colors with `set_colors()` using the class names `"NORMAL"`,
-- `"COMMENT"`, `"KEYWORD"`, `"BUILTIN"`, `"THREAD"`, `"STRING"`, and
-- `"BRACKET"`. `"THREAD"` tracks `"BUILTIN"` automatically until explicitly
-- overridden.
--
-- - **Namespace:** `syncolor`
-- - **Include:** `include euphoria/syncolor.e`
-- - **Thread-Safety:** Isolated per-thread (stores active color scheme and
--   default state handle `g_state` in module-level globals and `std/eumem.e`)
-- - **Platforms:** Linux, Windows, macOS, BSD
--
-- > [!WARNING]
-- > Color variables (`NORMAL_COLOR`, `KEYWORD_COLOR`, etc.) and `g_state`
-- > handles are stored in `std/eumem.e` (`ram_space`) inside the calling thread.
-- > Do **not** pass state handles returned by `new()` across OS threads; create
-- > a separate state per worker thread.
--
-- > [!TIP]
-- > For modern editor integration (hover, completion, diagnostics, and semantic
-- > syntax highlighting), use **`eumt-lsp`** instead of rolling a custom
-- > highlighter.

namespace syncolor

include std/text.e
include std/eumem.e

public include tokenize.e

integer NORMAL_COLOR,
		COMMENT_COLOR,
		KEYWORD_COLOR,
		BUILTIN_COLOR,
		STRING_COLOR,
		THREAD_COLOR,
		thread_color_explicit = 0

sequence BRACKET_COLOR

enum
	S_TOKENIZER,
	S_BRACKET_LEVEL,
	S_KEEP_NEWLINES,
	S_KEEP_THREAD_SYMBOLS

--****
-- ## Routines

--**
-- Configure syntax coloring values by token class name.
--
-- Supported class names (case-insensitive): `"NORMAL"`, `"COMMENT"`,
-- `"KEYWORD"`, `"BUILTIN"`, `"THREAD"`, `"STRING"`, and `"BRACKET"` (a
-- sequence of colors indexed by bracket nesting depth). If `"THREAD"` has not
-- been set explicitly, updating `"BUILTIN"` also updates `THREAD_COLOR`.
--
-- **Parameters:**
-- - `pColorList` (`sequence`): List of `{class_name, color_value}` pairs.
--
-- **Example:**
-- ```euphoria
-- include euphoria/syncolor.e
--
-- set_colors({
--     {"KEYWORD", #0055FF},
--     {"THREAD",  #00AA88},
--     {"COMMENT", #888888}
-- })
-- ```
--
-- **See Also:**
-- `init_class()`, `SyntaxColor()`, `keep_thread_symbols()`
public procedure set_colors(sequence pColorList)
	sequence lColorName
	for i = 1 to length(pColorList) do
		lColorName = text:upper(pColorList[i][1])
		switch lColorName do
			case "NORMAL" then
				NORMAL_COLOR  = pColorList[i][2]
			case "COMMENT" then
				COMMENT_COLOR  = pColorList[i][2]
			case "KEYWORD" then
				KEYWORD_COLOR  = pColorList[i][2]
			case "BUILTIN" then
				BUILTIN_COLOR  = pColorList[i][2]
				if not thread_color_explicit then
					THREAD_COLOR = BUILTIN_COLOR
				end if
			case "THREAD" then
				THREAD_COLOR = pColorList[i][2]
				thread_color_explicit = 1
			case "STRING" then
				STRING_COLOR  = pColorList[i][2]
			case "BRACKET" then
				BRACKET_COLOR  = pColorList[i][2]
			case else
				printf(2, "syncolor.e: Unknown color name '%s', ignored.\n", {lColorName})
		end switch
	end for
end procedure

--**
-- Reset the module-level color palette to its default values.
--
-- Also clears the explicit `"THREAD"` override flag so `THREAD_COLOR` tracks
-- `BUILTIN_COLOR` again. Called automatically when `euphoria/syncolor.e` is
-- included.
--
-- **See Also:**
-- `set_colors()`, `reset()`
public procedure init_class()
-- set default color scheme
	NORMAL_COLOR  = #330033
	COMMENT_COLOR = #FF0055
	KEYWORD_COLOR = #0000FF
	BUILTIN_COLOR = #FF00FF
	THREAD_COLOR  = BUILTIN_COLOR
	thread_color_explicit = 0
	STRING_COLOR  = #00A033
	BRACKET_COLOR = {NORMAL_COLOR, #993333, #0000FF, #5500FF, #00FF00}

end procedure

constant DONT_CARE = -1  -- any color is ok - blanks, tabs

function default_state(atom token = 0)
	if not token then
		token = tokenize:new()
	end if
	return {
		token, -- S_TOKENIZER
		0,  -- S_BRACKET_LEVEL
		0,  -- S_KEEP_NEWLINES
		1   -- S_KEEP_THREAD_SYMBOLS
	}
end function

atom g_state = eumem:malloc()
eumem:ram_space[g_state] = default_state()

--**
-- Allocate and initialize a new colorizer state handle in `std/eumem.e`.
--
-- > [!WARNING]
-- > State handles belong to the creating thread's isolated `eumem:ram_space`
-- > and must **not** be passed to other OS threads.
--
-- **Returns:**
-- `atom` — Opaque colorizer state handle.
--
-- **See Also:**
-- `reset()`, `SyntaxColor()`, `keep_newlines()`, `keep_thread_symbols()`
public function new()
	atom state = eumem:malloc()
	
	reset(state)
	
	return state
end function

procedure tokenize_reset(atom token)
	if token then
		tokenize:reset(token)
	end if
end procedure

--**
-- Reset a colorizer state to begin highlighting a new source file, reusing its
-- underlying tokenizer handle.
--
-- **Parameters:**
-- - `state` (`atom`, default `g_state`): Colorizer state handle created by `new()`.
--
-- **See Also:**
-- `new()`, `SyntaxColor()`, `tokenize:reset()`
public procedure reset(atom state = g_state)
	atom token = eumem:ram_space[state][S_TOKENIZER]
	tokenize_reset(token)
	eumem:ram_space[state] = default_state(token)
end procedure

--**
-- Control whether newline characters are retained in colored output segments.
--
-- **Parameters:**
-- - `val` (`integer`, default `1`): Nonzero to keep newlines, `0` to drop them.
-- - `state` (`atom`, default `g_state`): Colorizer state handle.
--
-- **See Also:**
-- `SyntaxColor()`, `keep_thread_symbols()`
public procedure keep_newlines(integer val = 1, atom state = g_state)
	eumem:ram_space[state][S_KEEP_NEWLINES] = val
end procedure

--**
-- Enable or disable highlighting of Euphoria MT concurrency routines and
-- constants using `THREAD_COLOR`.
--
-- **Parameters:**
-- - `val` (`integer`, default `1`): Nonzero to highlight thread symbols, `0` to
--   treat them as ordinary identifiers.
-- - `state` (`atom`, default `g_state`): Colorizer state handle.
--
-- **See Also:**
-- `set_colors()`, `SyntaxColor()`, `euphoria/keywords.e`
public procedure keep_thread_symbols(integer val = 1, atom state = g_state)
	eumem:ram_space[state][S_KEEP_THREAD_SYMBOLS] = val
end procedure

--**
-- Split a line of Euphoria source code into `{color, text}` segments.
--
-- For proper coloring across multiline strings and block comments, pass the
-- value returned by `last_multiline_token()` (re-exported from
-- `euphoria/tokenize.e`) after processing the previous line.
--
-- **Parameters:**
-- - `pline` (`sequence`): Source line to colorize.
-- - `state` (`atom`, default `g_state`): Colorizer state handle.
-- - `multi` (`multiline_token`, default `0`): Multiline construct still open
--   from the preceding line (`0`, `TF_COMMENT_MULTIPLE`, `TF_STRING_BACKTICK`,
--   or `TF_STRING_TRIPLE`).
--
-- **Returns:**
-- `sequence` — List of `{color_value, text_segment}` pairs.
--
-- **See Also:**
-- `set_colors()`, `new()`, `reset()`, `last_multiline_token()`, `tokenize_string()`, `euphoria/tokenize.e`
public function SyntaxColor(sequence pline, atom state=g_state, multiline_token multi = 0)
	integer class, new_color
	sequence c
	atom token = eumem:ram_space[state][S_TOKENIZER]
	integer keep_threads = eumem:ram_space[state][S_KEEP_THREAD_SYMBOLS]

	tokenize:keep_builtins(,token)
	tokenize:keep_keywords(,token)
	tokenize:keep_whitespace(,token)
	tokenize:keep_newlines(,token)
	tokenize:keep_comments(,token)
	tokenize:string_numbers(,token)
	tokenize:return_literal_string(,token)
	tokenize:string_strip_quotes(0,token)
	tokenize:keep_thread_routines(keep_threads, token)
	tokenize:keep_thread_constants(keep_threads, token)

	sequence tok_result = tokenize:tokenize_string(pline, token, 0, multi)
	sequence line = tok_result[1]
	integer current_color = DONT_CARE
	sequence linebuf = ""
	sequence color_segments = {}
	integer seg = 1

	while seg <= length(line) do
		c = line[seg]
		class = c[tokenize:TTYPE]

		if class = tokenize:T_WHITE then
			linebuf &= c[tokenize:TDATA] -- continue with current color
		elsif class = tokenize:T_NEWLINE then
			if eumem:ram_space[state][S_KEEP_NEWLINES] then
				-- continue with current color
				if equal(c[tokenize:TDATA],"") then
					linebuf &= '\n'
				else
					linebuf &= c[tokenize:TDATA]
				end if
			end if
			exit  -- end of line
		elsif class = tokenize:T_EOF then
			exit  -- end of line
		else
			if class = tokenize:T_KEYWORD then
				new_color = KEYWORD_COLOR
			elsif class = tokenize:T_BUILTIN then
				new_color = BUILTIN_COLOR
			elsif class = tokenize:T_THREAD_ROUTINE or class = tokenize:T_THREAD_CONSTANT then
				new_color = THREAD_COLOR
			elsif class = tokenize:T_IDENTIFIER then
				new_color = NORMAL_COLOR
			elsif class = tokenize:T_LPAREN or class = tokenize:T_RPAREN or
			class = tokenize:T_LBRACKET or class = tokenize:T_RBRACKET or
			class = tokenize:T_LBRACE or class = tokenize:T_RBRACE then
				if class = tokenize:T_LPAREN or class = tokenize:T_LBRACKET or
				class = tokenize:T_LBRACE then
					eumem:ram_space[state][S_BRACKET_LEVEL] += 1
				end if

				integer blevel = eumem:ram_space[state][S_BRACKET_LEVEL]
				if blevel >= 1 and blevel <= length(BRACKET_COLOR) then
					new_color = BRACKET_COLOR[blevel]
				else
					new_color = NORMAL_COLOR
				end if

				if class = tokenize:T_RPAREN or class = tokenize:T_RBRACKET or
				class = tokenize:T_RBRACE then
					if blevel > 0 then
						eumem:ram_space[state][S_BRACKET_LEVEL] = blevel - 1
					end if
				end if
			elsif class = tokenize:T_COMMENT then
				new_color = COMMENT_COLOR
			elsif class = tokenize:T_STRING or class = tokenize:T_CHAR then
				new_color = STRING_COLOR
			else
				new_color = NORMAL_COLOR
			end if

			if new_color != current_color then
				if current_color != DONT_CARE then
					color_segments = append(color_segments, {current_color, linebuf})
					linebuf = ""
				end if
				current_color = new_color
			end if
			linebuf &= c[tokenize:TDATA]
		end if
		seg += 1
	end while

	-- add the final piece:
	if current_color = DONT_CARE then
		current_color = NORMAL_COLOR
	end if

	return append(color_segments, {current_color, linebuf})
end function

init_class()
