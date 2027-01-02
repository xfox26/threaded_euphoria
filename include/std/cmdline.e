--****
-- # Command Line Handling
--
-- Structured command-line option parsing, automatic help generation, `@file`
-- argument expansion, and shell command-line quoting/splitting utilities.
--
-- - **Namespace:** `cmdline`
-- - **Include:** `include std/cmdline.e`
-- - **Thread-Safety:** Isolated per thread (uses module-global `pause_msg`; intended primarily for startup on the main thread)
-- - **Platforms:** Linux, Windows
--
-- > [!NOTE]
-- > **Windows `-batch` switch:** When invoking Windows Euphoria executables
-- > (`eui.exe`, `euc.exe`, etc.) in automated scripts, CI, or non-interactive
-- > shells, always pass `-batch` (and avoid leading `/` on file paths, which
-- > Windows Euphoria interprets as switches). Without `-batch`, Windows Euphoria
-- > pauses with `"press any key and window will close ..."`.

namespace cmdline

include std/console.e
include std/error.e
include std/io.e
include std/map.e
include std/os.e
include std/sequence.e
include std/text.e
include std/types.e


--****
-- ## Constants

public constant
	--** Option switch does not accept a parameter. See `cmd_parse()`.
	NO_PARAMETER  = 'n',

	--** Option switch requires a parameter. See `cmd_parse()`.
	HAS_PARAMETER = 'p',

	--** Option switch matching is case-insensitive. See `cmd_parse()`.
	NO_CASE       = 'i',

	--** Option switch matching is case-sensitive. See `cmd_parse()`.
	HAS_CASE      = 'c',

	--** Option switch must be supplied on the command line. See `cmd_parse()`.
	MANDATORY     = 'm',

	--** Option switch is optional (may be omitted). See `cmd_parse()`.
	OPTIONAL      = 'o',

	--** Option switch may occur at most once on the command line. See `cmd_parse()`.
	ONCE          = '1',

	--** Option switch may occur multiple times on the command line. See `cmd_parse()`.
	MULTIPLE      = '*',

	--** Option switch triggers the help display and exits with code `0`. See `cmd_parse()`.
	HELP          = 'h',

	--** Record defines a help-display group header (`{HEADER, "Title"}`). See `cmd_parse()`.
	HEADER        = 'H',

	--** Option switch prints the version string and exits via `abort(0)`: `{VERSIONING, "1.0"}`. See `cmd_parse()`.
    VERSIONING    = 'v'


public enum
	--** Followed by a `routine_id` or sequence of lines for additional help text. See `cmd_parse()`.
	HELP_RID,

	--** Validate all command-line parameters (default). See `cmd_parse()`.
	VALIDATE_ALL,

	--** Disable validation errors for unrecognized or malformed parameters. See `cmd_parse()`.
	NO_VALIDATION,

	--** Stop validating parameters and expanding `@file` after the first extra (positional) item. See `cmd_parse()`.
	NO_VALIDATION_AFTER_FIRST_EXTRA,

	--** Reserved option flag (currently ignored by `show_help()` and `cmd_parse()`). See `cmd_parse()`.
	SHOW_ONLY_OPTIONS,

	--** Expand arguments beginning with `'@'` as response files (default). See `cmd_parse()`.
	AT_EXPANSION,

	--** Disable `'@'` response-file expansion. See `cmd_parse()`.
	NO_AT_EXPANSION,

	--** Followed by message text displayed before pausing on abort (GUI environments only). See `cmd_parse()`.
	PAUSE_MSG,

	--** Disable automatic registration of `-h`, `-?`, and `--help` as help switches. See `cmd_parse()`.
	NO_HELP,

	--** Suppress printing the full option list on parse errors (prints a short `--help` hint if auto-help is enabled). See `cmd_parse()`.
	NO_HELP_ON_ERROR,

	$

public enum
	--** Callback record index `1`: index into the `opts` list. See `cmd_parse()`.
	OPT_IDX,

	--** Callback record index `2`: number of times this option's callback has been invoked. See `cmd_parse()`.
	OPT_CNT,

	--** Callback record index `3`: option value parsed from the command line. See `cmd_parse()`.
	OPT_VAL,

	--** Callback record index `4`: `1` if negated (`-!opt` / `--!opt`) to remove earlier occurrences, else `0`. See `cmd_parse()`.
	OPT_REV

public constant
	--** Map key holding positional (non-switch) arguments in the map returned by `cmd_parse()`.
	EXTRAS = {{"extras"}},

	--** @nodoc@
	OPT_EXTRAS = EXTRAS

-- Record fields in 'opts' argument.
enum
	SHORTNAME   = 1,
	LONGNAME    = 2,
	DESCRIPTION = 3,
	OPTIONS     = 4,
	CALLBACK    = 5,
	MAPNAME     = 6

sequence pause_msg = "" -- User defined message that is displayed if an abortable error found.

--------------------------------
procedure local_abort(integer lvl)
--------------------------------
	if length(pause_msg) != 0 then  -- check for a user-defined message 
	   console:maybe_any_key(pause_msg, 1)  -- If there is one, display and wait for keystroke.
	end if

	abort(lvl)  -- Stop execution of program.
end procedure


--------------------------------
procedure check_for_bad_combos( sequence opts, integer opt1, integer opt2, sequence error_message )
--------------------------------
	-- Checks for illegal combinations of options, and crashes if found
	if find( opt1, opts[OPTIONS]) then
		if find( opt2, opts[OPTIONS]) then
			error:crash( error_message )
		end if
	end if
end procedure

--------------------------------
function has_duplicate( sequence opts, sequence opt, integer name_type, integer start_from )
--------------------------------
	if sequence( opt[name_type] ) then
		sequence opt_name = opt[name_type]
		for i = start_from + 1 to length( opts ) do
			if equal( opt_name, opts[i][name_type] ) then
				return 1
			end if
		end for
	end if
	return 0
end function

