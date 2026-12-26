include std/unittest.e
include std/thread.e

integer g_val = 42
sequence g_seq = {1, 2, 3}
constant G_CONST_STR = "hello-snapshot"

procedure proc_worker(integer expected_g, atom out_sv)
	integer ok = (g_val = expected_g and equal(g_seq, {1, 2, 3}) and equal(G_CONST_STR, "hello-snapshot"))
	-- Mutating globals inside a worker must NOT affect main or other workers
	g_val = 9999
	g_seq = {9, 9, 9}
	shared_set(out_sv, {ok, thread_self(), g_val})
end procedure

function func_worker(integer a, atom b, sequence s)
	g_val += a
	return {a + b, s & "-done", g_val, thread_self()}
end function

function nested_child(integer x)
	return x * 3 + g_val
end function

function nested_parent(integer x)
	-- Modify parent worker's global before spawning child; child must see snapshot!
	g_val = 100
	atom cid = thread_create(routine_id("nested_child"), {x}, 1)
	sequence cr = thread_join(cid)
	return cr
end function

procedure sleep_worker(atom secs)
	thread_sleep(secs)
end procedure

function fpu_precision_probe(atom base, atom eps)
	integer gt = ((base + eps) > base)
	integer chk = 0
	for py = 0 to 15 do
		atom cy = -1.2 + (2.4 * py) / 15.0
		for px = 0 to 31 do
			atom cx = -2.0 + (3.0 * px) / 31.0
			atom zx = 0.0, zy = 0.0
			integer it = 0
			while it < 200 and (zx * zx + zy * zy) <= 4.0 do
				atom nx = zx * zx - zy * zy + cx
				zy = 2.0 * zx * zy + cy
				zx = nx
				it += 1
			end while
			chk += it
		end for
	end for
	return {gt, chk}
end function

-- 1. Main thread identity & CPU count
test_equal("main thread_self is 0", 0, thread_self())
test_true("thread_cpu_count >= 1", thread_cpu_count() >= 1)
test_equal("main thread_status is RUNNING", THREAD_RUNNING, thread_status(0))
test_equal("unknown thread_status is NOT_FOUND", THREAD_NOT_FOUND, thread_status(999999))

-- 2. Suspended creation (default auto_start=0) + start + join (procedure)
atom sv_proc = shared_create({})
atom t1 = thread_create(routine_id("proc_worker"), {42, sv_proc})
test_true("t1 id >= 1", t1 >= 1)
test_equal("t1 initially SUSPENDED", THREAD_SUSPENDED, thread_status(t1))
test_true("t1 appears in thread_list", find(t1, thread_list()) > 0)

-- Joining a suspended thread must return JOIN_ERROR without deadlock
sequence j_susp = thread_join(t1)
test_equal("join on suspended thread returns JOIN_ERROR", JOIN_ERROR, j_susp[1])
test_equal("t1 still SUSPENDED after failed join", THREAD_SUSPENDED, thread_status(t1))

test_equal("thread_start(t1) returns 1", 1, thread_start(t1))
test_equal("second thread_start(t1) returns 0", 0, thread_start(t1))

sequence r1 = thread_join(t1)
test_equal("proc join status JOIN_OK", JOIN_OK, r1[1])
test_equal("proc join value is 0", 0, r1[2])
test_equal("t1 status after join is NOT_FOUND", THREAD_NOT_FOUND, thread_status(t1))

sequence pinfo = shared_get(sv_proc)
test_equal("worker saw parent globals snapshot", 1, pinfo[1])
test_equal("worker thread_self matched t1", t1, pinfo[2])
test_equal("worker local mutation worked", 9999, pinfo[3])
test_equal("main g_val unchanged", 42, g_val)
test_equal("main g_seq unchanged", {1, 2, 3}, g_seq)
shared_destroy(sv_proc)

-- 3. Immediate creation (auto_start=1) + function return values (int, float, seq)
atom t2 = thread_create(routine_id("func_worker"), {10, 2.5, "abc"}, 1)
sequence r2 = thread_join(t2)
test_equal("func join status JOIN_OK", JOIN_OK, r2[1])
test_equal("func return float sum", 12.5, r2[2][1])
test_equal("func return string", "abc-done", r2[2][2])
test_equal("func return mutated snapshot", 52, r2[2][3])
test_equal("func return tid", t2, r2[2][4])
test_equal("main g_val still 42", 42, g_val)

