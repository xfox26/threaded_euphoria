-- (c) Copyright - See License.txt
--
--****
-- == error.e: Compile-time Error Handling

ifdef ETYPE_CHECK then
	with type_check
elsedef
	without type_check
end ifdef

include std/io.e
include std/text.e
include std/filesys.e

include global.e
include reswords.e
include msgtext.e
include coverage.e
include scanner.e
include std/error.e

ifdef CRASH_ON_ERROR then
	include std/console.e
	include euphoria/debug/debug.e
end ifdef
integer Errors = 0 -- number of errors detected during compile

export integer TempErrFile = -2
export sequence TempErrName
export integer display_warnings
export object ThisLine = ""             -- current line of source (or -1)
export object ForwardLine = ""          -- remember the line when a possible forward reference occurs
export object putback_ForwardLine = ""  -- remember the line when a possible forward reference occurs
export object last_ForwardLine = ""     -- remember the line when a possible forward reference occurs
export integer bp = 0                   -- input line index of next character
export integer forward_bp = 0           -- cached line index for a possible forward reference
export integer putback_forward_bp = 0   -- cached line index for a possible forward reference
export integer last_forward_bp = 0      -- cached line index for a possible forward reference
export sequence warning_list = {}
sequence warning_records = {}

--**
-- Escape a string for safe embedding inside a JSON double-quoted string.
export function json_escape(sequence s)
	sequence out = ""
	for i = 1 to length(s) do
		integer c = s[i]
		switch c do
			case '"' then
				out &= "\\\""
			case '\\' then
				out &= "\\\\"
			case 8 then
				out &= "\\b"
			case 12 then
				out &= "\\f"
			case '\n' then
				out &= "\\n"
			case '\r' then
				out &= "\\r"
			case '\t' then
				out &= "\\t"
			case else
				if c >= 0 and c < #20 then
					out &= sprintf("\\u%04x", {c})
				else
					out &= c
				end if
		end switch
	end for
	return out
end function

function strip_trailing_eol(sequence s)
	while length(s) > 0 and (s[$] = '\n' or s[$] = '\r') do
		s = s[1..$-1]
	end while
	return s
end function

--**
-- Emit a single diagnostic object as a JSON Line on stderr.
export procedure emit_json_diagnostic(sequence severity, sequence kind, sequence code,
		sequence file_path, integer line_no, integer col_no, sequence message,
		sequence src_line = "")
	sequence js = sprintf(
		"{\"severity\":\"%s\",\"kind\":\"%s\",\"code\":\"%s\",\"file\":\"%s\",\"line\":%d,\"column\":%d,\"message\":\"%s\"",
		{
			json_escape(severity),
			json_escape(kind),
			json_escape(code),
			json_escape(file_path),
			line_no,
			col_no,
			json_escape(strip_trailing_eol(message))
		})
	if length(src_line) > 0 then
		js &= sprintf(",\"source_line\":\"%s\"", {json_escape(strip_trailing_eol(src_line))})
	end if
	js &= ",\"stack\":[]}\n"
	screen_output(STDERR, js)
end procedure

--**
-- output messages to the screen or a file

export procedure screen_output(integer f, sequence msg)
	puts(f, msg)
end procedure

--**
-- add a warning message to the list

export procedure Warning(object msg, integer mask, sequence args = {})
	integer orig_mask
	sequence text, w_name

	if display_warnings = 0 then
		return
	end if
	
	if not Strict_is_on or Strict_Override then
		if find(mask, strict_only_warnings) then
			return
		end if
	end if

	orig_mask = mask -- =0 for non maskable warnings - none implemented so far
	if Strict_is_on and Strict_Override = 0 then
		mask = 0
	end if

	if mask = 0 or and_bits(OpWarning, mask) then
		if orig_mask != 0 then
			orig_mask = find(orig_mask,warning_flags)
		end if

		if orig_mask != 0 then
			w_name = "{ " & warning_names[orig_mask] & " }"
		else
			w_name = "" -- not maskable
		end if

		sequence w_cat = ""
		if orig_mask != 0 then
			w_cat = warning_names[orig_mask]
		end if

		sequence raw_msg
		if atom(msg) then
			raw_msg = GetMsgText(msg, 0, args)
			msg = GetMsgText(msg, 1, args)
		else
			raw_msg = msg
		end if
		
		text = GetMsgText(WARNING_1T2, 0, {w_name, msg})
		if find(text, warning_list) then
			return -- duplicate
		end if

		warning_list = append(warning_list, text)
		sequence w_file = ""
		integer w_line = 0
		if current_file_no >= 1 and current_file_no <= length(known_files) then
			w_file = known_files[current_file_no]
			w_line = line_number
		end if
		warning_records = append(warning_records, {w_cat, w_file, w_line, raw_msg})
	end if