--------------------------------
procedure check_for_duplicates( sequence opts )
--------------------------------
	-- Check for duplicate option records.
	for i = 1 to length(opts) do
		sequence opt
		opt = opts[i]
		if has_duplicate( opts, opt, SHORTNAME, i ) then
			
			error:crash("cmd_opts: Duplicate Short Names (%s) are not allowed in an option record.\n",
				{ opt[SHORTNAME]})
			
		elsif has_duplicate( opts, opt, LONGNAME, i ) then
			
			error:crash("cmd_opts: Duplicate Long Names (%s) are not allowed in an option record.\n",
				{opt[LONGNAME]})
		end if
	end for

end procedure

--------------------------------
function update_opts( sequence opts )
--------------------------------
	-- Cleans up the options, making sure they're appropriate size,
	-- adds default values where appropriate, and checks for 
	-- some illegal combinations.
	
	integer lExtras = 0 -- Ensure that there is zero or one 'extras' record only.
	for i = 1 to length(opts) do
		sequence opt = opts[i]
		opts[i] = 0

		if length(opt) < MAPNAME then
			opt &= repeat(-1, MAPNAME - length(opt))
		end if

		if sequence(opt[SHORTNAME]) and length(opt[SHORTNAME]) = 0 then
			opt[SHORTNAME] = 0
		end if

		if sequence(opt[LONGNAME]) and length(opt[LONGNAME]) = 0 then
			opt[LONGNAME] = 0
		end if

		if atom(opt[LONGNAME]) and atom(opt[SHORTNAME]) then
			if lExtras != 0 then
				error:crash("cmd_opts: There must be less than two 'extras' option records.\n")
			else
				lExtras = i
				if atom(opt[MAPNAME]) then
					opt[MAPNAME] = EXTRAS
				end if
			end if
		end if

		if atom(opt[DESCRIPTION]) then
			opt[DESCRIPTION] = ""
		end if


		if atom(opt[OPTIONS]) then
			if equal(opt[OPTIONS], HAS_PARAMETER) then
				opt[OPTIONS] = {HAS_PARAMETER,"x"}
			else
				opt[OPTIONS] = {}
			end if
		else
			for j = 1 to length(opt[OPTIONS]) do
				if find(opt[OPTIONS][j], opt[OPTIONS], j + 1) != 0 then
					error:crash("cmd_opts: Duplicate processing options are not allowed in an option record.\n")
				end if
			end for

			check_for_bad_combos( opt, HAS_PARAMETER, NO_PARAMETER, 
				"cmd_opts: Cannot have both HAS_PARAMETER and NO_PARAMETER in an option record.\n")
			
			check_for_bad_combos( opt, HAS_CASE, NO_CASE, 
				"cmd_opts: Cannot have both HAS_CASE and NO_CASE in an option record.\n")
			
			check_for_bad_combos( opt, MANDATORY, OPTIONAL, 
				"cmd_opts: Cannot have both MANDATORY and OPTIONAL in an option record.\n")
			
			check_for_bad_combos( opt, ONCE, MULTIPLE, 
				"cmd_opts: Cannot have both ONCE and MULTIPLE in an option record.\n")
			
		end if

		if sequence(opt[CALLBACK]) then
			opt[CALLBACK] = -1
		elsif not integer(opt[CALLBACK]) then
			opt[CALLBACK] = -1
		elsif opt[CALLBACK] < 0 then
			opt[CALLBACK] = -1
		end if

		if sequence(opt[MAPNAME]) and length(opt[MAPNAME]) = 0 then
			opt[MAPNAME] = 0
		end if

		if atom(opt[MAPNAME]) then
			if sequence(opt[LONGNAME]) then
				opt[MAPNAME] = opt[LONGNAME]
			elsif sequence(opt[SHORTNAME]) then
				opt[MAPNAME] = opt[SHORTNAME]
			else
				opt[MAPNAME] = EXTRAS
			end if
		end if

		opts[i] = opt
	end for
	return opts
end function

--------------------------------
function standardize_help_options( sequence opts, integer auto_help_switches )
--------------------------------
	
	-- Insert the default 'help' options if one is not already being used.
	integer has_h = 0, has_help = 0, has_question = 0
	for i = 1 to length(opts) do
		if equal(opts[i][SHORTNAME], "h") then
			has_h = 1
		elsif equal(opts[i][SHORTNAME], "?") then
			has_question = 1
		end if
		
		if equal(opts[i][LONGNAME], "help") then
			has_help = 1
		end if
	end for
	
	if auto_help_switches then
		integer appended_opts = 0
		if not has_h and not has_help then
			opts = append(opts, {"h", "help", "Display the command options", {HELP}, -1})
			appended_opts = 1
			
		elsif not has_h then
			opts = append(opts, {"h", 0, "Display the command options", {HELP}, -1})
			appended_opts = 1
			
		elsif not has_help then
			opts = append(opts, {0, "help", "Display the command options", {HELP}, -1})
			appended_opts = 1
			
		end if
		
		if not has_question then			
			opts = append(opts, {"?", 0, "Display the command options", {HELP}, -1})
			appended_opts = 1
		end if

		if appended_opts then
			-- We have to standardize the above additions
			opts = standardize_opts(opts, 0)
		end if
	end if
	return opts
end function

-- Local routine to validate and reformat option records if they are not in the standard format.
--------------------------------
function standardize_opts(sequence opts, integer auto_help_switches)
--------------------------------
	
	opts = update_opts( opts )
	
	check_for_duplicates( opts )
	
	opts = standardize_help_options( opts, auto_help_switches )
	
	-- Patch a few either/or cases
	for i = 1 to length(opts) do
		if not find(HAS_PARAMETER, opts[i][OPTIONS]) then
			opts[i][OPTIONS] &= NO_PARAMETER
		end if
		
		if not find(MULTIPLE, opts[i][OPTIONS]) and not find(ONCE, opts[i][OPTIONS]) then
			opts[i][OPTIONS] &= ONCE
		end if
		
		if not find(HAS_CASE, opts[i][OPTIONS]) and not find(NO_CASE, opts[i][OPTIONS]) then
			opts[i][OPTIONS] &= NO_CASE
		end if
	end for
	
	return opts
