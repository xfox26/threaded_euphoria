--****
-- Demo 06: Reusable Thread Pool (`pool_*`) & Zero-Copy Frozen Sequences (`shared_freeze`)
-- Level: 6 (Advanced)
--
-- Concepts covered:
--   * Creating a fixed-size worker pool (`pool_create`) and shutting it down cleanly (`pool_shutdown`)
--   * Submitting individual tasks (`pool_submit`, `pool_await`)
--   * Order-preserving parallel map (`pool_map`) across a large dataset
--   * Freezing a large read-only dataset ONCE via `shared_freeze()` and reading elements
--     (`frozen_at`, nested paths `{i, j}`, `frozen_slice`, `frozen_len`) in parallel across
--     all pool workers with zero full-sequence copies and lock-free reader scaling.
--
-- Run:
--   eui demo/threads/06_thread_pool_and_frozen.ex
--

include std/thread.e

-- Store frozen dataset handle in a shared variable so pool workers can fetch it once.
atom g_dataset_sv = shared_create(0)

-- Pool task 1: score a chunk [start_i..end_i] of the frozen dataset without copying the whole table.
function score_frozen_chunk(sequence range_pair)
	atom fz = shared_get(g_dataset_sv)
	integer start_i = range_pair[1]
	integer end_i   = range_pair[2]
	atom sum = 0
	for i = start_i to end_i do
		-- Direct O(1) read of element i from the shared immutable frozen sequence
		sum += frozen_at(fz, i)
	end for
	return sum
end function

-- Pool task 2: simple numeric transformation for pool_submit / pool_await
function factorial_small(integer n)
	atom acc = 1
	for i = 2 to n do
		acc *= i
	end for
	return acc
end function

procedure main()
	printf(1, "=== Demo 06: Thread Pool & Zero-Copy Frozen Sequences ===\n\n")

	integer num_workers = thread_cpu_count()
	if num_workers > 4 then
		num_workers = 4
	end if

	-- 1. Build a read-only numeric dataset and freeze it ONCE.
	integer DATA_LEN = 20000
	sequence raw = repeat(0, DATA_LEN)
	for i = 1 to DATA_LEN do
		raw[i] = i
	end for
	atom fz = shared_freeze(raw)
	shared_set(g_dataset_sv, fz)

	printf(1, "Frozen dataset length : %d\n", {frozen_len(fz)})
	printf(1, "Sample slice [1..5]   : {%d, %d, %d, %d, %d}\n\n", frozen_slice(fz, 1, 5))

	-- 2. Create a reusable thread pool.
	sequence pool = pool_create(num_workers)
	printf(1, "Created thread pool with %d workers.\n", {pool_size(pool)})

	-- 3. Partition the 20,000-element frozen dataset into 10 chunks and process in parallel with pool_map.
	integer NUM_CHUNKS = 10
	integer CHUNK_SIZE = DATA_LEN / NUM_CHUNKS
	sequence ranges = repeat({}, NUM_CHUNKS)
	for c = 1 to NUM_CHUNKS do
		ranges[c] = {(c - 1) * CHUNK_SIZE + 1, c * CHUNK_SIZE}
	end for

	atom t0 = time()
	sequence chunk_sums = pool_map(pool, routine_id("score_frozen_chunk"), ranges)
	atom elapsed = time() - t0

	atom grand_total = 0
	for c = 1 to NUM_CHUNKS do
		grand_total += chunk_sums[c]
	end for
	atom expected = (DATA_LEN * (DATA_LEN + 1)) / 2

	printf(1, "pool_map across %d chunks finished in %.3fs:\n", {NUM_CHUNKS, elapsed})
	printf(1, "  Computed sum = %.0f (expected %.0f) [%s]\n\n",
		{grand_total, expected, iff(grand_total = expected, "OK", "MISMATCH")})

	-- 4. Also demonstrate direct pool_submit + pool_await futures.
	integer fact_rid = routine_id("factorial_small")
	atom f1 = pool_submit(pool, fact_rid, {8})
	atom f2 = pool_submit(pool, fact_rid, {10})
	sequence r1 = pool_await(f1)
	sequence r2 = pool_await(f2)
	printf(1, "Direct futures: 8! = %.0f, 10! = %.0f\n", {r1[2], r2[2]})

	-- 5. Graceful pool shutdown + resource cleanup.
	pool_shutdown(pool)
	frozen_destroy(fz)
	shared_destroy(g_dataset_sv)
	printf(1, "\nDemo 06 completed successfully.\n")
end procedure

function iff(integer cond, object a, object b)
	if cond then
		return a
	end if
	return b
end function

main()
