--****
-- Regression & safety tests for integer type-inference & opcode optimizations
-- (ticket:937 delete_routine on integer variables + large-integer boundaries)
--

include std/unittest.e
include std/types.e
include std/thread.e
include std/filesys.e
include std/io.e
include std/machine.e as mach16

integer dtor_count = 0
integer dtor_last_val = -999

procedure on_int_dtor(integer v)
	if v > 0 then
		dtor_count += 1
		dtor_last_val = v
	end if
end procedure

function make_dtor_int(integer v)
	return delete_routine(v, routine_id("on_int_dtor"))
end function

function read_dtor_param(integer x)
	integer acc = 0
	if x > 0 then
		for i = 1 to x do
			acc += i
		end for
	end if
	return acc
end function

procedure test_local_dtor_scope()
	integer x = make_dtor_int(5)
	test_equal("dtor param loop sum", 15, read_dtor_param(x))
	test_equal("dtor not fired while live", 0, dtor_count)
end procedure

-- 1. Scope exit destructor on local integer
dtor_count = 0
dtor_last_val = -999
test_local_dtor_scope()
test_equal("local integer dtor fired on scope exit", 1, dtor_count)
test_equal("local integer dtor received value 5", 5, dtor_last_val)

-- 2. Reassignment with constant integer (tests ASSIGN_I / opASSIGN)
dtor_count = 0
dtor_last_val = -999
integer g_d = make_dtor_int(7)
test_equal("dtor integer > 5", 1, g_d > 5)
test_equal("dtor integer == 7", 1, g_d = 7)
g_d = 1
test_equal("dtor fired on constant reassignment", 1, dtor_count)
test_equal("dtor received value 7", 7, dtor_last_val)

-- 3. In-place += 1 and += b (tests PLUS1_I / PLUS_I / MINUS_I)
dtor_count = 0
dtor_last_val = -999
g_d = make_dtor_int(11)
g_d += 1
test_equal("dtor fired on += 1", 1, dtor_count)
test_equal("dtor received value 11", 11, dtor_last_val)
test_equal("value after += 1", 12, g_d)

dtor_count = 0
dtor_last_val = -999
g_d = make_dtor_int(20)
integer step = 3
g_d -= step
test_equal("dtor fired on -= step", 1, dtor_count)
test_equal("dtor received value 20", 20, dtor_last_val)
test_equal("value after -= step", 17, g_d)

-- 4. Sequence subscript holding dtor integer -> integer var (tests RHS_SUBS_I / ASSIGN_SUBS_I)
dtor_count = 0
dtor_last_val = -999
procedure test_seq_dtor_int()
	sequence s = {delete_routine(33, routine_id("on_int_dtor"))}
	integer y = s[1]
	test_equal("y value matches 33", 33, y)
	s[1] = 0
	test_equal("dtor fired when sequence element replaced", 1, dtor_count)
	test_equal("dtor received value 33", 33, dtor_last_val)
end procedure
test_seq_dtor_int()
test_equal("dtor total count remains 1 after scope exit", 1, dtor_count)

-- 5. Large-integer boundary arithmetic (ensures eba00e97 fix does not corrupt 31-bit/63-bit edges)
integer big = 1000000000
atom sum_big = big + big
test_equal("1e9 + 1e9 exact", 2000000000, sum_big)

atom mul_big = big * 2
test_equal("1e9 * 2 exact", 2000000000, mul_big)

atom pow_30 = power(2, 30)
test_equal("power(2, 30) exact", 1073741824, pow_30)

ifdef BITS64 then
	atom max63 = 4611686018427387903 -- 2^62 - 1 (MAXINT on 64-bit)
	atom near_max = 4611686018427387000
	integer i_near = 4611686018427387000
	atom over = i_near + 2000
	test_true("64-bit integer overflow promotes cleanly > MAXINT", over > max63)
	test_equal("64-bit near_max - 1000", 4611686018427386000, i_near - 1000)
	atom big_sq = 1000000000 * 1000000000
	test_equal("1e9 * 1e9 exact on 64-bit", 1000000000000000000, big_sq)