end function

--------------------------------
function print_help( sequence opts, sequence cmds )
--------------------------------
	-- Calculate the size of the padding required to keep option text aligned.
	-- Prints help for each option and the extras.
	integer pad_size = 0
	integer this_size
	integer extras_mandatory = 0
	integer extras_opt = 0
	sequence param_name
	integer has_param
	
	for i = 1 to length(opts) do
		this_size = 0
		param_name = ""
		
		if atom(opts[i][SHORTNAME]) and opts[i][SHORTNAME] = HEADER then
			continue
		end if

		if atom(opts[i][SHORTNAME]) and atom(opts[i][LONGNAME]) then
			extras_opt = i
			if find(MANDATORY, opts[i][OPTIONS]) then
				extras_mandatory = 1
			end if
			-- Ignore 'extras' record
			continue
		end if

		if sequence(opts[i][SHORTNAME]) then
			this_size += length(opts[i][SHORTNAME]) + 1 -- Allow for "-"
			if find(MANDATORY, opts[i][OPTIONS]) = 0 then
				this_size += 2 -- Allow for '[' ']'
			end if
		end if

		if sequence(opts[i][LONGNAME]) then
			this_size += length(opts[i][LONGNAME]) + 2 -- Allow for "--"
			if find(MANDATORY, opts[i][OPTIONS]) = 0 then
				this_size += 2 -- Allow for '[' ']'
			end if
		end if

		if sequence(opts[i][SHORTNAME]) and sequence(opts[i][LONGNAME]) then
			this_size += 2 -- Allow for ", " between short and long names
		end if

		has_param = find(HAS_PARAMETER, opts[i][OPTIONS])
		if has_param != 0 then
			this_size += 1 -- Allow for " "
			if has_param < length(opts[i][OPTIONS]) then
				--has_param += 1
				if sequence(opts[i][OPTIONS][has_param]) then
					param_name = opts[i][OPTIONS][has_param]
				else
					param_name = "x"
				end if
			else
				param_name = "x"
			end if
			this_size += 2 + length(param_name)
		end if

		if pad_size < this_size then
			pad_size = this_size
		end if
	end for
	pad_size += 3 -- Allow for minimum gap between cmd and its description
	
	printf(1, "%s options:\n", {cmds[2]})

	for i = 1 to length(opts) do
		if atom(opts[i][1]) and opts[i][1] = HEADER then
			if i > 1 then
				printf(1, "\n")
			end if
			
			printf(1, "%s\n", { opts[i][2] })
			continue
		end if
		
		print_option_help( opts[i], pad_size )
	end for
	
	print_extras_help( opts, extras_mandatory, extras_opt )
	
	return pad_size
end function

--------------------------------
procedure print_extras_help( sequence opts, integer extras_mandatory, integer extras_opt )
--------------------------------
	-- Print help about the extras
	if extras_mandatory != 0 then
		if length(opts[extras_opt][DESCRIPTION]) > 0 then
			puts(1, "\n" & opts[extras_opt][DESCRIPTION])
			puts(1, '\n')
		else
			puts(1, "One or more additional arguments are also required\n")
		end if
	elsif extras_opt > 0 then
		if length(opts[extras_opt][DESCRIPTION]) > 0 then
			puts(1, "\n" & opts[extras_opt][DESCRIPTION])
			puts(1, '\n')
		else
			puts(1, "One or more additional arguments can be supplied.\n")
		end if
	end if
end procedure

--------------------------------
procedure local_help(sequence opts, object add_help_rid = -1, sequence cmds = command_line(), 
--------------------------------
		integer std = 0, object parse_options = {})
	
	sequence cmd
	integer is_mandatory
	integer extras_mandatory = 0
	integer extras_opt = 0
	integer auto_help = 1

	integer po = 1
	if atom(parse_options) then
		parse_options = {parse_options}
	end if

	while po <= length(parse_options) do
		switch parse_options[po] do
			case HELP_RID then
				if po < length(parse_options) then
					po += 1
					add_help_rid = parse_options[po]
				else
					error:crash("HELP_RID was given to cmd_parse with no routine_id")
				end if
			
			case NO_HELP then
				auto_help = 0
		
			case else
			-- do nothing as we don't care about other options at this point.
				
		end switch
		po += 1
	end while
	
	if std = 0 then
		opts = standardize_opts(opts, auto_help)
	end if

	integer pad_size = print_help( opts, cmds )
	
	call_user_help( add_help_rid )
	
end procedure

--------------------------------
procedure call_user_help( object add_help_rid )
--------------------------------
	if atom(add_help_rid) then
		if add_help_rid >= 0 then
			puts(1, "\n")
			call_proc(add_help_rid, {})
			puts(1, "\n")
		end if
	else
		if length(add_help_rid) > 0 then
			puts(1, "\n")
			if types:t_display(add_help_rid) then
				add_help_rid = {add_help_rid}
			end if
			
			for i = 1 to length(add_help_rid) do
				puts(1, add_help_rid[i])
				if length(add_help_rid[i]) = 0 or add_help_rid[i][$] != '\n' then
					puts(1, '\n')
				end if
			end for

			puts(1, "\n")
		end if
	end if
end procedure

