include std/unittest.e
include std/thread.e
include std/eumem.e
include euphoria/syncolor.e
include euphoria/debug/debug.e

constant C_NORMAL  = 1
constant C_COMMENT = 2
constant C_KEYWORD = 3
constant C_BUILTIN = 4
constant C_STRING  = 5
constant C_THREAD  = 6

function find_seg_color(sequence segs, sequence needle)
	for i = 1 to length(segs) do
		if match(needle, segs[i][2]) > 0 then
			return segs[i][1]
		end if
	end for
	return -1
end function

syncolor:set_colors({
	{"NORMAL",  C_NORMAL},
	{"COMMENT", C_COMMENT},
	{"KEYWORD", C_KEYWORD},
	{"BUILTIN", C_BUILTIN},
	{"STRING",  C_STRING},
	{"BRACKET", {C_NORMAL, C_COMMENT, C_KEYWORD}}
})

atom s = syncolor:new()

-- KEYWORD_COLOR and BUILTIN_COLOR must be distinct (bugfix regression)
-- Note: 'integer' is a compiler builtin type (source/keylist.e), 'constant' is a keyword.
sequence segs = syncolor:SyntaxColor("constant x = length(\"hi\")\n", s)
test_equal("keyword uses KEYWORD_COLOR", C_KEYWORD, find_seg_color(segs, "constant"))
test_equal("builtin uses BUILTIN_COLOR", C_BUILTIN, find_seg_color(segs, "length"))
test_equal("string uses STRING_COLOR",   C_STRING,  find_seg_color(segs, "\"hi\""))

-- THREAD_COLOR defaults to tracking BUILTIN_COLOR
segs = syncolor:SyntaxColor("atom t = thread_create(rid, {}, 1) -- JOIN_OK\n", s)
test_equal("thread routine tracks BUILTIN_COLOR", C_BUILTIN, find_seg_color(segs, "thread_create"))

segs = syncolor:SyntaxColor("if r[1] = JOIN_OK then\n", s)
test_equal("thread constant tracks BUILTIN_COLOR", C_BUILTIN, find_seg_color(segs, "JOIN_OK"))

-- Explicit THREAD color override works independently of BUILTIN_COLOR
syncolor:set_colors({{"THREAD", C_THREAD}})
segs = syncolor:SyntaxColor("length(s) thread_join(t) JOIN_OK\n", s)
test_equal("builtin stays BUILTIN_COLOR",      C_BUILTIN, find_seg_color(segs, "length"))
test_equal("thread routine uses THREAD_COLOR", C_THREAD,  find_seg_color(segs, "thread_join"))
test_equal("thread constant uses THREAD_COLOR", C_THREAD, find_seg_color(segs, "JOIN_OK"))

-- keep_thread_symbols(0) disables thread coloring
syncolor:keep_thread_symbols(0, s)
segs = syncolor:SyntaxColor("thread_join(t) JOIN_OK\n", s)
test_equal("thread_join normal when disabled", C_NORMAL, find_seg_color(segs, "thread_join"))
test_equal("JOIN_OK normal when disabled",     C_NORMAL, find_seg_color(segs, "JOIN_OK"))
syncolor:keep_thread_symbols(1, s)

-- reset() must reuse the existing tokenizer handle (no leak)
atom tok_before = eumem:ram_space[s][1]
syncolor:reset(s)
atom tok_after = eumem:ram_space[s][1]
test_equal("reset() reuses tokenizer handle", tok_before, tok_after)

-- Unmatched closing brackets must not drive bracket level negative
segs = syncolor:SyntaxColor(")) (x)\n", s)
test_equal("unmatched ) does not break next (", C_NORMAL, find_seg_color(segs, "("))

-- Multiline comment propagation via last_multiline_token()
syncolor:reset(s)
segs = syncolor:SyntaxColor("/* start\n", s)
test_equal("multiline start color", C_COMMENT, find_seg_color(segs, "/*"))
integer ml = tokenize:last_multiline_token()
test_equal("multiline token returned", tokenize:TF_COMMENT_MULTIPLE, ml)
segs = syncolor:SyntaxColor("continued */\n", s, ml)
test_equal("multiline continuation color", C_COMMENT, find_seg_color(segs, "continued"))

-- Multi-thread safety for syncolor
function color_worker(integer n)
	atom st = syncolor:new()
	syncolor:set_colors({
		{"NORMAL",  C_NORMAL},
		{"COMMENT", C_COMMENT},
		{"KEYWORD", C_KEYWORD},
		{"BUILTIN", C_BUILTIN},
		{"STRING",  C_STRING},
		{"THREAD",  C_THREAD},
		{"BRACKET", {C_NORMAL}}
	})
	for i = 1 to n do
		sequence res = syncolor:SyntaxColor("integer k = length(a) chan_send(c, 1)\n", st)
		if find_seg_color(res, "length") != C_BUILTIN or find_seg_color(res, "chan_send") != C_THREAD then
			return 0
		end if
	end for
	return 1
end function

atom cw1 = thread_create(routine_id("color_worker"), {40}, 1)
atom cw2 = thread_create(routine_id("color_worker"), {40}, 1)
test_equal("worker 1 syncolor ok", {JOIN_OK, 1}, thread_join(cw1))
test_equal("worker 2 syncolor ok", {JOIN_OK, 1}, thread_join(cw2))

-- debug.e modernized checks & safe guards
test_equal("debug:thread_id matches thread_self", thread_self(), debug:thread_id())
test_equal("debug:get_next(0) safe", 0, debug:get_next(0))
test_equal("debug:get_parameter_syms(0) safe", {}, debug:get_parameter_syms(0))
test_equal("debug:symbol_lookup uninit safe", 0, debug:symbol_lookup("x", 1, 0))
test_equal("debug:read_object uninit safe", 0, debug:read_object(0))
test_equal("debug:is_novalue(0) safe", 1, debug:is_novalue(0))

ifdef EUI then
	sequence cs = debug:call_stack()
	test_true("debug:call_stack non-empty on main thread", length(cs) >= 1)

	function dbg_worker()
		return {debug:thread_id(), length(debug:call_stack())}
	end function

	atom dw = thread_create(routine_id("dbg_worker"), {}, 1)
	sequence dres = thread_join(dw)
	test_equal("debug worker joined ok", JOIN_OK, dres[1])
	test_true("debug worker has distinct thread_id", dres[2][1] != debug:thread_id())
	test_true("debug worker has non-empty call_stack", dres[2][2] >= 1)
end ifdef

test_report()
