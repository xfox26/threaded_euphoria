include std/unittest.e
include std/thread.e

-- Test 1: basic frozen sequence queries (len, at, nested path, slice, get)
procedure test_frozen_basics()
	sequence data = {10, 20.5, "alpha", {100, {200, 300}}, 50}
	atom fz = shared_freeze(data)

	test_equal("frozen_len = 5", 5, frozen_len(fz))
	test_equal("frozen_at(1) int", 10, frozen_at(fz, 1))
	test_equal("frozen_at(2) double", 20.5, frozen_at(fz, 2))
	test_equal("frozen_at(3) string", "alpha", frozen_at(fz, 3))
	test_equal("frozen_at nested path {4, 1}", 100, frozen_at(fz, {4, 1}))
	test_equal("frozen_at nested path {4, 2, 2}", 300, frozen_at(fz, {4, 2, 2}))
	test_equal("frozen_slice(2, 4)", {20.5, "alpha", {100, {200, 300}}}, frozen_slice(fz, 2, 4))
	test_equal("frozen_get full copy equals original", data, frozen_get(fz))

	-- Mutating local original does not affect frozen copy
	data[1] = 9999
	test_equal("frozen copy is immutable", 10, frozen_at(fz, 1))

	frozen_destroy(fz)
end procedure

-- Test 2: 8 concurrent workers summing chunks of a large frozen dataset with zero full copies
function frozen_chunk_worker(atom fz, integer start_i, integer end_i)
	atom sum = 0
	for i = start_i to end_i do
		sum += frozen_at(fz, i)
	end for
	-- Also check a slice in every worker
	sequence sl = frozen_slice(fz, start_i, start_i + 2)
	if length(sl) != 3 or sl[1] != start_i then
		return -1
	end if
	return sum
end function

procedure test_frozen_concurrent_reads()
	integer N = 4000
	integer NW = 8
	integer CHUNK = N / NW

	sequence big = repeat(0, N)
	for i = 1 to N do
		big[i] = i
	end for
	atom fz = shared_freeze(big)

	sequence tids = repeat(0, NW)
	for w = 1 to NW do
		integer s = (w - 1) * CHUNK + 1
		integer e = w * CHUNK
		tids[w] = thread_create(routine_id("frozen_chunk_worker"), {fz, s, e}, 1)
	end for

	atom total = 0
	for w = 1 to NW do
		sequence jr = thread_join(tids[w])
		test_equal(sprintf("frozen reader worker %d ok", {w}), JOIN_OK, jr[1])
		total += jr[2]
	end for

	atom expected = (N * (N + 1)) / 2
	test_equal("concurrent frozen_at sum matches exact N*(N+1)/2", expected, total)

	frozen_destroy(fz)
end procedure

test_frozen_basics()
test_frozen_concurrent_reads()

test_report()