--------------------------------
procedure print_option_help( sequence opt, integer pad_size )
--------------------------------
	if atom(opt[SHORTNAME]) and atom(opt[LONGNAME]) then
		-- Ignore 'extras' record
		return
	end if
	
	integer has_param = find(HAS_PARAMETER, opt[OPTIONS])
	sequence param_name
	if has_param != 0 then
		if has_param < length(opt[OPTIONS]) then
			has_param += 1
			if sequence(opt[OPTIONS][has_param]) then
				param_name = opt[OPTIONS][has_param]
			else
				param_name = "x"
			end if
		else
			param_name = "x"
		end if
	end if
	integer is_mandatory = (find(MANDATORY, opt[OPTIONS]) != 0)
	sequence cmd = ""

	if sequence(opt[SHORTNAME]) then
		if not is_mandatory then
			cmd &= '['
		end if
		cmd &= '-' & opt[SHORTNAME]
		if has_param != 0 then
			cmd &= ' ' & param_name
		end if
		if not is_mandatory then
			cmd &= ']'
		end if
	end if

	if sequence(opt[LONGNAME]) then
		if length(cmd) > 0 then cmd &= ", " end if
		if not is_mandatory then
			cmd &= '['
		end if
		cmd &= "--" & opt[LONGNAME]
		if has_param != 0 then
			cmd &= '=' & param_name
		end if
		if not is_mandatory then
			cmd &= ']'
		end if
	end if
	
	-- If command is longer than the pad_size, display the command and it's 
	-- description on seperate lines
	
	if length(cmd) > pad_size then
		puts(1, "   " & cmd & '\n')
		puts(1, repeat(' ', pad_size + 3))
	else
		puts(1, "   " & stdseq:pad_tail(cmd, pad_size))
	end if
	
	puts(1, opt[DESCRIPTION] & '\n')
end procedure

--****
-- ## Routines

--**
-- Return a sequence of strings containing each argument passed on the command line.
--
-- **Returns:**
-- `sequence` — A sequence of at least 2 strings:
-- 1. Path to the Euphoria executable (`eui` / `eui.exe`) or to the bound/translated executable.
-- 2. Path to the main `.ex` source file (when interpreted) or the same executable
--    path again (when bound or translated, preserving consistent indexing).
-- 3. Zero or more user-supplied command-line arguments.
--
-- > [!NOTE]
-- > On Windows, always pass `-batch` when invoking Euphoria executables in
-- > non-interactive scripts, and prefer relative paths because Windows Euphoria
-- > treats leading `/` arguments as CLI switches.
--
-- **Example:**
-- ```euphoria
-- -- User runs: eui myprog.ex myfile.dat 12345 "the end"
-- sequence cmd = command_line()
-- -- cmd is: {"/usr/local/bin/eui", "myprog.ex", "myfile.dat", "12345", "the end"}
-- ```
--
-- **See Also:**
-- `build_commandline()`, `option_switches()`, `getenv()`, `cmd_parse()`, `show_help()`
-- <built-in> function command_line()

--**
-- Retrieve the list of interpreter switches passed on the command line.
--
-- **Returns:**
-- `sequence` — Strings corresponding to switches consumed by the interpreter.
-- Switch flags are normalized to upper case.
--
-- **Example:**
-- ```euphoria
-- -- eui -d helLo myprog.ex
-- sequence sw = option_switches() -- {"-D", "helLo"}
-- ```
--
-- **See Also:**
-- `command_line()`, `cmd_parse()`
-- <built-in> function option_switches()

--**
-- Display formatted help text for the option definitions in `opts`.
--
-- **Parameters:**
-- - `opts` (`sequence`): Option record list (same format as `cmd_parse()`).
-- - `add_help_rid` (`object`, default `-1`): Optional `routine_id` of a 0-argument
--   procedure writing extra text to stdout, or a string / sequence of lines.
-- - `cmds` (`sequence`, default `command_line()`): Command line sequence used to
--   display the program name (`cmds[2]`).
-- - `parse_options` (`object`, default `{}`): Behavior modifiers (supports
--   `HELP_RID` and `NO_HELP`; see `cmd_parse()`).
--
-- **Example:**
-- ```euphoria
-- include std/cmdline.e
--
-- constant description = {
--     "Creates a file containing an analysis of the weather.",
--     "Includes temperature and rainfall data for the past week."
-- }
--
-- show_help({
--     {"q", "silent", "Suppresses any output to console", NO_PARAMETER, -1},
--     {"r", 0, "Sets how many lines the console should display",
--      {HAS_PARAMETER, "lines"}, -1}
-- }, description)
-- ```
--
-- Output:
-- ```text
-- myfile.ex options:
--    [-q], [--silent]   Suppresses any output to console
--    [-r lines]         Sets how many lines the console should display
--
-- Creates a file containing an analysis of the weather.
-- Includes temperature and rainfall data for the past week.
-- ```
--
-- **See Also:**
-- `cmd_parse()`, `command_line()`, `HELP_RID`, `NO_HELP`
--------------------------------
public procedure show_help(sequence opts, object add_help_rid=-1, sequence cmds = command_line(), object parse_options = {})
--------------------------------
    local_help(opts, add_help_rid, cmds, 0, parse_options)
end procedure

