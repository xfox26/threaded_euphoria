include std/unittest.e

include euphoria/tokenize.e

sequence tokens

tokens = tokenize_string("abc+=10")

test_equal("tok_parse id #1",   T_IDENTIFIER, tokens[1][1][TTYPE])
test_equal("tok_parse +=",      T_PLUSEQ,     tokens[1][2][TTYPE])
test_equal("tok_parse integer", T_NUMBER,     tokens[1][3][TTYPE])

tokens = tokenize_string(`abc = "John"`)
test_equal("tok_parse id #2", T_IDENTIFIER, tokens[1][1][TTYPE])
test_equal("tok_parse =",     T_EQ,         tokens[1][2][TTYPE])
test_equal("tok_parse str",   T_STRING,     tokens[1][3][TTYPE])
test_equal("tok_parse str val", "John",     tokens[1][3][TDATA])

-- ticket:429
tokens = tokenize_string("puts(1, `hello`)")
test_equal("tok_parse `hello` (#429)", "hello", tokens[1][5][TDATA])

-- ticket:430
tokens = tokenize_string("`\\n\nHello`")
test_equal("tok_parse `\\nHello` (#430)", "\\n\nHello", tokens[1][1][TDATA])

-- ticket:431
tokenize:keep_newlines()
tokens = tokenize_string("abc=`\\x44Hello`\n? abc")
test_equal("tok_parse (#431) #1", 7, length(tokens[1]))
test_equal("tok_parse (#431) #2", `\x44Hello`, tokens[1][3][TDATA])
test_equal("tok_parse (#431) #3", T_QPRINT, tokens[1][5][TTYPE])

-- ticket:434
tokenize:string_numbers()
tokens = tokenize_string("integer a = #00A, b = 003")
test_equal("tok_parse (#434) #1", "#00A", tokens[1][4][TDATA])
test_equal("tok_parse (#434) #2", "003", tokens[1][8][TDATA])

-- ticket:435
tokenize:string_numbers()
tokens = tokenize_string("0b010, 0t017, 0d019, 0x01F")
test_equal("tok_parse (#435) #1", "0b010", tokens[1][1][TDATA])
test_equal("tok_parse (#435) #2", "0t017", tokens[1][3][TDATA])
test_equal("tok_parse (#435) #3", "0d019", tokens[1][5][TDATA])
test_equal("tok_parse (#435) #4", "0x01F", tokens[1][7][TDATA])

-- ticket:439
tokenize:string_numbers() 
tokens = tokenize_string("abc = x[1..5]") 
 
test_equal("tok_parse 1..5 #1",   "1", tokens[1][5][TDATA]) 
test_equal("tok_parse 1..5 #2",   "..", tokens[1][6][TDATA]) 
test_equal("tok_parse 1..5 #3",   "5", tokens[1][7][TDATA]) 
 
tokenize:string_numbers() 
tokens = tokenize_string("abc = x[1..$]") 
 
test_equal("tok_parse [1..$] #1",   "$", tokens[1][7][TDATA]) 

-- ticket:440
tokenize:string_numbers(0) 
tokens = tokenize_string("abc = 21 * .001 + 1e-1") 
 
test_equal("tok_parse 1e #1", 21, tokens[1][3][TDATA]) 
test_equal("tok_parse 1e #2", 0.001, tokens[1][5][TDATA]) 
test_equal("tok_parse 1e #3", 1e-1, tokens[1][7][TDATA]) 

tokenize:string_numbers(0)
tokenize:keep_newlines(0)
tokens = tokenize_string("\n\np[1][2..3]")
test_equal("tokenize_string ticket #549, 1", 9, length(tokens[1]))
test_equal("tokenize_string ticket #549, 2", 2, tokens[1][6][TDATA])
test_equal("tokenize_string ticket #549, 3", T_SLICE, tokens[1][7][TTYPE])
test_equal("tokenize_string ticket #549, 4", 3, tokens[1][8][TDATA])