elsedef
	integer max31 = 1073741823 -- 2^30 - 1 (MAXINT on 32-bit)
	atom over32 = max31 + 10
	test_equal("32-bit MAXINT + 10 promotes cleanly", 1073741833, over32)
	integer min31 = -1073741824
	atom under32 = min31 - 10
	test_equal("32-bit MININT - 10 promotes cleanly", -1073741834, under32)
end ifdef

-- 6. Threaded worker using integer dtor + tight integer loop simultaneously
function worker_dtor_and_loop(integer n)
	integer local_acc = 0
	for i = 1 to n do
		local_acc += i
	end for
	integer d = delete_routine(42, routine_id("on_int_dtor"))
	d = 0
	return {local_acc, dtor_count, dtor_last_val}
end function

dtor_count = 0
dtor_last_val = -999
atom th = thread_create(routine_id("worker_dtor_and_loop"), {1000}, 1)
sequence wres = thread_join(th)
test_equal("worker status ok", 1, wres[1])
test_equal("worker loop sum", 500500, wres[2][1])
test_equal("worker dtor fired once", 1, wres[2][2])
test_equal("worker dtor value 42", 42, wres[2][3])
test_equal("main dtor_count isolated", 0, dtor_count)

-- 7. INS-039 regressions: inlined dtor in sequence constructor & FOR limit/inc temp leaks
-- Short file-level var name also guards c_decl.e:DeclareFileVars() slice bound
integer p = 0
procedure reset_dtor()
	dtor_count = 0
	dtor_last_val = -999
end procedure

procedure test_ins039_inline_seq_ctor()
	sequence s = {make_dtor_int(33)}
	s[1] = 0
	p = s[1]
end procedure

reset_dtor()
test_ins039_inline_seq_ctor()
test_equal("INS-039 inline seq ctor dtor count on scope exit", 1, dtor_count)
test_equal("INS-039 inline seq ctor dtor val", 33, dtor_last_val)

procedure test_ins039_inline_seq_loop()
	for k = 1 to 3 do
		sequence s = {make_dtor_int(k + 10)}
		s[1] = 0
	end for
end procedure

reset_dtor()
test_ins039_inline_seq_loop()
test_equal("INS-039 inline seq ctor inside loop fires 3 times", 3, dtor_count)
test_equal("INS-039 inline seq ctor inside loop last val", 13, dtor_last_val)

function test_ins039_return_inline_dtor()
	return make_dtor_int(77)
end function

function test_ins039_return_inline_seq_dtor()
	return {make_dtor_int(88)}
end function

reset_dtor()
integer r_dtor = test_ins039_return_inline_dtor()
test_equal("INS-039 return inline dtor not premature", 0, dtor_count)
test_equal("INS-039 return inline dtor value", 77, r_dtor)
r_dtor = 0
test_equal("INS-039 return inline dtor fired once", 1, dtor_count)
test_equal("INS-039 return inline dtor last val", 77, dtor_last_val)

reset_dtor()
sequence r_seq = test_ins039_return_inline_seq_dtor()
test_equal("INS-039 return inline seq dtor not premature", 0, dtor_count)
test_equal("INS-039 return inline seq dtor value", 88, r_seq[1])
r_seq = {}
test_equal("INS-039 return inline seq dtor fired once", 1, dtor_count)
test_equal("INS-039 return inline seq dtor last val", 88, dtor_last_val)

procedure test_ins039_for_local_limit()
	integer x = make_dtor_int(5)
	integer acc = 0
	for i = 1 to x do
		acc += i
	end for
	test_equal("INS-039 for local limit sum", 15, acc)
	test_equal("INS-039 for local limit alive before x=0", 0, dtor_count)
	x = 0
	test_equal("INS-039 for local limit fired right at x=0", 1, dtor_count)
	test_equal("INS-039 for local limit val", 5, dtor_last_val)
end procedure

reset_dtor()
test_ins039_for_local_limit()
test_equal("INS-039 for local limit total count", 1, dtor_count)

procedure test_ins039_for_mutated_limit()
	integer x = make_dtor_int(6)
	integer acc = 0
	for i = 1 to x do
		if i = 1 then
			x = 0
		end if
		acc += i
	end for
	test_equal("INS-039 for mutated limit sum", 21, acc)
	test_equal("INS-039 for mutated limit fired after loop", 1, dtor_count)
	test_equal("INS-039 for mutated limit val", 6, dtor_last_val)