--------------------------------
function find_opt(sequence opts, sequence opt_style, object cmd_text)
--------------------------------
	sequence opt_name
	object opt_param
	integer param_found = 0
	integer reversed = 0

	if length(cmd_text) >= 2 then
		-- Strip off any enclosing quotes
		if cmd_text[1] = '\'' or cmd_text[1] = '"' then
			if cmd_text[$] = cmd_text[1] then
				cmd_text = cmd_text[2 .. $-1]
			end if
		end if
	end if

	if length(cmd_text) > 0 then
		if find(cmd_text[1], "!-") then
			reversed = 1
			cmd_text = cmd_text[2 .. $]
		end if
	end if

	if length(cmd_text) < 1 then
		return {-1, "Empty command text"}
	end if

	opt_name = repeat(' ', length(cmd_text))
	opt_param = 0
	for i = 1 to length(cmd_text) do
		if find(cmd_text[i], ":=") then
			opt_name = opt_name[1 .. i - 1]
			opt_param = cmd_text[i + 1 .. $]
			if length(opt_param) >= 2 then
				-- Strip off any enclosing quotes
				if opt_param[1] = '\'' or opt_param[1] = '"' then
					if opt_param[$] = opt_param[1] then
						opt_param = opt_param[2 .. $-1]
					end if
				end if
			end if

			if length(opt_param) > 0 then
				param_found = 1
			end if

			exit
		else
			opt_name[i] = cmd_text[i]
		end if
	end for

	if param_found then
		if find( text:lower(opt_param), {"1", "on", "yes", "y", "true", "ok", "+"}) then
			opt_param = 1
		elsif find( text:lower(opt_param), {"0", "off", "no", "n", "false", "-"}) then
			opt_param = 0
		end if
	end if

	for i = 1 to length(opts) do
		if find(NO_CASE,  opts[i][OPTIONS]) then
			if not equal( text:lower(opt_name), text:lower(opts[i][opt_style[1]])) then
				continue
			end if
		else
			if not equal(opt_name, opts[i][opt_style[1]]) then
				continue
			end if
		end if

		if find(HAS_PARAMETER,  opts[i][OPTIONS]) = 0 then
			if param_found then
				return {0, "Option should not have a parameter"}
			end if
		end if

		if param_found then
			return {i, opt_name, reversed, opt_param}
		else
			if find(HAS_PARAMETER, opts[i][OPTIONS]) = 0 then
				return {i, opt_name, reversed, 1 }
			end if

			return {i, opt_name, reversed}
		end if
	end for

	return {0, "Unrecognised"}
end function

--------------------------------
function get_help_options( sequence opts )
--------------------------------
	sequence help_opts = {}
	
	for i = 1 to length(opts) do
		if find(HELP, opts[i][OPTIONS]) then
			if sequence(opts[i][SHORTNAME]) then
				help_opts = append(help_opts, opts[i][SHORTNAME])
			end if
			
			if sequence(opts[i][LONGNAME]) then
				help_opts = append(help_opts, opts[i][LONGNAME])
			end if
			
			if find(NO_CASE, opts[i][OPTIONS]) then
				help_opts = text:lower(help_opts)
				for j = 1 to length(help_opts) do
					help_opts = append( help_opts, text:upper(help_opts[j]) )
				end for
			end if
		end if
	end for
	return help_opts
end function

--------------------------------
function parse_at_cmds( sequence cmd, sequence cmds, sequence opts, integer arg_idx, object add_help_rid,
						object parse_options, integer help_on_error, integer auto_help )
--------------------------------
	-- Called to parse out a command option that's an @file
	-- returns the new list of commands after expansion
	
	object at_cmds
	integer j

	if length(cmd) > 2 and cmd[2] = '@' then
		-- Read in the lines from the optional file.
		at_cmds = io:read_lines(cmd[3..$])
		if equal(at_cmds, -1) then
			-- File didn't exist but this is not an error, so just
			-- remove it from the commands.
			cmds = eu:remove(cmds, arg_idx)
			return cmds
		end if
	else
		-- Read in the lines from the file.
		at_cmds = io:read_lines(cmd[2..$])
		if equal(at_cmds, -1) then
			printf(2, "Cannot access '@' argument file '%s'\n", {cmd[2..$]})
			if help_on_error then
				local_help(opts, add_help_rid, cmds, 1, parse_options)
			elsif auto_help then
				printf(2,"Try '--help' for more information.\n",{})          
			end if
			local_abort(1)
		end if
	end if
	-- Parse the 'at' commands removing comment lines and empty lines,
	-- and stripping off any enclosing quotes from lines.
	j = 0
	while j < length(at_cmds) do
		j += 1
		at_cmds[j] = text:trim(at_cmds[j])
		if length(at_cmds[j]) = 0 then
			at_cmds = at_cmds[1 .. j-1] & at_cmds[j+1 ..$]
			j -= 1

		elsif at_cmds[j][1] = '#' then
			at_cmds = at_cmds[1 .. j-1] & at_cmds[j+1 ..$]
			j -= 1

		elsif at_cmds[j][1] = '"' and at_cmds[j][$] = '"' and length(at_cmds[j]) >= 2 then
			at_cmds[j] = at_cmds[j][2 .. $-1]

		elsif at_cmds[j][1] = '\'' and at_cmds[j][$] = '\'' and length(at_cmds[j]) >= 2 then
			sequence cmdex = stdseq:split(at_cmds[j][2 .. $-1],' ', 1) -- Empty words removed.

			at_cmds = replace(at_cmds, cmdex, j)
			j = j + length(cmdex) - 1

		end if
	end while

	-- Replace the '@' argument with the contents of the file.
	cmds = replace(cmds, at_cmds, arg_idx)
	return cmds
end function


--------------------------------
procedure check_mandatory( sequence opts, map parsed_opts, object add_help_rid, sequence cmds, object parse_options,
	integer help_on_error, integer auto_help )
--------------------------------
	-- Check options to make sure all the manadory options are covered
	for i = 1 to length(opts) do
		if find(MANDATORY, opts[i][OPTIONS]) then
			if atom(opts[i][SHORTNAME]) and atom(opts[i][LONGNAME]) then
				if length(map:get(parsed_opts, opts[i][MAPNAME])) = 0 then
					puts(1, "Additional arguments were expected.\n\n")
					if help_on_error then
						local_help(opts, add_help_rid, cmds, 1, parse_options)
					elsif auto_help then
						printf(2,"Try '--help' for more information.\n",{})          
					end if
					local_abort(1)
				end if
			else
				if not map:has(parsed_opts, opts[i][MAPNAME]) then
					printf(1, "option '%s' is mandatory but was not supplied.\n\n", {opts[i][MAPNAME]})
					if help_on_error then
						local_help(opts, add_help_rid, cmds, 1, parse_options)
					elsif auto_help then
						printf(2,"Try '--help' for more information.\n",{})          
					end if
					local_abort(1)
				end if
			end if
		end if
	end for
end procedure

--------------------------------
procedure parse_abort( sequence format_msg, sequence msg_data,
		sequence opts, object add_help_rid, sequence cmds, object parse_options, integer help_on_error, integer auto_help )
