include std/unittest.e
include std/io.e
include std/filesys.e

-- Standard streams accept set_binary_mode(fn, 1) cleanly on Linux and Windows
test_equal("set_binary_mode(STDIN, 1)",  1, set_binary_mode(STDIN, 1))
test_equal("set_binary_mode(STDOUT, 1)", 1, set_binary_mode(STDOUT, 1))
test_equal("set_binary_mode(STDERR, 1)", 1, set_binary_mode(STDERR, 1))

-- Switching an open text file handle to binary mode avoids CR/LF translation on Windows
sequence tmp_path = temp_file(".", "t_binmode_", ".dat")
integer fh = open(tmp_path, "w")
test_true("opened temp file", fh >= 0)
if fh >= 0 then
	test_equal("set_binary_mode(fh, 1)", 1, set_binary_mode(fh, 1))
	puts(fh, "A\nB")
	close(fh)

	object raw = read_file(tmp_path, BINARY_MODE)
	test_equal("binary mode wrote exact LF without CR", {'A', 10, 'B'}, raw)
	delete_file(tmp_path)
end if

-- Restore text mode on STDOUT returns 1 as well (safe no-op on POSIX)
test_equal("set_binary_mode(STDOUT, 0)", 1, set_binary_mode(STDOUT, 0))
test_equal("set_binary_mode(STDOUT) default=1", 1, set_binary_mode(STDOUT))

test_report()
