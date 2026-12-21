include std/unittest.e

-- Literals:
object a, b

{a, b} = { 1, 2 }
test_equal( "a {a, b} = { 1, 2 }", a, 1 )
test_equal( "b {a, b} = { 1, 2 }", b, 2 )

{?, b} = {2, 3}
test_equal( "b {?, b} = { 2, 3 }", b, 3 )

-- Swap
a = 1
b = 2
{a, b} = {b, a}
test_equal( "swap a", a, 2 )
test_equal( "swap b", b, 1 )

without inline
function foo()
	return {1, 2, 3, 4, 5}
end function

{a} = foo()
test_equal( "{a} = foo()", a, 1 )

{?, a, ?, b, ? } = foo()
test_equal( "a {?, a, ?, b, ? } = foo()", a, 2 )
test_equal( "b {?, a, ?, b, ? } = foo()", b, 4 )

-- BUG-011 regressions: empty/wildcard multi-assign followed immediately by initialized declaration
with inline
function bug011_inl(atom x)
	return x + 1
end function

without inline
function bug011_noinline(atom x)
	return x + 1
end function

integer bug011_dtor_cnt = 0
procedure bug011_on_dtor(object x)
	bug011_dtor_cnt += 1
end procedure

function bug011_seq_dtor()
	return delete_routine({1, 2, 3}, routine_id("bug011_on_dtor"))
end function

{} = bug011_inl(2.0)
integer bug011_v1 = 0, bug011_v1b = 0
test_equal("BUG-011 {} = inl -> integer v1 = 0", 0, bug011_v1)
test_equal("BUG-011 {} = inl -> integer v1b = 0", 0, bug011_v1b)

{} = bug011_noinline(2.0)
integer bug011_v2 = 0
test_equal("BUG-011 {} = noinline -> integer v2 = 0", 0, bug011_v2)

{?} = bug011_inl(2.0)
integer bug011_v3 = 0
test_equal("BUG-011 {?} = inl -> integer v3 = 0", 0, bug011_v3)

{?} = bug011_noinline(2.0)
integer bug011_v4 = 0
test_equal("BUG-011 {?} = noinline -> integer v4 = 0", 0, bug011_v4)

{} = bug011_seq_dtor()
integer bug011_v5 = 0
test_equal("BUG-011 {} = seq_dtor -> integer v5 = 0", 0, bug011_v5)
test_equal("BUG-011 {} = seq_dtor fired destructor", 1, bug011_dtor_cnt)

{} = {1, 2, 3}
integer bug011_v6 = 0
test_equal("BUG-011 {} = literal -> integer v6 = 0", 0, bug011_v6)

{} = bug011_inl(5.0)
atom bug011_a1 = 3.5
test_equal("BUG-011 {} = inl -> atom a1 = 3.5", 3.5, bug011_a1)

{} = bug011_noinline(5.0)
sequence bug011_s1 = {7, 8}
test_equal("BUG-011 {} = noinline -> sequence s1", {7, 8}, bug011_s1)

procedure test_bug011_local()
	{} = bug011_inl(5.0)
	integer p1 = 0
	{} = bug011_noinline(5.0)
	integer p2 = 0
	{?} = bug011_inl(5.0)
	integer p3 = 0
	{?} = bug011_noinline(5.0)
	integer p4 = 0
	test_equal("BUG-011 local {} = inl -> p1", 0, p1)
	test_equal("BUG-011 local {} = noinline -> p2", 0, p2)
	test_equal("BUG-011 local {?} = inl -> p3", 0, p3)
	test_equal("BUG-011 local {?} = noinline -> p4", 0, p4)
end procedure
test_bug011_local()

test_report()