--------------------------------
-- something is wrong with the option
	printf(1, format_msg, msg_data)
	if help_on_error then
		local_help(opts, add_help_rid, cmds, 1, parse_options)
	elsif auto_help then
		printf(2,"Try '--help' for more information.\n",{})          
	end if
	local_abort(1)
end procedure

--------------------------------
function parse_commands( sequence cmds, sequence opts, map parsed_opts, sequence help_opts, 
		object add_help_rid, object parse_options, integer use_at, integer validation, 
		integer has_extra, sequence call_count, integer help_on_error, integer auto_help )
--------------------------------
	-- Parses the actual command line vs the options
	-- Returns a two element sequence:
	--  1: the list of command line options (may be altered due to @file expansion)
	--  2: the option call_count tally
	
	integer arg_idx = 2
	integer opts_done = 0
	sequence find_result
	sequence type_
	integer from_
	sequence cmd
    integer find_extra      = 0  -- Idx into the option definitions for the 'EXTRA' ones
    integer extras_callback = -1 -- Routine ID for calling funtion that handles extra values.

    -- Locate which, of any, of the option specs, relates to the 'EXTRA' values 
    for i = length(opts) to 1 by -1 do
        if equal(opts[i][1..3], {0,0,{}}) then
            find_extra = i
            extras_callback = opts[find_extra][CALLBACK]
            exit
        end if
    end for
    
	while arg_idx < length(cmds) do
		arg_idx += 1

		cmd = cmds[arg_idx]
		if length(cmd) = 0 then
			continue
		end if

		if cmd[1] = '@' and use_at then
			cmds = parse_at_cmds( cmd, cmds, opts, arg_idx, add_help_rid, parse_options, help_on_error, auto_help )
			arg_idx -= 1
			continue
		end if

		if (opts_done or find(cmd[1], os:CMD_SWITCHES) = 0 or length(cmd) = 1) then
              
            if extras_callback >= 0 then
       		    --                              OPT_IDX        OPT_CNT         OPT_VAL  OPT_REV
                call_count[find_extra] += 1
      		    if call_func(extras_callback, {{find_extra, call_count[find_extra], cmd,  0}}) = 0 then
                    return { arg_idx, call_count }
          	    end if
            end if
    
     		map:put(parsed_opts, EXTRAS, cmd, map:APPEND)
    		has_extra = 1
    		if validation = NO_VALIDATION_AFTER_FIRST_EXTRA then
    			for i = arg_idx + 1 to length(cmds) do
                    if extras_callback >= 0 then
                        --                              OPT_IDX        OPT_CNT         OPT_VAL  OPT_REV
                        call_count[find_extra] += 1
      		            if call_func(extras_callback, {{find_extra, call_count[find_extra], cmds[i],  0}}) = 0 then
                            return { arg_idx, call_count }
                        end if
                    end if
                    map:put(parsed_opts, EXTRAS, cmds[i], map:APPEND)
    			end for
    				
    			exit
    		else
    			continue
    		end if
		end if

		if equal(cmd, "--") then
			opts_done = 1
			continue
		end if

		if equal(cmd[1..2], "--") then	  -- found --opt-name
			type_ = {LONGNAME, "--"}
			from_ = 3
		elsif cmd[1] = '-' then -- found -opt
			type_ = {SHORTNAME, "-"}
			from_ = 2
		else  -- found /opt
			type_ = {SHORTNAME, "/"}
			from_ = 2
		end if

		if find(cmd[from_..$], help_opts) then
			local_help(opts, add_help_rid, cmds, 1, parse_options)
			ifdef UNITTEST then
				return 0
			end ifdef
			local_abort(0)  -- Do not execute program if HELP was requested.
		end if

		find_result = find_opt(opts, type_, cmd[from_..$])

		if find_result[1] < 0 then
			continue -- Couldn't use this command argument for anything.
		end if

		if find_result[1] = 0 then
			if validation = VALIDATE_ALL or
				(validation = NO_VALIDATION_AFTER_FIRST_EXTRA and has_extra = 0)
			then
				-- something is wrong with the option
				parse_abort( "option '%s': %s\n\n", {cmd, find_result[2]}, 
					opts, add_help_rid, cmds, parse_options, help_on_error, auto_help )
			end if

			continue
		end if

		sequence handle_result = handle_opt( find_result, arg_idx, opts, parsed_opts, cmds, add_help_rid,
			parse_options, call_count, validation, help_on_error, auto_help )
		arg_idx     = handle_result[1]
		call_count = handle_result[2]
	end while
	return { cmds, call_count }
end function

--------------------------------
function handle_opt( sequence find_result, integer arg_idx, sequence opts, map parsed_opts,
		sequence cmds, object add_help_rid, object parse_options, sequence call_count,
		integer validation, integer help_on_error, integer auto_help )
