--****
-- # Debugging Tools
--
-- Runtime call-stack inspection and external-debugger hook API for the
-- Euphoria MT interpreter (`eui`). Allows custom debuggers (written in Euphoria
-- or compiled as a shared library/DLL) to inspect symbol tables, source lines,
-- variables, and call stacks, and to control stepping/tracing.
--
-- - **Namespace:** `debug`
-- - **Include:** `include euphoria/debug/debug.e`
-- - **Thread-Safety:** Single-thread (stores interpreter pointers, callback IDs,
--   and `showing_line` in module-level globals belonging to the thread that
--   called `initialize_debugger()`)
-- - **Platforms:** Linux, Windows, macOS, BSD (interpreter `eui` only for
--   external debugger hooks)
--
-- > [!WARNING]
-- > **Interpreter-only & single-thread:** The external debugger hook API
-- > (`M_INIT_DEBUGGER`, `initialize_debugger()`, symbol-table inspection, and
-- > step/break controls) is designed for the `eui` interpreter and must only be
-- > driven by a single thread (typically the main thread). In Euphoria MT,
-- > call `thread_id()` alongside `call_stack()` to identify which OS thread
-- > produced a stack trace.

namespace debug

include std/dll.e
include std/machine.e
include euphoria/symstruct.e

without trace

constant M_CALL_STACK = 103
constant M_THREAD_SELF = 304

--****
-- ## Call Stack Constants

--**
-- 1-based field indices for each frame returned by `call_stack()` and
-- `debugger_call_stack()`.
--
-- **See Also:**
-- `call_stack()`, `debugger_call_stack()`
public enum
	--** Index of the routine name in a call-stack frame.
	CS_ROUTINE_NAME,
	--** Index of the source file name in a call-stack frame.
	CS_FILE_NAME,
	--** Index of the source line number in a call-stack frame.
	CS_LINE_NO,
	--** (Debugger only) Pointer to the routine symbol entry.
	CS_ROUTINE_SYM,
	--** (Debugger only) Saved program counter pointer for this routine.
	CS_PC,
	--** (Debugger only) Index into the global source line table (`slist`).
	CS_GLINE,
	$

--****
-- ## `DEBUG_ROUTINE` Enum Type

--**
-- Event handler identifiers passed to `set_debug_rid()` when registering
-- Euphoria callbacks for an external debugger.
--
-- **See Also:**
-- `set_debug_rid()`, `initialize_debugger()`
public enum type DEBUG_ROUTINE
	--** Procedure `(integer gline)` called when the current global line changes.
	SHOW_DEBUG,
	--** Procedure `(atom sym, integer user_requested)` called to display a variable.
	DISPLAY_VAR,
	--** Procedure `()` called to refresh non-private/global variables.
	UPDATE_GLOBALS,
	--** Procedure `()` called when the debugger should wait for user input.
	DEBUG_SCREEN,
	--** Procedure `(atom proc_sym)` called when a routine exits and its privates should be removed.
	ERASE_PRIVATES,
	--** Procedure `(atom sym)` called when a single symbol should be removed from display.
	ERASE_SYMBOL
end type

--****
-- ## Debugging Routines

--**
-- Return the calling thread's native Euphoria MT thread ID.
--
-- On older Euphoria runtimes built without `EUMT`, returns `0`.
--
-- **Returns:**
-- `atom` — Identifier of the calling thread (`0` when `EUMT` is not defined).
--
-- **See Also:**
-- `call_stack()`, `thread_self()`, `std/thread.e`
public function thread_id()
	ifdef EUMT then
		return machine_func( M_THREAD_SELF, {} )
	elsedef
		return 0
	end ifdef
end function