-- 4. Nested thread spawn (worker spawns sub-worker and passes its own snapshot)
atom t_nest = thread_create(routine_id("nested_parent"), {7}, 1)
sequence r_nest = thread_join(t_nest)
test_equal("nested parent JOIN_OK", JOIN_OK, r_nest[1])
test_equal("nested child JOIN_OK", JOIN_OK, r_nest[2][1])
test_equal("nested child saw parent worker snapshot (7*3 + 100 = 121)", 121, r_nest[2][2])
test_equal("main g_val unaffected by nested workers", 42, g_val)

-- 5. Edge cases: joining main/self/invalid tid returns JOIN_ERROR
sequence j_main = thread_join(0)
test_equal("join(0) returns JOIN_ERROR", JOIN_ERROR, j_main[1])
sequence j_bad = thread_join(888888)
test_equal("join(invalid) returns JOIN_ERROR", JOIN_ERROR, j_bad[1])

-- 6. thread_join_all collects running threads without touching suspended ones
atom t_run1 = thread_create(routine_id("sleep_worker"), {0.02}, 1)
atom t_run2 = thread_create(routine_id("sleep_worker"), {0.02}, 1)
atom t_susp = thread_create(routine_id("sleep_worker"), {0.01}, 0)
thread_yield()
thread_join_all()
test_equal("t_run1 collected by join_all", THREAD_NOT_FOUND, thread_status(t_run1))
test_equal("t_run2 collected by join_all", THREAD_NOT_FOUND, thread_status(t_run2))
test_equal("t_susp untouched by join_all", THREAD_SUSPENDED, thread_status(t_susp))
-- Clean up t_susp
test_equal("start t_susp for cleanup", 1, thread_start(t_susp))
sequence r_susp = thread_join(t_susp)
test_equal("t_susp finished cleanly", JOIN_OK, r_susp[1])

-- 7. Floating-point precision parity between main thread and worker threads
--    (Guards against Windows MinGW-w64 x87 64-bit vs 53-bit FCW drift)
sequence fpu_main = fpu_precision_probe(1.0, 1e-17)
atom t_fpu = thread_create(routine_id("fpu_precision_probe"), {1.0, 1e-17}, 1)
sequence r_fpu = thread_join(t_fpu)
test_equal("fpu worker JOIN_OK", JOIN_OK, r_fpu[1])
test_equal("fpu precision bit-exact parity (1.0 + 1e-17 > 1.0)", fpu_main[1], r_fpu[2][1])
test_equal("fpu iterative checksum bit-exact parity", fpu_main[2], r_fpu[2][2])

-- 8. Runtime-initialized named constants visible in worker threads (BUG-012)
--    Guards eubind/eub snapshot cloning (e.g., define_c_func/bind constants)
function make_rt_const_int()
	return 12345 + 678
end function

function make_rt_const_seq()
	return {"rt-const", 99}
end function

constant RT_CONST_INT = make_rt_const_int()
constant RT_CONST_SEQ = make_rt_const_seq()

function rt_const_worker(integer add)
	return {RT_CONST_INT + add, RT_CONST_SEQ}
end function

atom t_rtc = thread_create(routine_id("rt_const_worker"), {7}, 1)
sequence r_rtc = thread_join(t_rtc)
test_equal("rt const worker JOIN_OK", JOIN_OK, r_rtc[1])
test_equal("rt const int visible in worker", 13030, r_rtc[2][1])
test_equal("rt const seq visible in worker", {"rt-const", 99}, r_rtc[2][2])

-- 9. BUG-015 regression: worker teardown with delete_routine values in globals
--    declared before/after helper & destructor routines must not SIGSEGV in eui.
atom g_b15_sv = shared_create(0)
sequence g_b15_seq_before = {}

procedure b15_worker()
	g_b15_seq_before = delete_routine({1, 2, 3, 4}, routine_id("b15_dtor"))
end procedure

function b15_helper(sequence s)
	return length(s) + 1
end function

procedure b15_dtor(sequence s)
	shared_add(g_b15_sv, b15_helper(s))
end procedure

atom t_b15 = thread_create(routine_id("b15_worker"), {}, 1)
sequence r_b15 = thread_join(t_b15)
test_equal("BUG-015 worker dtor teardown JOIN_OK", JOIN_OK, r_b15[1])
test_equal("BUG-015 worker dtor executed helper", 5, shared_get(g_b15_sv))
shared_destroy(g_b15_sv)

test_report()