end procedure

reset_dtor()
test_ins039_for_mutated_limit()

procedure test_ins039_for_exit()
	integer x = make_dtor_int(10)
	integer acc = 0
	for i = 1 to x do
		acc += i
		if i = 3 then
			exit
		end if
	end for
	test_equal("INS-039 for exit sum", 6, acc)
	x = 0
	test_equal("INS-039 for exit fired at x=0", 1, dtor_count)
	test_equal("INS-039 for exit val", 10, dtor_last_val)
end procedure

reset_dtor()
test_ins039_for_exit()

function test_ins039_for_early_return()
	integer x = make_dtor_int(9)
	integer acc = 0
	for i = 1 to x do
		acc += i
		if i = 2 then
			return acc
		end if
	end for
	return acc
end function

reset_dtor()
test_equal("INS-039 for early return sum", 3, test_ins039_for_early_return())
test_equal("INS-039 for early return fired", 1, dtor_count)
test_equal("INS-039 for early return val", 9, dtor_last_val)

procedure test_ins039_for_by_dtor()
	integer st = make_dtor_int(2)
	integer acc = 0
	for i = 1 to 5 by st do
		acc += i
	end for
	test_equal("INS-039 for by dtor sum", 9, acc)
	st = 0
	test_equal("INS-039 for by dtor fired at st=0", 1, dtor_count)
	test_equal("INS-039 for by dtor val", 2, dtor_last_val)
end procedure

reset_dtor()
test_ins039_for_by_dtor()

procedure test_ins039_header_exprs_skipped()
	integer hit = 0
	for i = 5 to make_dtor_int(1) do
		hit += 1
	end for
	if make_dtor_int(21) = 0 then
		hit += 1
	elsif make_dtor_int(22) = 0 then
		hit += 1
	end if
	test_equal("INS-039 header exprs skipped hit", 0, hit)
end procedure

reset_dtor()
test_ins039_header_exprs_skipped()
test_equal("INS-039 header exprs skipped count", 3, dtor_count)

-- 8. BUG-006 regression: 64-bit integer multiplication in [2^62, 2^63-1] / [-2^63, -2^62-1]
--    and integer literals >= 2^63 without `.0`
ifdef BITS64 then
	function dyn_mul_add(integer a, integer b, integer c)
		atom prod = a * b
		return prod + c
	end function

	atom lit_pos = 9223372036854775808
	atom lit_neg = -9223372036854775808
	atom lit_neg_m1 = -9223372036854775809
	atom lit_max_i64 = 9223372036854775807
	test_true("BUG-006 literal +2^63 is positive", lit_pos > 0)
	test_equal("BUG-006 literal +2^63 equals float", 9223372036854775808.0, lit_pos)
	test_true("BUG-006 literal -2^63 is negative", lit_neg < 0)
	test_equal("BUG-006 literal -2^63 equals float", -9223372036854775808.0, lit_neg)
	test_true("BUG-006 literal -2^63-1 is negative", lit_neg_m1 < 0)
	test_equal("BUG-006 literal -2^63-1 equals float", -9223372036854775809.0, lit_neg_m1)
	test_equal("BUG-006 literal INT64_MAX exact", 9223372036854775807.0, lit_max_i64)
	test_equal("BUG-006 literal UINT64_MAX exact", 18446744073709551615.0, 0xFFFFFFFFFFFFFFFF)

	test_equal("BUG-006 dyn 922337203685477580*10+8", 9223372036854775808.0, dyn_mul_add(922337203685477580, 10, 8))
	test_equal("BUG-006 dyn -922337203685477580*10-8", -9223372036854775808.0, dyn_mul_add(-922337203685477580, 10, -8))
	test_equal("BUG-006 dyn MAXINT*2", 9223372036854775806.0, dyn_mul_add(4611686018427387903, 2, 0))
	test_equal("BUG-006 dyn MININT*2", -9223372036854775808.0, dyn_mul_add(-4611686018427387904, 2, 0))
	test_equal("BUG-006 dyn MININT*-1", 4611686018427387904.0, dyn_mul_add(-4611686018427387904, -1, 0))
	test_true("BUG-006 dyn MININT*MININT positive overflow", dyn_mul_add(-4611686018427387904, -4611686018427387904, 0) > 0)
	test_equal("BUG-006 dyn MAXINT+1 exact", 4611686018427387904.0, dyn_mul_add(4611686018427387903, 1, 1))
	test_equal("BUG-006 dyn MININT-1 (NOVALUE) exact", -4611686018427387905.0, dyn_mul_add(-4611686018427387904, 1, -1))