--------------------------------
	-- Called to deal with an option found on the command line
	-- Returns 2 element sequence:
	--  1: the new arg_idx
	--  2: the call_count tally
	
	integer map_add_operation = map:ADD
	sequence opt = opts[find_result[1]]
	object param
	
	if find(HAS_PARAMETER, opt[OPTIONS]) != 0 then
		map_add_operation = map:APPEND
		if length(find_result) < 4 then
			arg_idx += 1
			if arg_idx <= length(cmds) then
				param = cmds[arg_idx]
				if length(param) = 2 and find(param[1], "-/") then
					param = ""
				end if
			else
				param = ""
			end if

			if length(param) = 0 and (validation = VALIDATE_ALL or (
				validation = NO_VALIDATION_AFTER_FIRST_EXTRA))
			then
				parse_abort( "option '%s' must have a parameter\n\n", {find_result[2]}, 
					opts, add_help_rid, cmds, parse_options, help_on_error, auto_help )
			end if
		else
			param = find_result[4]
		end if
	else
		param = find_result[4]
	end if

	if opt[CALLBACK] >= 0 then
		integer pos = find_result[1]
		call_count[pos] += 1
		--                              OPT_IDX        OPT_CNT         OPT_VAL  OPT_REV
		if call_func(opt[CALLBACK], {{find_result[1], call_count[pos], param,  find_result[3]}}) = 0 then
			return { arg_idx, call_count }
		end if
	end if

	if find_result[3] = 1 then
		map:remove(parsed_opts, opt[MAPNAME])
	else
		if find(MULTIPLE, opt[OPTIONS]) = 0 then
			if map:has(parsed_opts, opt[MAPNAME]) and (validation = VALIDATE_ALL or
				(validation = NO_VALIDATION_AFTER_FIRST_EXTRA))
			then
				if find(HAS_PARAMETER, opt[OPTIONS]) or find(ONCE, opt[OPTIONS]) then
					parse_abort( "option '%s' must not occur more than once in the command line.\n\n", 
						{find_result[2]}, opts, add_help_rid, cmds, parse_options, help_on_error, auto_help )
				end if
			else
				map:put(parsed_opts, opt[MAPNAME], param)
			end if
		else
			map:put(parsed_opts, opt[MAPNAME], param, map_add_operation)
		end if
	end if

	if find(VERSIONING, opt[OPTIONS]) then
		integer ver_pos = find(VERSIONING, opt[OPTIONS]) + 1
		if length(opt[OPTIONS]) >= ver_pos then
			printf(1, "%s\n", { opt[OPTIONS][ver_pos] })
			abort(0)
		else
			error:crash("help options are incorrect,\n" &
				"VERSIONING was used with no version string supplied")
		end if
	end if
	return {arg_idx, call_count}
end function

--**
-- Parse command-line options into a `std/map.e` map and optionally invoke callbacks.
--
-- **Parameters:**
-- - `opts` (`sequence`): List of option definition records (see below).
-- - `parse_options` (`object`, default `{}`): Optional single modifier atom or
--   sequence of modifiers (see Parse Options below).
-- - `cmds` (`sequence`, default `command_line()`): Command-line argument list
--   to parse.
--
-- **Returns:**
-- `map:map` — Map of parsed options keyed by long name (or short name if no long
-- name is given). Positional arguments not belonging to any option are stored under
-- key `EXTRAS`. Returns `0` only under `ifdef UNITTEST` when a help switch fires.
--
-- ### Parse Options
--
-- - `VALIDATE_ALL` — Default. Validate all options and report errors.
-- - `NO_VALIDATION` — Ignore unrecognized or malformed options.
-- - `NO_VALIDATION_AFTER_FIRST_EXTRA` — Stop validating options and expanding
--   `@file` after the first positional (`EXTRAS`) argument (useful for wrapper tools
--   like `eui -D TEST greet.ex -name John`).
-- - `HELP_RID` — Followed by a 0-argument procedure `routine_id` or sequence of
--   text lines printed after option help.
-- - `PAUSE_MSG` — Followed by a string shown before aborting in GUI environments.
-- - `NO_HELP_ON_ERROR` — Do not print the full option list on parse errors (prints
--   a brief `Try '--help' for more information.` hint to `stderr` if auto-help is active).
-- - `NO_HELP` — Disable automatic registration of `-h`, `-?`, and `--help`.
-- - `NO_AT_EXPANSION` — Disable `@file` response-file expansion.
-- - `AT_EXPANSION` — Enable `@file` expansion (default). Lines beginning with `#`
--   and blank lines are skipped; `@@file` ignores missing files; double-quoted
--   lines keep spaces intact; single-quoted lines split on spaces.
--
-- ### Recognized Token Forms
--
-- - `-` — Added to `EXTRAS`.
-- - `--` — End of options; all remaining tokens are added to `EXTRAS`.
-- - `-shortName` / `/shortName` — Short switch lookup (`/` on Windows).
-- - `-!shortName` / `/!shortName` — Remove earlier occurrence of `shortName` (`OPT_REV = 1`).
-- - `--longName` / `--!longName` — Long switch lookup / removal.
-- - Values for `HAS_PARAMETER` switches may be given as the next argument or via
--   `=` / `:` (e.g., `-path=/usr/local` or `-path /usr/local`). Common boolean
--   strings (`1`/`on`/`yes`/`y`/`true`/`ok`/`+` and `0`/`off`/`no`/`n`/`false`/`-`)
--   are automatically coerced to `1` / `0`.
--
-- ### Option Record Format
--
-- Each element of `opts` is either a group header `{HEADER, "Group Title"}` or
-- a sequence of up to 6 fields:
-- 1. **Short name** (`sequence` or atom `0`): Text following `-` / `/`.
-- 2. **Long name** (`sequence` or atom `0`): Text following `--`.
-- 3. **Description** (`sequence` or atom `0`): Short text displayed in help output.
-- 4. **Flags** (`object`): An atom (`HAS_PARAMETER` or `0`/`NO_PARAMETER`) or a
--    sequence containing any non-conflicting combination of:
--    - `MANDATORY` / `OPTIONAL`
--    - `HAS_PARAMETER` (optionally followed by a parameter name string) / `NO_PARAMETER`
--    - `HAS_CASE` / `NO_CASE`
--    - `ONCE` / `MULTIPLE`
--    - `HELP` / `VERSIONING` (followed by a version string; prints and calls `abort(0)`)
-- 5. **Callback** (`integer`, default `-1`): `routine_id` of a 1-argument function
--    called with `{OPT_IDX, OPT_CNT, OPT_VAL, OPT_REV}`:
--    - `OPT_IDX` — 1-based index into `opts`.
--    - `OPT_CNT` — Number of times this callback has been called.
--    - `OPT_VAL` — Parsed option value.
--    - `OPT_REV` — `1` if negated (`-!opt` / `--!opt`), else `0`.
--    Returning **`0`** skips updating the returned map; returning non-zero updates it.
-- 6. **Map key** (`object`, optional): Custom key name (defaults to long name,
--    then short name, or `EXTRAS` when both names are atoms).
--
-- > [!WARNING]
-- > **Duplicate switches & conflicting flags:** `cmd_parse()` calls `error:crash()`
-- > if two option records share the same short name or long name, if more than one
-- > `EXTRAS` record is supplied, if a flag is duplicated within one record, or if
-- > mutually exclusive flags (`HAS_PARAMETER`/`NO_PARAMETER`, `HAS_CASE`/`NO_CASE`,
-- > `MANDATORY`/`OPTIONAL`, `ONCE`/`MULTIPLE`) are combined.
--
-- > [!NOTE]
-- > Passing `NO_HELP` only suppresses adding `-h`, `-?`, and `--help` automatically;
-- > error-time help printing is controlled separately by `NO_HELP_ON_ERROR`.
--
-- **Example:**
-- ```euphoria
-- include std/cmdline.e
-- include std/map.e
--
-- map args = cmd_parse({
--     {"o", "output", "Output directory", {HAS_PARAMETER, "dir"}},
--     {"v", "verbose", "Verbose mode", {NO_PARAMETER}}
-- }, {NO_HELP_ON_ERROR})
--
-- if map:get(args, "verbose", 0) then
--     printf(1, "Output directory is %s\n", {map:get(args, "output", ".")})
-- end if
-- ```
--
-- **See Also:**
-- `show_help()`, `command_line()`, `build_commandline()`, `parse_commandline()`, `NO_HELP_ON_ERROR`, `EXTRAS`, `std/map.e`
--------------------------------
public function cmd_parse(sequence opts, object parse_options = {}, sequence cmds = command_line())
--------------------------------
	sequence cmd
	sequence help_opts
	sequence call_count
	object add_help_rid = -1
	integer validation = VALIDATE_ALL
	integer has_extra = 0
	integer use_at = 1
	integer auto_help = 1
	integer help_on_error = 1

	integer po = 1
	if atom(parse_options) then
		parse_options = {parse_options}
	end if
	
	-- set flags based on the parse options
	while po <= length(parse_options) do
		switch parse_options[po] do
		
			case NO_HELP then                         auto_help = 0
			case VALIDATE_ALL then                    validation = VALIDATE_ALL
			case NO_VALIDATION then                   validation = NO_VALIDATION
			case NO_VALIDATION_AFTER_FIRST_EXTRA then validation = NO_VALIDATION_AFTER_FIRST_EXTRA
			case NO_AT_EXPANSION then                 use_at = 0
			case AT_EXPANSION then                    use_at = 1
			
			case HELP_RID then
				if po < length(parse_options) then
					po += 1
					add_help_rid = parse_options[po]
				else
					error:crash("HELP_RID was given to cmd_parse with no routine_id")
				end if

			case NO_HELP_ON_ERROR then
				-- if this is not from show_
				help_on_error = 0

			case PAUSE_MSG then
				if po < length(parse_options) then
					po += 1
					pause_msg = parse_options[po]  -- Grab the user defined abort message text.
				else
					error:crash("PAUSE_MSG is missing any message text")
				end if
				
			case else
				error:crash(sprintf("Unrecognised cmdline PARSE OPTION - %d", parse_options[po]) )
				
		end switch
		po += 1
	end while

	opts = standardize_opts(opts, auto_help)
	call_count = repeat(0, length(opts))

	map:map parsed_opts = map:new()
	map:put(parsed_opts, EXTRAS, {})

	-- Find if there are any help options.
	help_opts = get_help_options( opts )
	
	object cmds_ok = parse_commands( cmds, opts, parsed_opts, help_opts, add_help_rid, parse_options, 
		use_at, validation, has_extra, call_count, help_on_error, auto_help )
	if atom( cmds_ok ) then
		return 0
	end if
	cmds       = cmds_ok[1]
	call_count = cmds_ok[2]
	
	-- Check that all mandatory options have been supplied. (may abort)
	check_mandatory( opts, parsed_opts, add_help_rid, cmds, parse_options, help_on_error, auto_help )
	
	return parsed_opts