--**
-- Return the current thread's call stack.
--
-- Each element is a sequence indexed by `CS_ROUTINE_NAME`, `CS_FILE_NAME`, and
-- `CS_LINE_NO`. Under Euphoria MT, each OS thread maintains its own isolated
-- call stack; use `thread_id()` to identify which thread produced it.
--
-- **Returns:**
-- `sequence` — List of call-stack frames from innermost to outermost.
--
-- **See Also:**
-- `debugger_call_stack()`, `thread_id()`, `CS_ROUTINE_NAME`, `CS_FILE_NAME`, `CS_LINE_NO`
public function call_stack()
	return machine_func( M_CALL_STACK, {} )
end function


atom
	symbol_table    = 0,
	slist           = 0,
	op_table        = 0,
	data_buffer     = 0,
	file_name_ptr   = 0,
	$

-- C routines for interfacing with the interpreter
integer
	read_object_cid   = -1,
	trace_off_cid     = -1,
	disable_trace_cid = -1,
	step_over_cid     = -1,
	abort_program_cid = -1,
	RTLookup_cid      = -1,
	get_pc_cid        = -1,
	is_novalue_cid    = -1,
	back_trace_cid    = -1,
	call_stack_cid    = -1,
	break_routine_cid = -1,
	$

integer
	show_debug_rid     = -1,
	display_var_rid    = -1,
	update_globals_rid = -1,
	debug_screen_rid   = -1,
	erase_privates_rid = -1,
	erase_symbol_rid   = -1,
	$

atom showing_line = -1

function show_debug()
	if show_debug_rid != -1 then
		showing_line = peek_pointer( data_buffer )
		call_proc( show_debug_rid, { showing_line } )
	end if
	return 0
end function

function display_var()
	if display_var_rid != -1 then
		call_proc( display_var_rid, peek_pointer( data_buffer & 2 ) )
	end if
	return 0
end function


function update_globals()
	if update_globals_rid != -1 then
		call_proc( update_globals_rid, {} )
	end if
	return 0
end function

function debug_screen()
	if debug_screen_rid != -1 then
		call_proc( debug_screen_rid, {} )
	end if
	return 0
end function

function erase_privates( atom proc_sym )
	if erase_privates_rid != -1 then
		call_proc( erase_privates_rid, { proc_sym } )
	end if
	return 0
end function

function erase_symbol( atom sym )
	if erase_symbol_rid != -1 then
		call_proc( erase_symbol_rid, { sym } )
	end if
	return 0
end function

--**
-- `machine_func()` opcode (`104`) used to initialize an external debugger
-- session and retrieve the interpreter callback pointer passed to
-- `initialize_debugger()`.
--
-- **See Also:**
-- `initialize_debugger()`, `machine_func()`
public constant M_INIT_DEBUGGER  = 104

enum type INIT_ACCESSORS 
	IA_SYMTAB,
	IA_SLIST,
	IA_OPS,
	IA_READ_OBJECT,
	IA_FILE_NAME,
	IA_TRACE_OFF,
	IA_DISABLE_TRACE,
	IA_STEP_OVER,
	IA_ABORT_PROGRAM,
	IA_RTLOOKUP,
	IA_GET_PC,
	IA_IS_NOVALUE,
	IA_CALL_STACK,
	IA_BREAK_ROUTINE,
	$
end type

enum type INIT_PARAMS
	IP_BUFFER,
	IP_SHOW_DEBUG,
	IP_DISPLAY_VAR,
	IP_UPDATE_GLOBALS,
	IP_DEBUG_SCREEN,
	IP_ERASE_PRIVATE_NAMES,
	IP_ERASE_SYMBOL,
	IP_SIZE,
	$
end type