end ifdef

-- 9. BUG-007 regression: non-inlined function returning delete_routine(var, rid)
--    assigned to integer followed by += 1 must preserve boxed d_ptr guard.
function make_dtor_int_noinline(integer v)
	if v = -999999 then return 0 end if
	if v = -999998 then return 1 end if
	if v = -999997 then return 2 end if
	if v = -999996 then return 3 end if
	if v = -999995 then return 4 end if
	if v = -999994 then return 5 end if
	return delete_routine(v, routine_id("on_int_dtor"))
end function

reset_dtor()
integer g_ni = make_dtor_int_noinline(17)
g_ni += 1
test_equal("BUG-007 non-inlined dtor fired on += 1", 1, dtor_count)
test_equal("BUG-007 non-inlined dtor received 17", 17, dtor_last_val)
test_equal("BUG-007 non-inlined value after += 1", 18, g_ni)

-- 10. BUG-008 regression: destructor saving its object parameter must not trigger
--     use-after-free in euc's udt_clean_rt() (direct and via call_func).
object bug008_saved = -999
integer bug008_cnt = 0
procedure on_obj_dtor_save(object x)
	bug008_cnt += 1
	bug008_saved = x
end procedure

function mk_bug008_obj(integer v)
	return delete_routine(v, routine_id("on_obj_dtor_save"))
end function

bug008_cnt = 0
bug008_saved = -999
integer g_b8a = mk_bug008_obj(23)
g_b8a += 1
test_equal("BUG-008 direct dtor fired", 1, bug008_cnt)
test_equal("BUG-008 direct saved value preserved", 23, bug008_saved)
test_equal("BUG-008 direct value after += 1", 24, g_b8a)
bug008_saved = 0

bug008_cnt = 0
bug008_saved = -999
integer g_b8b = call_func(routine_id("mk_bug008_obj"), {29})
g_b8b += 1
test_equal("BUG-008 call_func dtor fired", 1, bug008_cnt)
test_equal("BUG-008 call_func saved value preserved", 29, bug008_saved)
test_equal("BUG-008 call_func value after += 1", 30, g_b8b)
bug008_saved = 0

-- 11. BUG-009 regression: unused parameters (U_UNUSED) must still be DeRef'd on
--     exit in euc, including noop destructors chained with saving destructors.
integer bug009_noop_cnt = 0
procedure on_obj_dtor_noop(object unused_x)
	bug009_noop_cnt += 1
end procedure

procedure unused_seq_proc(sequence unused_s)
	bug009_noop_cnt += 1
end procedure

procedure unused_int_proc(integer unused_i)
	bug009_noop_cnt += 1
end procedure

-- Order A: noop runs after save (save_dtor registered first, chained LIFO)
bug008_cnt = 0
bug008_saved = -999
bug009_noop_cnt = 0
object g_b9a = delete_routine(31, routine_id("on_obj_dtor_save"))
g_b9a = delete_routine(g_b9a, routine_id("on_obj_dtor_noop"))
g_b9a = 0
test_equal("BUG-009 chain A save fired", 1, bug008_cnt)
test_equal("BUG-009 chain A noop fired", 1, bug009_noop_cnt)
test_equal("BUG-009 chain A saved value preserved", 31, bug008_saved)
bug008_saved = 0

-- Order B: save runs after noop (noop_dtor registered first, chained LIFO)
bug008_cnt = 0
bug008_saved = -999
bug009_noop_cnt = 0
object g_b9b = delete_routine(37, routine_id("on_obj_dtor_noop"))
g_b9b = delete_routine(g_b9b, routine_id("on_obj_dtor_save"))
g_b9b = 0
test_equal("BUG-009 chain B save fired", 1, bug008_cnt)
test_equal("BUG-009 chain B noop fired", 1, bug009_noop_cnt)
test_equal("BUG-009 chain B saved value preserved", 37, bug008_saved)
bug008_saved = 0