tokenize_string( "'\\" )
test_pass("no infinite loop with a line ending in singlequote-backslash")
tokenize_string( `"\` )
test_pass("no infinite loop with a line ending in singlequote-backslash")

string_numbers( 1 )
{ tokens } = tokenize_string( ".1" )
test_equal( "don't prepend zero to FP numbers", ".1", tokens[1][TDATA] )

-- === Threaded Euphoria & regression tests ===
include euphoria/keywords.e
include std/thread.e

-- Missing compiler builtins added to keywords:builtins
test_true("keywords:builtins includes find_from",  find("find_from",  keywords:builtins) > 0)
test_true("keywords:builtins includes match_from", find("match_from", keywords:builtins) > 0)
test_true("keywords:builtins includes profile",    find("profile",    keywords:builtins) > 0)
test_true("keywords:builtins includes warning",    find("warning",    keywords:builtins) > 0)

-- Option A separation: stdlib thread symbols live in separate constants
test_equal("thread_create not in builtins", 0, find("thread_create", keywords:builtins))
test_true("thread_create in thread_routines", find("thread_create", keywords:thread_routines) > 0)
test_true("chan_select in thread_routines",   find("chan_select",   keywords:thread_routines) > 0)
test_true("try_call in thread_routines",      find("try_call",      keywords:thread_routines) > 0)
test_true("par_map in thread_routines",       find("par_map",       keywords:thread_routines) > 0)
test_true("process_run in thread_routines",   find("process_run",   keywords:thread_routines) > 0)
test_true("JOIN_OK in thread_constants",      find("JOIN_OK",       keywords:thread_constants) > 0)
test_true("THREAD_RUNNING in thread_constants", find("THREAD_RUNNING", keywords:thread_constants) > 0)
test_true("TRY_OK in thread_constants",       find("TRY_OK",        keywords:thread_constants) > 0)
test_true("PROC_OK in thread_constants",      find("PROC_OK",       keywords:thread_constants) > 0)

-- Default behavior keeps thread symbols as T_IDENTIFIER
atom tstate = tokenize:new()
{ tokens } = tokenize_string("thread_create(rid, {}, 1) JOIN_OK", tstate)
test_equal("thread_create default T_IDENTIFIER", T_IDENTIFIER, tokens[1][TTYPE])
test_equal("JOIN_OK default T_IDENTIFIER",       T_IDENTIFIER, tokens[10][TTYPE])

-- Opt-in classification
tokenize:keep_thread_routines(1, tstate)
tokenize:keep_thread_constants(1, tstate)
{ tokens } = tokenize_string("thread_create(rid, {}, 1) JOIN_OK", tstate)
test_equal("thread_create T_THREAD_ROUTINE",  T_THREAD_ROUTINE,  tokens[1][TTYPE])
test_equal("JOIN_OK T_THREAD_CONSTANT",       T_THREAD_CONSTANT, tokens[10][TTYPE])

-- '==' must NOT be tokenized as T_PLUS
{ tokens } = tokenize_string("a == b", tstate)
test_equal("== yields 4 tokens", 4, length(tokens))
test_equal("== first is T_EQ",   T_EQ, tokens[2][TTYPE])
test_equal("== second is T_EQ",  T_EQ, tokens[3][TTYPE])

-- Prefixed numbers with string_numbers(0)
tokenize:string_numbers(0, tstate)
{ tokens } = tokenize_string("0b1010, 0t17, 0d42, 0x1F", tstate)
test_equal("0b1010 -> 10", 10, tokens[1][TDATA])
test_equal("0t17 -> 15",   15, tokens[3][TDATA])
test_equal("0d42 -> 42",   42, tokens[5][TDATA])
test_equal("0x1F -> 31",   31, tokens[7][TDATA])

-- Invalid digit after 0b must not absorb '2'
{ tokens } = tokenize_string("0b102", tstate)
test_equal("0b102 stops before 2", 2, tokens[1][TDATA])

-- Scientific notation preserved in string_numbers(1) mode
tokenize:string_numbers(1, tstate)
{ tokens } = tokenize_string("1e-1 2.5e+3", tstate)
test_equal("sci notation #1 count", 2, length(tokens))
test_equal("sci notation #1 val",   "1e-1",   tokens[1][TDATA])
test_equal("sci notation #1 form",  TF_ATOM,  tokens[1][TFORM])
test_equal("sci notation #2 val",   "2.5e+3", tokens[2][TDATA])
test_equal("sci notation #2 form",  TF_ATOM,  tokens[2][TFORM])

-- error_string covers all error codes
test_true("error_string ERR_EOF_STRING", length(error_string(ERR_EOF_STRING)) > 0)
test_true("error_string ERR_HEX_STRING", length(error_string(ERR_HEX_STRING)) > 0)

-- token_names includes T_TEXT, T_THREAD_ROUTINE, T_THREAD_CONSTANT
test_equal("token_names T_TEXT",            "T_TEXT",            token_names[T_TEXT])
test_equal("token_names T_THREAD_ROUTINE",  "T_THREAD_ROUTINE",  token_names[T_THREAD_ROUTINE])
test_equal("token_names T_THREAD_CONSTANT", "T_THREAD_CONSTANT", token_names[T_THREAD_CONSTANT])

-- SUBSCRIPT and INCLUDE_NEXT reset between tokenize_string calls
tokenize:string_numbers(0, tstate)
tokens = tokenize_string("x[1", tstate)
{ tokens } = tokenize_string("1.5", tstate)
test_equal("SUBSCRIPT reset allows float", 1.5, tokens[1][TDATA])

tokens = tokenize_string("include", tstate)
{ tokens } = tokenize_string("if x then", tstate)
test_equal("INCLUDE_NEXT reset keeps keyword", T_KEYWORD, tokens[1][TTYPE])

-- Multiline token tracking isolated per state handle
atom ms1 = tokenize:new()
atom ms2 = tokenize:new()
tokenize:keep_comments(1, ms1)
tokenize:keep_comments(1, ms2)
tokens = tokenize_string("/* open comment", ms1)
test_equal("ms1 has multiline comment", TF_COMMENT_MULTIPLE, tokenize:last_multiline_token(ms1))
test_equal("zero-arg last_multiline_token matches last state", TF_COMMENT_MULTIPLE, tokenize:last_multiline_token())
tokens = tokenize_string("integer x = 1", ms2)
test_equal("ms2 unaffected by ms1", 0, tokenize:last_multiline_token(ms2))
test_equal("ms1 still preserved", TF_COMMENT_MULTIPLE, tokenize:last_multiline_token(ms1))

-- Multi-thread safety check
function tok_worker(integer n)
	atom st = tokenize:new()
	tokenize:keep_thread_routines(1, st)
	tokenize:keep_thread_constants(1, st)
	for i = 1 to n do
		sequence r = tokenize:tokenize_string("thread_create(rid, {}, 1) == JOIN_OK", st)
		if r[1][1][TTYPE] != T_THREAD_ROUTINE or r[1][10][TTYPE] != T_EQ or r[1][11][TTYPE] != T_EQ or r[1][12][TTYPE] != T_THREAD_CONSTANT then
			return 0
		end if
	end for
	return 1
end function

atom w1 = thread_create(routine_id("tok_worker"), {50}, 1)
atom w2 = thread_create(routine_id("tok_worker"), {50}, 1)
test_equal("worker 1 tokenize ok", {JOIN_OK, 1}, thread_join(w1))
test_equal("worker 2 tokenize ok", {JOIN_OK, 1}, thread_join(w2))

test_report()

