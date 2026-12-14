include std/unittest.e
include std/task.e
include std/thread.e

-- Per-thread global state shared ONLY among cooperative tasks inside the SAME OS thread!
integer local_sum = 0
integer local_done = 0

procedure coop_task(integer base, integer steps)
	for i = 1 to steps do
		local_sum += base + i
		task_yield()
	end for
	local_done += 1
end procedure

function hybrid_worker(integer worker_id)
	-- Each OS thread has its own isolated local_sum/local_done AND its own task_* scheduler!
	local_sum = 0
	local_done = 0

	atom tk1 = task_create(routine_id("coop_task"), {worker_id * 10, 5})
	atom tk2 = task_create(routine_id("coop_task"), {worker_id * 20, 5})
	task_schedule(tk1, 1)
	task_schedule(tk2, 1)

	while local_done < 2 do
		task_yield()
	end while

	return {worker_id, local_sum, length(task_list())}
end function

-- Run 4 OS threads in parallel, each driving 2 cooperative tasks on its own scheduler
sequence tids = {}
for w = 1 to 4 do
	tids = append(tids, thread_create(routine_id("hybrid_worker"), {w}, 1))
end for

for w = 1 to 4 do
	sequence r = thread_join(tids[w])
	-- Expected sum for worker w:
	-- tk1: sum_{i=1..5} (10*w + i) = 50*w + 15
	-- tk2: sum_{i=1..5} (20*w + i) = 100*w + 15
	-- total = 150*w + 30
	integer expected_sum = 150 * w + 30
	test_equal(sprintf("hybrid worker %d JOIN_OK", {w}), JOIN_OK, r[1])
	test_equal(sprintf("hybrid worker %d exact cooperative task sum", {w}), expected_sum, r[2][2])
	test_equal(sprintf("hybrid worker %d only task 0 remains", {w}), 1, r[2][3])
end for

-- Main thread's own globals must remain completely untouched
test_equal("main local_sum untouched", 0, local_sum)
test_equal("main local_done untouched", 0, local_done)

test_report()