--**
-- Initialize an external debugger session using the handle returned by
-- `machine_func(M_INIT_DEBUGGER, {})`.
--
-- Can be called from either an interpreted Euphoria debugger or a debugger
-- compiled into a DLL/SO. Captures the interpreter's symbol table, source line
-- table (`slist`), opcode table, and internal debugger helper function pointers.
--
-- > [!WARNING]
-- > Interpreter-only (`eui`). Under Euphoria MT, the returned symbol table and
-- > line table belong to the thread that calls this routine (typically the main
-- > thread).
--
-- **Parameters:**
-- - `init_ptr` (`atom`): Pointer returned by `machine_func(M_INIT_DEBUGGER, {})`.
--
-- **See Also:**
-- `M_INIT_DEBUGGER`, `set_debug_rid()`, `get_symbol_table()`, `trace()`
public procedure initialize_debugger( atom init_ptr )
	-- let the interpreter know that we're using an external debugger
	data_buffer = allocate( sizeof( C_POINTER ) )
	
	sequence init_params = repeat( 0, IP_SIZE - 1 )
	init_params[IP_BUFFER] = data_buffer
	init_params[IP_SHOW_DEBUG]          = call_back( '+' & routine_id("show_debug") )
	init_params[IP_DISPLAY_VAR]         = call_back( '+' & routine_id("display_var") )
	init_params[IP_UPDATE_GLOBALS]      = call_back( '+' & routine_id("update_globals") )
	init_params[IP_DEBUG_SCREEN]        = call_back( '+' & routine_id("debug_screen") )
	init_params[IP_ERASE_PRIVATE_NAMES] = call_back( '+' & routine_id("erase_privates") )
	init_params[IP_ERASE_SYMBOL]        = call_back( '+' & routine_id("erase_symbol") )
	
	
	sequence init_data = c_func( define_c_func( "", { '+', init_ptr}, { E_SEQUENCE }, E_SEQUENCE ), { init_params } )
	symbol_table       = init_data[IA_SYMTAB]
	slist              = init_data[IA_SLIST]
	op_table           = init_data[IA_OPS]
	read_object_cid    = define_c_func( "", { '+', init_data[IA_READ_OBJECT] }, { C_POINTER }, E_OBJECT )
	file_name_ptr      = init_data[IA_FILE_NAME]
	trace_off_cid      = define_c_proc( "", { '+', init_data[IA_TRACE_OFF] }, {} )
	disable_trace_cid  = define_c_proc( "", { '+', init_data[IA_DISABLE_TRACE] }, {} )
	step_over_cid      = define_c_proc( "", { '+', init_data[IA_STEP_OVER] }, {} )
	abort_program_cid  = define_c_proc( "", { '+', init_data[IA_ABORT_PROGRAM] }, {} )
	RTLookup_cid       = define_c_func( "", { '+', init_data[IA_RTLOOKUP] }, 
			{ C_POINTER, C_INT, C_POINTER, C_POINTER, C_INT, C_ULONG}, C_POINTER )
	get_pc_cid         = define_c_func( "", { '+', init_data[IA_GET_PC] }, {}, C_POINTER )
	is_novalue_cid     = define_c_func( "", { '+', init_data[IA_IS_NOVALUE] }, { C_POINTER }, C_INT )
	call_stack_cid     = define_c_func( "", { '+', init_data[IA_CALL_STACK] }, { C_INT }, E_OBJECT )
	break_routine_cid  = define_c_func( "", { '+', init_data[IA_BREAK_ROUTINE] }, { C_POINTER, C_INT }, C_INT )
	
end procedure


--**
-- Register a Euphoria routine ID to handle a specific external debugger event.
--
-- **Parameters:**
-- - `rtn` (`DEBUG_ROUTINE`): Enum identifying which debugger callback slot to
--   set (`SHOW_DEBUG`, `DISPLAY_VAR`, `UPDATE_GLOBALS`, `DEBUG_SCREEN`,
--   `ERASE_PRIVATES`, or `ERASE_SYMBOL`).
-- - `rid` (`integer`): `routine_id()` of the handler procedure to invoke.
--
-- **See Also:**
-- `DEBUG_ROUTINE`, `initialize_debugger()`
public procedure set_debug_rid( DEBUG_ROUTINE rtn, integer rid )
	switch rtn do
		case SHOW_DEBUG then
			show_debug_rid = rid
		case DISPLAY_VAR then
			display_var_rid = rid
		case UPDATE_GLOBALS then
			update_globals_rid = rid
		case DEBUG_SCREEN then
			debug_screen_rid = rid
		case ERASE_PRIVATES then
			erase_privates_rid = rid
		case ERASE_SYMBOL then
			erase_symbol_rid = rid
	end switch