-- Direct calls with unused sequence and integer parameters
bug009_noop_cnt = 0
sequence b9_seq = {1, 2, 3}
unused_seq_proc(b9_seq)
unused_seq_proc(b9_seq)
unused_int_proc(5)
unused_int_proc(6)
test_equal("BUG-009 unused param calls executed", 4, bug009_noop_cnt)

-- 12. BUG-014 regression: pure unary/subscript/plus1 ops overwriting a variable
--     that previously held a delete_routine (or c_func when GDelete()=1) must
--     clear BB_DELETE so SetBBType does not promote TYPE_INTEGER -> TYPE_DOUBLE
--     and emit unguarded DBL_PTR(x)->dbl in opNOT_IFW().
reset_dtor()
atom b14_ret = make_dtor_int_noinline(7)
b14_ret = not b14_ret
integer b14_branch = 0
if not b14_ret then
	b14_branch = 1
else
	b14_branch = 2
end if
test_equal("BUG-014 not-after-dtor branch", 1, b14_branch)
test_equal("BUG-014 not-after-dtor fired once", 1, dtor_count)

-- Same pattern with floor / unary minus / plus1 / RHS_SUBS_I
atom b14_num = make_dtor_int_noinline(9)
b14_num = -b14_num
integer b14_neg_ok = 0
if not b14_num then b14_neg_ok = 0 else b14_neg_ok = 1 end if
test_equal("BUG-014 uminus-after-dtor ok", 1, b14_neg_ok)
test_equal("BUG-014 uminus-after-dtor value", -9, b14_num)

atom b14_flr = make_dtor_int_noinline(11)
b14_flr = floor(b14_flr)
integer b14_flr_ok = 0
if not b14_flr then b14_flr_ok = 0 else b14_flr_ok = 1 end if
test_equal("BUG-014 floor-after-dtor ok", 1, b14_flr_ok)
test_equal("BUG-014 floor-after-dtor value", 11, b14_flr)

atom b14_p1 = make_dtor_int_noinline(12)
b14_p1 = b14_p1 + 1
integer b14_p1_ok = 0
if not b14_p1 then b14_p1_ok = 0 else b14_p1_ok = 1 end if
test_equal("BUG-014 plus1-after-dtor ok", 1, b14_p1_ok)
test_equal("BUG-014 plus1-after-dtor value", 13, b14_p1)

-- End-to-end filesys:move_file(src, dest, 1) (BUG-014 + BUG-016 Win64 LLP64)
sequence b14_src = "_t_bug014_src.tmp"
sequence b14_dst = "_t_bug014_dst.tmp"
filesys:delete_file(b14_src)
filesys:delete_file(b14_dst)
io:write_file(b14_src, "bug014", io:BINARY_MODE)
integer b14_mv = filesys:move_file(b14_src, b14_dst, 1)
test_equal("BUG-014 move_file overwrite=1 returns 1", 1, b14_mv)
test_equal("BUG-014 move_file dest exists", 1, filesys:file_exists(b14_dst))
filesys:delete_file(b14_src)
filesys:delete_file(b14_dst)

-- 13. BUG-016 regression: delete_routine() boxes 64-bit pointers as d_ptr;
--     get_pos_int("free", x) must cast to uintptr_t (not 32-bit unsigned long on Win64 LLP64).
function b16_alloc_and_autoclose()
	atom p = mach16:allocate_string("bug016-test", 1)
	return (p != 0)
end function
test_equal("BUG-016 allocate_string cleanup=1 freed cleanly", 1, b16_alloc_and_autoclose())

-- 14. 64-bit log2ceil() / range math regression (INS-071):
--     0xffffffff + power(2,32)*0xffffffff must equal 2^64-1, not -1 in euc.
ifdef BITS64 then
	atom u64_max = 0xffffffff + power(2, 32) * 0xffffffff
	test_equal("INS-071 64-bit log2ceil u64_max", 18446744073709551615, u64_max)
	test_true("INS-071 64-bit log2ceil u64_max positive", u64_max > 0)
end ifdef

test_report()
