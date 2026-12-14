include std/unittest.e
include std/error.e
include std/thread.e

procedure add_worker(atom sv, integer n, atom delta)
	for i = 1 to n do
		atom v = shared_add(sv, delta)
		if v = -9999999 then end if
	end for
end procedure

procedure seq_writer(atom sv, integer id)
	for i = 1 to 100 do
		shared_set(sv, {id, i, sprintf("w%d-%d", {id, i})})
		object snap = shared_get(sv)
		if not sequence(snap) or length(snap) != 3 then
			crash("corrupted shared sequence")
		end if
	end for
end procedure

function bad_add_worker(atom sv)
	return shared_add(sv, 1) -- must fail because sv holds a sequence
end function

-- 1. Basic get / set / type transitions
atom sv = shared_create()
test_equal("default shared_create is 0", 0, shared_get(sv))

shared_set(sv, 12345)
test_equal("shared_get int", 12345, shared_get(sv))

shared_set(sv, 3.5)
test_equal("shared_get float", 3.5, shared_get(sv))

shared_set(sv, {"alpha", {1, 2, 3}})
test_equal("shared_get nested sequence", {"alpha", {1, 2, 3}}, shared_get(sv))

-- 2. Atomic shared_add under heavy integer contention (8 workers x 2000 = 16000)
atom counter = shared_create(0)
sequence tids = {}
for w = 1 to 8 do
	tids = append(tids, thread_create(routine_id("add_worker"), {counter, 2000, 1}, 1))
end for
for w = 1 to length(tids) do
	sequence r = thread_join(tids[w])
	test_equal(sprintf("int add_worker %d JOIN_OK", {w}), JOIN_OK, r[1])
end for
test_equal("exact atomic int sum = 16000", 16000, shared_get(counter))
shared_destroy(counter)

-- 3. Atomic shared_add with floating point deltas (4 workers x 500 x 0.25 = 500.0)
atom fcounter = shared_create(0.0)
tids = {}
for w = 1 to 4 do
	tids = append(tids, thread_create(routine_id("add_worker"), {fcounter, 500, 0.25}, 1))
end for
for w = 1 to length(tids) do
	sequence r = thread_join(tids[w])
	test_equal(sprintf("float add_worker %d JOIN_OK", {w}), JOIN_OK, r[1])
end for
test_equal("exact atomic float sum = 500.0", 500.0, shared_get(fcounter))
shared_destroy(fcounter)

-- 4. Overflow promotion from Euphoria integer to double
atom big = shared_create(1000000000)
atom res_big = shared_add(big, 1000000000)
test_equal("large shared_add promotes cleanly", 2000000000, res_big)
shared_destroy(big)

-- 5. Concurrent sequence get/set stress (no heap corruption or UAF)
atom sv_seq = shared_create({0, 0, "init"})
tids = {}
for w = 1 to 4 do
	tids = append(tids, thread_create(routine_id("seq_writer"), {sv_seq, w}, 1))
end for
for w = 1 to length(tids) do
	sequence r = thread_join(tids[w])
	test_equal(sprintf("seq_writer %d JOIN_OK", {w}), JOIN_OK, r[1])
end for
test_true("sv_seq still valid 3-elem seq", sequence(shared_get(sv_seq)) and length(shared_get(sv_seq)) = 3)

-- 6. shared_add on a sequence triggers clean runtime error (isolated in worker)
atom t_bad = thread_create(routine_id("bad_add_worker"), {sv_seq}, 1)
sequence r_bad = thread_join(t_bad)
test_equal("shared_add on sequence yields JOIN_ERROR", JOIN_ERROR, r_bad[1])
test_true("error mentions numeric", match("numeric", r_bad[2]) > 0)

shared_destroy(sv_seq)
shared_destroy(sv)

test_report()