end procedure

export procedure Log_warnings(object policy)
	display_warnings = 1

	if sequence(policy) then
		if length(policy)=0 then
			policy = STDERR
		end if
	else
		if policy >= 0 and policy < STDERR+1 then
			policy  = STDERR
		elsif policy < 0 then
			display_warnings = 0
		end if
	end if
end procedure

--**
-- print the warnings to the screen (or ex.err)

export function ShowWarnings()
	integer c
	integer errfile
	integer twf

	if display_warnings = 0 or length(warning_list) = 0 then
		return length(warning_list)
	end if

	if TempErrFile > 0 then
		errfile = TempErrFile
	else
		errfile = STDERR
	end if

	if not integer(TempWarningName) then
		twf = open(TempWarningName,"w")
		if twf = -1 then
			ShowMsg(errfile, UNABLE_TO_CREATE_WARNING_FILE_1, {TempWarningName})
			if errfile != STDERR then
				ShowMsg(STDERR, UNABLE_TO_CREATE_WARNING_FILE_1, {TempWarningName})
			end if
		else
			for i = 1 to length(warning_list) do
				puts(twf, warning_list[i])
			end for
		    close(twf)
		end if
		TempWarningName = 99 -- Flag that we have done this already.
	end if

	if json_output and errfile = STDERR then
		for i = 1 to length(warning_records) do
			sequence rec = warning_records[i]
			emit_json_diagnostic("warning", "warning", rec[1], rec[2], rec[3], 1, rec[4])
		end for
		warning_records = {}
	elsif batch_job = 0 or errfile != STDERR then
		for i = 1 to length(warning_list) do
			puts(errfile, warning_list[i])
			if errfile = STDERR then
				if remainder(i, 20) = 0 and batch_job = 0 and test_only = 0 then
					ShowMsg(errfile, PRESS_ENTER_TO_CONTINUE_Q_TO_QUIT)
					c = getc(0)
					if c = 'q' then
						exit
					end if
				end if
			end if
		end for
	end if

	return length(warning_list)
end function

export procedure ShowDefines(integer errfile)
	integer c

	if errfile=0 then
		errfile = STDERR
	end if

	puts(errfile, format("\n--- [1] ---\n", {GetMsgText(DEFINED_WORDS,0)}))

	for i = 1 to length(OpDefines) do
		if find(OpDefines[i], {"_PLAT_START", "_PLAT_STOP"}) = 0 then
			printf(errfile, "%s\n", {OpDefines[i]})
		end if
	end for
	puts(errfile, "-------------------\n")

end procedure

--**
-- clean things up before quitting
export procedure Cleanup(integer status)
	integer w, show_error = 0

	ifdef EU_EX then
		-- normally the backend calls this, but execute.e needs us to call
		-- it here:
		write_coverage_db()
	end ifdef
	
	show_error = 1

	-- Sometimes (such as in the pre-processor), Cleanup can be called when
	-- src_file has not been assigned a value. object() will return 0 if the
	-- variable has never been assigned.

	if object(src_file) = 0 then
		src_file = -1
	elsif src_file >= 0 and (src_file != repl_file or not repl) then
		close(src_file)
		src_file = -1
	end if
	
	w = ShowWarnings()
	if not TRANSLATE and (BIND or show_error) and (w or Errors) then
		if not batch_job and not test_only then
			screen_output(STDERR, GetMsgText(PRESS_ENTER,0))
			getc(0) -- wait
		end if
	end if

	-- Close all files now.	
	cleanup_open_includes()
	abort(status)
end procedure