end procedure

--**
-- Read the current Euphoria runtime value held by a variable symbol pointer.
--
-- **Parameters:**
-- - `sym` (`atom`): Pointer to a symbol table entry.
--
-- **Returns:**
-- `object` — Value stored in `sym`, or `0` if `sym = 0` or the debugger is not
-- initialized.
--
-- **See Also:**
-- `is_novalue()`, `is_variable()`, `symbol_lookup()`
public function read_object( atom sym )
	if sym = 0 or read_object_cid = -1 then
		return 0
	end if
	return c_func( read_object_cid, { sym } )
end function

--**
-- Turn interactive tracing off (equivalent to choosing `q` in the debugger;
-- tracing can still be re-enabled later by `trace()`).
--
-- **See Also:**
-- `disable_trace()`, `step_over()`, `abort_program()`, `trace()`
public procedure trace_off()
	c_proc( trace_off_cid, {} )
end procedure

--**
-- Permanently disable tracing for the remainder of the program run
-- (equivalent to `Q` in the built-in debugger).
--
-- **See Also:**
-- `trace_off()`, `abort_program()`, `trace()`
public procedure disable_trace()
	c_proc( disable_trace_cid, {} )
end procedure

--**
-- Instruct the interpreter to step over the routine call on the current line
-- instead of stepping into it.
--
-- **See Also:**
-- `trace_off()`, `break_routine()`, `get_current_line()`
public procedure step_over()
	c_proc( step_over_cid, {} )
end procedure

--**
-- Immediately abort the debugged program.
--
-- **See Also:**
-- `trace_off()`, `disable_trace()`, `abort()`
public procedure abort_program()
	c_proc( abort_program_cid, {} )
end procedure

--**
-- Return the global line-table index (`slist` index) most recently passed to
-- the `SHOW_DEBUG` callback.
--
-- **Returns:**
-- `atom` — Current global line index, or `-1` before the first break.
--
-- **See Also:**
-- `get_file_line()`, `get_file_no()`, `get_source()`, `symbol_lookup()`
public function get_current_line()
	return showing_line
end function

--**
-- Look up a runtime symbol by name in the scope of `line` and `pc`.
--
-- Wraps the interpreter's internal `RTLookup()` helper.
--
-- **Parameters:**
-- - `name` (`sequence`): Identifier name to resolve.
-- - `line` (`integer`, default `get_current_line()`): Global line index used
--   to determine file and scope.
-- - `pc` (`atom`, default `get_pc()`): Program counter pointer for local scope.
--
-- **Returns:**
-- `atom` — Pointer to the matching symbol table entry, or `0` if not found or
-- if the debugger is not initialized.
--
-- **See Also:**
-- `read_object()`, `get_name()`, `get_pc()`, `get_current_line()`, `get_symbol_table()`
public function symbol_lookup( sequence name, integer line = get_current_line(), atom pc = get_pc() )
	if symbol_table = 0 or line <= 0 or RTLookup_cid = -1 then
		return 0
	end if
	atom name_ptr = allocate_string( name, 1 )
	
-- 	symtab_ptr RTLookup(char *name, int file, intptr_t *pc, symtab_ptr routine, int stlen, unsigned long current_line )
	return c_func( RTLookup_cid, { name_ptr, get_file_no( line ), pc, 0, peek_pointer( symbol_table) , line } )
end function

