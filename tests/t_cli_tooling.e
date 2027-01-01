include std/unittest.e
include std/io.e
include std/filesys.e
include std/search.e
include std/text.e
include std/os.e
include std/process.e

-- Run CLI tooling tests only when interpreted under eui (so command_line()[1] is eui/eui.exe)
ifdef EUI then
	sequence cl = command_line()
	sequence eui_bin = cl[1]
	sequence bin_dir = pathname(eui_bin)
	sequence sep = SLASH & ""
	if length(bin_dir) > 0 and not find(bin_dir[$], "/\\") then
		bin_dir &= SLASH
	end if

	sequence euc_bin
	ifdef WINDOWS then
		euc_bin = bin_dir & "euc.exe"
	elsedef
		euc_bin = bin_dir & "euc"
	end ifdef

	sequence inc_dir = ".." & SLASH & "include"
	sequence work_dir = temp_file(".", "t_cli_tmp_", "")
	create_directory(work_dir)
	create_directory(work_dir & SLASH & "proj")
	create_directory(work_dir & SLASH & "proj" & SLASH & "lib")
	create_directory(work_dir & SLASH & "cwd_other")

	function quote(sequence s)
		if find(' ', s) then
			return "\"" & s & "\""
		end if
		return s
	end function

	function run_capture(sequence cmd, sequence unused_out_file = "")
		if length(unused_out_file) then end if
		sequence pr = process_run(cmd, 15)
		return {pr[2], pr[3] & pr[4]}
	end function

	sequence out_f = work_dir & SLASH & "out.txt"

	-- 1. [UP-IMP-002] eui --dump-builtins
	sequence res = run_capture(quote(eui_bin) & " -batch --dump-builtins", out_f)
	test_equal("--dump-builtins exit 0", 0, res[1])
	test_true("--dump-builtins has schema_version", match("\"schema_version\":1", res[2]) > 0)
	test_true("--dump-builtins has product Euphoria MT", match("\"product\":\"Euphoria MT\"", res[2]) > 0)
	test_true("--dump-builtins has contextual_keywords", match("\"contextual_keywords\":[\"as\",\"namespace\"]", res[2]) > 0)
	test_true("--dump-builtins has find arity/defaults", match("\"name\":\"find\",\"kind\":\"function\",\"arity\":3,\"min_args\":2,\"max_args\":3,\"default_arg_indices\":[3]", res[2]) > 0)
	test_true("--dump-builtins has stdlib_concurrency", match("\"thread_create\"", res[2]) > 0 and match("\"JOIN_OK\"", res[2]) > 0)

	-- 2. [UP-IMP-008] relative -i inside eu.cfg resolved against eu.cfg directory
	write_file(work_dir & SLASH & "proj" & SLASH & "lib" & SLASH & "mathx.e",
		"public function add1(integer x)\nreturn x + 1\nend function\n", TEXT_MODE)
	write_file(work_dir & SLASH & "proj" & SLASH & "eu.cfg", "-i lib\n", TEXT_MODE)
	write_file(work_dir & SLASH & "proj" & SLASH & "clean.ex",
		"include mathx.e\ninteger v = add1(41)\n", TEXT_MODE)

	sequence saved_dir = current_dir()
	sequence rel_eui = eui_bin
	if not absolute_path(rel_eui) and (find('/', rel_eui) or find('\\', rel_eui)) then
		rel_eui = ".." & SLASH & ".." & SLASH & rel_eui
	end if
	sequence rel_inc = ".." & SLASH & ".." & SLASH & inc_dir
	chdir(work_dir & SLASH & "cwd_other")
	res = run_capture(quote(rel_eui) & " -batch -test -i " & quote(rel_inc) &
		" -c .." & SLASH & "proj" & SLASH & "eu.cfg .." & SLASH & "proj" & SLASH & "clean.ex", "cfg_out.txt")
	test_equal("relative -i in eu.cfg succeeds from other cwd", 0, res[1])
	delete_file("cfg_out.txt")

	-- 3. [UP-IMP-005] -test suppresses ex.err & -no-exerr suppresses runtime ex.err
	write_file("bad_syn.ex", "integer x = ???\n", TEXT_MODE)
	res = run_capture(quote(rel_eui) & " -batch -test -i " & quote(rel_inc) & " bad_syn.ex", "syn_out.txt")
	test_true("-test syntax error returns nonzero", res[1] != 0)
	test_equal("-test does not create ex.err", 0, file_exists("ex.err"))

	write_file("bad_rt.ex", "without inline\nprocedure boom(integer a, integer b)\n? a / b\nend procedure\nboom(1, 0)\n", TEXT_MODE)
	res = run_capture(quote(rel_eui) & " -batch -no-exerr -i " & quote(rel_inc) & " bad_rt.ex", "rt_out.txt")
	test_true("-no-exerr runtime error returns nonzero", res[1] != 0)
	test_equal("-no-exerr does not create ex.err", 0, file_exists("ex.err"))

	-- 4. [UP-IMP-001] --json compile error, missing file, warning, and runtime error
	res = run_capture(quote(rel_eui) & " -batch -test --json -i " & quote(rel_inc) & " bad_syn.ex", "jsyn_out.txt")
	test_true("--json compile error nonzero", res[1] != 0)
	test_true("--json compile has severity error", match("\"severity\":\"error\"", res[2]) > 0)
	test_true("--json compile has kind compile", match("\"kind\":\"compile\"", res[2]) > 0)
	test_true("--json compile has line 1", match("\"line\":1,", res[2]) > 0)
	test_equal("--json -test does not create ex.err", 0, file_exists("ex.err"))

	res = run_capture(quote(rel_eui) & " -batch -test --json -i " & quote(rel_inc) & " no_such_file.ex", "jmiss_out.txt")
	test_true("--json missing file nonzero", res[1] != 0)
	test_true("--json missing file emits json", match("\"kind\":\"compile\"", res[2]) > 0 and match("no_such_file.ex", res[2]) > 0)

	write_file("warn.ex", "with warning\ninteger unused_var = 42\n", TEXT_MODE)
	res = run_capture(quote(rel_eui) & " -batch -test --json -strict -i " & quote(rel_inc) & " warn.ex", "jwarn_out.txt")
	test_equal("--json warning exit 0", 0, res[1])
	test_true("--json warning emits warning json", match("\"severity\":\"warning\"", res[2]) > 0 and match("unused_var", res[2]) > 0)

	res = run_capture(quote(rel_eui) & " -batch --json -no-exerr -i " & quote(rel_inc) & " bad_rt.ex", "jrt_out.txt")
	test_true("--json runtime error nonzero", res[1] != 0)
	test_true("--json runtime has kind runtime", match("\"kind\":\"runtime\"", res[2]) > 0)
	test_true("--json runtime has routine boom", match("\"routine\":\"boom\"", res[2]) > 0)
	test_true("--json runtime has stack frame", match("\"<TopLevel>\"", res[2]) > 0)
	test_equal("--json -no-exerr runtime no ex.err", 0, file_exists("ex.err"))

	chdir(saved_dir)

	-- 5. [UP-IMP-007] euc --help and duplicate flags (when euc sits beside eui)
	if file_exists(euc_bin) then
		res = run_capture(quote(euc_bin) & " -batch --help", out_f)
		test_equal("euc --help has no <0356>::", 0, match("<0356>::", res[2]))
		test_equal("euc --help has no <0600>::", 0, match("<0600>::", res[2]))
		test_equal("euc --help has no broken lib-pic msg", 0, match("Command line argument [1]", res[2]))
		test_true("euc --help lists ARM64", match("ARM64", res[2]) > 0)

		res = run_capture(quote(euc_bin) & " -batch -con", out_f)
		test_equal("euc -con without file not duplicate error", 0, match("must not occur more than once", res[2]))

		res = run_capture(quote(euc_bin) & " -batch -arch X86_64", out_f)
		test_equal("euc -arch X86_64 without file not missing-param error", 0, match("requires a parameter", res[2]))
	end if

	res = run_capture(quote(eui_bin) & " -batch -v", out_f)
	test_true("eui -v reports Euphoria MT Interpreter", match("Euphoria MT Interpreter", res[2]) > 0)

	remove_directory(work_dir, 1)
elsedef
	test_pass("CLI tooling suite targets eui frontend")
end ifdef

test_report()