--**
-- open the error diagnostics file - normally "ex.err"
export procedure OpenErrFile()
    if TempErrFile != -1 then
		TempErrFile = open(TempErrName, "w")
	end if

	if TempErrFile = -1 then
		if length(TempErrName) > 0 then
			screen_output(STDERR, GetMsgText(CANT_CREATE_ERROR_MESSAGE_FILE_1, 0, {TempErrName}))
		end if
		abort(1) -- with no clean up
	end if
end procedure

--**
-- Show place where syntax error occurred
procedure ShowErr(integer f)
	if length(known_files) = 0 then
		return
	end if

	if ThisLine[1] = END_OF_FILE_CHAR then
		screen_output(f, GetMsgText(MSG_ENDOFFILE,0))
	else
		screen_output(f, ThisLine)
	end if

	for i = 1 to bp-2 do -- bp-1 points to last character read
		if ThisLine[i] = '\t' then
			screen_output(f, "\t")
		else
			screen_output(f, " ")
		end if
	end for

	screen_output(f, "^\n\n")
end procedure

--**
-- Handle fatal compilation errors
export procedure CompileErr(object msg, object args = {}, integer preproc = 0 )
	sequence errmsg
	sequence err_code = ""
	sequence raw_msg = ""

	if integer(msg) then
		err_code = sprintf("%04d", {msg})
		raw_msg = format(GetMsgText(msg, 0), args)
		msg = GetMsgText(msg)
		msg = format(msg, args)
	else
		msg = format(msg, args)
		raw_msg = msg
		if length(msg) >= 8 and msg[1] = '<' and equal(msg[6..8], ">::") then
			err_code = msg[2..5]
			raw_msg = text:trim(msg[9..$])
		end if
	end if

	Errors += 1
	sequence err_file = ""
	integer err_line = 0
	integer err_col = 1
	sequence src_line = ""
	if not preproc and length(known_files) and current_file_no >= 1 and current_file_no <= length(known_files) then
		err_file = known_files[current_file_no]
		err_line = line_number
		if bp > 1 then
			err_col = bp - 1
		end if
		if sequence(ThisLine) and length(ThisLine) > 0 and ThisLine[1] != END_OF_FILE_CHAR then
			src_line = ThisLine
		end if
		errmsg = sprintf("%s:%d\n%s\n", {err_file, err_line, msg})
	else
		errmsg = msg
		if length(msg) > 0 and msg[$] != '\n' then
			errmsg &= '\n'
		end if
	end if
	
	integer suppress_file = preproc or no_exerr or test_only

	if not suppress_file then
		-- try to open err file *before* displaying diagnostics on screen
		OpenErrFile() -- exits if error filename is ""
	end if

	if json_output then
		emit_json_diagnostic("error", "compile", err_code, err_file, err_line, err_col, raw_msg, src_line)
	else
		screen_output(STDERR, errmsg)
		if not preproc then
			ShowErr(STDERR)
		end if
	end if
	
	if not preproc then
		if not suppress_file then
			puts(TempErrFile, errmsg)
			ShowErr(TempErrFile)
			ShowWarnings()
			ShowDefines(TempErrFile)
			close(TempErrFile)
			TempErrFile = -2
		end if
		ifdef CRASH_ON_ERROR then
			display( call_stack() )
		end ifdef
		Cleanup(1)
	end if
	
end procedure

--**
-- report feature not supported
procedure not_supported_compile(sequence feature)
	CompileErr(MSG_1_IS_NOT_SUPPORTED_IN_EUPHORIA_FOR_2, {feature, version_name})
end procedure

--**
-- Handles internal compile-time errors
-- see RTInternal() for run-time internal errors
export procedure InternalErr(integer  msgno, object args = {})

	sequence msg
	if atom(args) then
		args = {args}
	end if

	msg = GetMsgText(msgno, 1, args)
	if TRANSLATE then
		screen_output(STDERR, GetMsgText(INTERNAL_ERRORT1, 1, {msg}))
	else
		screen_output(STDERR, GetMsgText(INTERNAL_ERROR_AT_12T3, 1, {abbreviate_path(known_files[current_file_no]), line_number, msg}))
	end if

	if not batch_job and not test_only then
		screen_output(STDERR, GetMsgText(PRESS_ENTER, 0))
		getc(0)
	end if

    -- M_CRASH = 67
	machine_proc(67, GetMsgText(FAILED_DUE_TO_INTERNAL_ERROR))
end procedure

