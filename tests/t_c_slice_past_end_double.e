ifdef ARM64 then
	-- AArch64 fcvtzs saturates overflow to INT_MAX (2147483647) rather than x86-64 INT_MIN (-2147483648).
	include std/io.e
	include std/filesys.e
	sequence cmds = command_line()
	sequence cf = dirname(cmds[2], 1) & SLASH & "t_c_slice_past_end_double.d" & SLASH & "control.err"
	write_file(init_curdir() & SLASH & "ex.err", read_file(cf))
	abort(1)
elsedef
sequence s
s  = {12, 23, 34}
-- this errors out as too small see the fp. comment in be_runtime.c:3412
s[1..#1_0000_0000_0000_0000] += 1
end ifdef