end function


--**
-- Quote and join argument strings in `cmds` into a single shell command line.
--
-- **Parameters:**
-- - `cmds` (`sequence`): Sequence of zero or more argument strings.
--
-- **Returns:**
-- `sequence` — Space-separated command-line string with elements containing
-- spaces quoted appropriately.
--
-- > [!WARNING]
-- > Quoting does **not** neutralize shell globbing (`*`, `?`), pipes, or
-- > redirection operators. On Windows, when passing the result to `system_exec()`,
-- > consider converting file paths with `canonical_path(..., , TO_SHORT)`.
--
-- **Example:**
-- ```euphoria
-- include std/cmdline.e
-- include std/filesys.e
--
-- sequence s = build_commandline({"-d", canonical_path("/usr/my docs/", , TO_SHORT)})
-- ```
--
-- **See Also:**
-- `parse_commandline()`, `system()`, `system_exec()`, `command_line()`, `canonical_path()`, `TO_SHORT`
--------------------------------
public function build_commandline(sequence cmds)
--------------------------------
	return stdseq:flatten( text:quote( cmds,,'\\'," " ), " ")
end function

--**
-- Split a command-line string into a sequence of parsed option tokens using
-- `std/text.e`'s `keyvalues()`.
--
-- **Parameters:**
-- - `cmdline` (`sequence`): Raw command-line string to tokenize.
--
-- **Returns:**
-- `sequence` — Sequence of extracted option tokens / key-value pairs.
--
-- **Example:**
-- ```euphoria
-- include std/cmdline.e
--
-- sequence opts = parse_commandline("-v -f '%Y-%m-%d %H:%M'")
-- -- opts = {"-v", "-f", "%Y-%m-%d %H:%M"}
-- ```
--
-- **See Also:**
-- `build_commandline()`, `cmd_parse()`, `keyvalues()`
--------------------------------
public function parse_commandline(sequence cmdline)
--------------------------------
	return keyvalues(cmdline, " ", ":=", "\"'`", " \t\r\n", 0)
end function
