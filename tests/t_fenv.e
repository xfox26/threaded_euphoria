include std/unittest.e
include std/fenv.e as fenv

-- Test portable C <fenv.h> floating-point exception interface (M_FENV = 357).
-- Note: capture fenv:test() results into locals immediately after fenv:clear()/raise()
-- because unittest.e itself performs floating-point arithmetic (setting FE_INEXACT).

integer rc
integer got_i
sequence got_s

rc = fenv:clear(FE_ALL_EXCEPT)
got_s = fenv:test(FE_ALL_EXCEPT)
got_i = fenv:test(FE_OVERFLOW)
test_equal("fenv:clear all returns 0", 0, rc)
test_equal("fenv:test all initially empty", {}, got_s)
test_equal("fenv:test FE_OVERFLOW initially 0", 0, got_i)

-- Single flag raise / test / clear
rc = fenv:clear(FE_ALL_EXCEPT)
integer rc_r = fenv:raise(FE_OVERFLOW)
got_i = fenv:test(FE_OVERFLOW)
got_s = fenv:test(FE_ALL_EXCEPT)
integer got_u = fenv:test(FE_UNDERFLOW)
test_equal("fenv:raise FE_OVERFLOW", 0, rc_r)
test_true("fenv:test FE_OVERFLOW nonzero after raise", got_i != 0)
test_true("fenv:test FE_ALL_EXCEPT contains FE_OVERFLOW", find(FE_OVERFLOW, got_s) > 0)
test_equal("fenv:test FE_UNDERFLOW still 0", 0, got_u)
rc = fenv:clear(FE_OVERFLOW)
got_i = fenv:test(FE_OVERFLOW)
test_equal("fenv:clear FE_OVERFLOW", 0, rc)
test_equal("fenv:test FE_OVERFLOW cleared", 0, got_i)

-- Multiple flags & selective clear
fenv:clear(FE_ALL_EXCEPT)
rc_r = fenv:raise({FE_UNDERFLOW, FE_DIVBYZERO})
got_u = fenv:test(FE_UNDERFLOW)
integer got_z = fenv:test(FE_DIVBYZERO)
integer got_inv = fenv:test(FE_INVALID)
test_equal("fenv:raise UNDERFLOW+DIVBYZERO", 0, rc_r)
test_true("fenv:test FE_UNDERFLOW set", got_u != 0)
test_true("fenv:test FE_DIVBYZERO set", got_z != 0)
test_equal("fenv:test FE_INVALID unset", 0, got_inv)
rc = fenv:clear(FE_DIVBYZERO)
got_z = fenv:test(FE_DIVBYZERO)
got_u = fenv:test(FE_UNDERFLOW)
test_equal("fenv:clear FE_DIVBYZERO only", 0, rc)
test_equal("fenv:test FE_DIVBYZERO cleared", 0, got_z)
test_true("fenv:test FE_UNDERFLOW still set", got_u != 0)

-- INVALID and INEXACT flags + final clear
fenv:clear(FE_ALL_EXCEPT)
rc_r = fenv:raise(FE_INVALID)
got_inv = fenv:test(FE_INVALID)
test_equal("fenv:raise INVALID", 0, rc_r)
test_true("fenv:test INVALID set", got_inv != 0)
rc_r = fenv:raise(FE_INEXACT)
integer got_e = fenv:test(FE_INEXACT)
test_equal("fenv:raise INEXACT", 0, rc_r)
test_true("fenv:test INEXACT set", got_e != 0)
rc = fenv:clear(FE_ALL_EXCEPT)
got_s = fenv:test(FE_ALL_EXCEPT)
test_equal("fenv:clear all final", 0, rc)
test_equal("fenv:test all empty final", {}, got_s)

test_report()