--**
-- Return the interpreter's current program counter pointer.
--
-- **Returns:**
-- `atom` — Current PC pointer, or `0` if the debugger is not initialized.
--
-- **See Also:**
-- `symbol_lookup()`, `get_current_line()`
public function get_pc()
	if get_pc_cid = -1 then
		return 0
	end if
	return c_func( get_pc_cid, {} )
end function

--**
-- Test whether a variable symbol currently holds `NOVALUE` (unassigned).
--
-- **Parameters:**
-- - `sym_ptr` (`atom`): Pointer to a symbol table entry.
--
-- **Returns:**
-- `integer` — Nonzero (`1`) if unassigned, `sym_ptr = 0`, or the debugger is
-- not initialized; `0` if the variable has an assigned value.
--
-- **See Also:**
-- `read_object()`, `is_variable()`
public function is_novalue( atom sym_ptr )
	if sym_ptr = 0 or is_novalue_cid = -1 then
		return 1
	end if
	return c_func( is_novalue_cid, { sym_ptr } )
end function

--**
-- Return the detailed call stack for an external debugger session.
--
-- Includes the debugger-only frame fields (`CS_ROUTINE_SYM`, `CS_PC`,
-- `CS_GLINE`). Under `ifdef EUI`, strips debugger-internal frames from the top
-- of the stack.
--
-- **Returns:**
-- `sequence` — Call-stack frames indexed by the `CS_*` constants.
--
-- **See Also:**
-- `call_stack()`, `CS_ROUTINE_SYM`, `CS_PC`, `CS_GLINE`
public function debugger_call_stack()
	sequence stack = c_func( call_stack_cid, { 1 } )
	ifdef EUI then
		-- if using an interpreted debugger, strip off debugger junk
		-- from the top of the stack:
		for i = 1 to length( stack ) do
			if length( stack[i][2] ) = 0 then
				stack = remove( stack, 1, i )
				exit
			end if
		end for
	end ifdef
	return stack
end function

--**
-- Enable or disable a debugger breakpoint on a routine symbol.
--
-- **Parameters:**
-- - `routine_sym` (`atom`): Pointer to the routine's symbol table entry.
-- - `enable` (`integer`): Nonzero to enable the breakpoint, `0` to disable it.
--
-- **Returns:**
-- `integer` — Status returned by the interpreter's `break_routine` helper.
--
-- **See Also:**
-- `step_over()`, `symbol_lookup()`, `get_parameter_syms()`
public function break_routine( atom routine_sym, integer enable )
	return c_func( break_routine_cid, { routine_sym, enable } )
end function

--**
-- Return the identifier name of a symbol table entry.
--
-- **Parameters:**
-- - `sym` (`atom`): Nonzero pointer to a symbol table entry.
--
-- **Returns:**
-- `sequence` — Symbol name string read from `ST_NAME`.
--
-- **See Also:**
-- `symbol_lookup()`, `get_next()`, `euphoria/symstruct.e`
public function get_name( atom sym )
	return peek_string( peek_pointer( sym + ST_NAME ) )
end function

--**
-- Return the source text for a global line-table index.
--
-- **Parameters:**
-- - `line` (`integer`): Global line index in `slist`.
--
-- **Returns:**
-- `sequence` — Source line text read from `SL_SRC`.
--
-- **See Also:**
-- `get_file_no()`, `get_file_line()`, `get_current_line()`, `euphoria/symstruct.e`
public function get_source( integer line )
	return peek_string( peek_pointer( slist + SL_SIZE * line + SL_SRC ) )
end function

--**
-- Return the file table index for a global line-table index.
--
-- **Parameters:**
-- - `line` (`integer`): Global line index in `slist`.
--
-- **Returns:**
-- `integer` — File index byte read from `SL_FILE_NO`.
--
-- **See Also:**
-- `get_file_name()`, `get_file_line()`, `get_source()`
public function get_file_no( integer line )
	return peek( slist + line * SL_SIZE + SL_FILE_NO )
