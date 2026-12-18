include std/unittest.e
include std/process.e
include std/search.e

ifdef WINDOWS then
	sequence r = process_run("cmd /c echo hello_proc")
	test_equal("process_run exit status", PROC_OK, r[1])
	test_equal("process_run exit code", 0, r[2])
	test_true("process_run stdout contains hello_proc", match("hello_proc", r[3]) > 0)
elsedef
	sequence r1 = process_run("echo hello_out && echo hello_err 1>&2")
	test_equal("process_run status OK", PROC_OK, r1[1])
	test_equal("process_run exit code 0", 0, r1[2])
	test_true("process_run captured stdout", match("hello_out", r1[3]) > 0)
	test_true("process_run captured stderr", match("hello_err", r1[4]) > 0)

	sequence r2 = process_run("exit 7")
	test_equal("process_run nonzero status OK", PROC_OK, r2[1])
	test_equal("process_run exit code 7", 7, r2[2])

	sequence r3 = process_run("sleep 5", 0.15)
	test_equal("process_run timeout detected", PROC_TIMEOUT, r3[1])
end ifdef

test_report()