end function

--**
-- Return the source file path for a file table index.
--
-- **Parameters:**
-- - `file_no` (`integer`): File table index returned by `get_file_no()`.
--
-- **Returns:**
-- `sequence` — Source file name/path string.
--
-- **See Also:**
-- `get_file_no()`, `get_file_line()`
public function get_file_name( integer file_no )
	return peek_string( peek_pointer( file_name_ptr + sizeof( C_POINTER ) * file_no ) )
end function

--**
-- Return the 1-based file-local line number for a global line-table index.
--
-- **Parameters:**
-- - `line` (`integer`): Global line index in `slist`.
--
-- **Returns:**
-- `integer` — Line number within the corresponding source file (`SL_LINE`).
--
-- **See Also:**
-- `get_file_no()`, `get_file_name()`, `get_source()`, `get_current_line()`
public function get_file_line( integer line )
	return peek2u( slist + line * SL_SIZE + SL_LINE )
end function

--**
-- Return the next symbol pointer in the symbol table linked list.
--
-- **Parameters:**
-- - `sym` (`atom`): Pointer to a symbol table entry (or `0`).
--
-- **Returns:**
-- `atom` — Pointer from `ST_NEXT`, or `0` if `sym = 0` or at end of list.
--
-- **See Also:**
-- `get_symbol_table()`, `get_name()`, `euphoria/symstruct.e`
public function get_next( atom sym )
	if sym = 0 then
		return 0
	end if
	return peek_pointer( sym + ST_NEXT )
end function

--**
-- Test whether a symbol table entry represents a variable (`ST_TOKEN = -100`).
--
-- **Parameters:**
-- - `sym_ptr` (`atom`): Pointer to a symbol table entry (or `0`).
--
-- **Returns:**
-- `integer` — `1` if `sym_ptr` is a variable symbol, otherwise `0`.
--
-- **See Also:**
-- `is_novalue()`, `read_object()`, `get_parameter_syms()`
public function is_variable( atom sym_ptr )
	if sym_ptr = 0 then
		return 0
	end if
	
	return -100 = peek4s( sym_ptr + ST_TOKEN )
end function

--**
-- Return the symbol pointers for a routine's parameters.
--
-- Reads `ST_NUM_ARGS` and walks `ST_NEXT` collecting private (`SC_PRIVATE = 3`)
-- parameter symbol entries.
--
-- **Parameters:**
-- - `rtn_sym` (`atom`): Pointer to a routine symbol table entry (or `0`).
--
-- **Returns:**
-- `sequence` — List of parameter symbol pointers (empty if `rtn_sym = 0`).
--
-- **See Also:**
-- `get_name()`, `read_object()`, `get_next()`, `euphoria/symstruct.e`
public function get_parameter_syms( atom rtn_sym )
	if rtn_sym = 0 then
		return {}
	end if
	integer param_count = peek4u( rtn_sym + ST_NUM_ARGS )
	sequence syms = {}
	atom next_sym = peek_pointer( rtn_sym + ST_NEXT )
	for i = 1 to param_count do
		while next_sym != 0 and peek( next_sym + ST_SCOPE ) != 3 do -- SC_PRIVATE = 3
			next_sym = peek_pointer( next_sym + ST_NEXT )
		end while
		if next_sym = 0 then
			exit
		end if
		syms = append( syms, next_sym )
		next_sym = peek_pointer( next_sym + ST_NEXT )
	end for
	return syms
end function

--**
-- Return the base pointer to the interpreter's symbol table captured during
-- `initialize_debugger()`.
--
-- **Returns:**
-- `atom` — Symbol table pointer, or `0` if not yet initialized.
--
-- **See Also:**
-- `initialize_debugger()`, `symbol_lookup()`, `get_next()`, `euphoria/symstruct.e`
public function get_symbol_table()
	return symbol_table
end function
