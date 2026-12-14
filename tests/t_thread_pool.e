include std/unittest.e
include std/thread.e

function square_item(integer x)
	return x * x
end function

function weighted_sum(integer a, integer b, integer w)
	return (a + b) * w
end function

procedure bump_shared(atom sv, integer delta)
	object ignored = shared_add(sv, delta)
	if ignored then end if
end procedure

-- Test 1: pool_create BEFORE routine_id() (tests cross-thread routine_id sync in eui!)
procedure test_pool_submit_and_map()
	sequence pool = pool_create(4, 8)
	test_equal("pool_size = 4", 4, pool_size(pool))

	-- Resolve routine_ids AFTER pool_create() to prove dynamic sync in interpreter
	integer sq_rid = routine_id("square_item")
	integer ws_rid = routine_id("weighted_sum")
	integer bump_rid = routine_id("bump_shared")

	-- Direct pool_submit + pool_await
	atom f1 = pool_submit(pool, ws_rid, {3, 7, 5})
	atom f2 = pool_submit(pool, ws_rid, {10, 20, 2})
	sequence r1 = pool_await(f1)
	sequence r2 = pool_await(f2)
	test_equal("pool_submit #1 ok", {JOIN_OK, 50}, r1)
	test_equal("pool_submit #2 ok", {JOIN_OK, 60}, r2)

	-- pool_map with 60 items > queue_cap (8) to verify backpressure & exact ordering
	sequence items = repeat(0, 60)
	sequence expected = repeat(0, 60)
	for i = 1 to 60 do
		items[i] = i
		expected[i] = i * i
	end for
	sequence mapped = pool_map(pool, sq_rid, items)
	test_equal("pool_map preserves exact order for 60 items", expected, mapped)

	-- pool_submit_proc (fire-and-forget + awaited future)
	atom sv = shared_create(0)
	for i = 1 to 50 do
		atom ignored = pool_submit_proc(pool, bump_rid, {sv, 2})
		if ignored then end if
	end for
	atom fp = pool_submit_proc(pool, bump_rid, {sv, 5}, 1)
	sequence rp = pool_await(fp)
	test_equal("pool_submit_proc with future ok", {JOIN_OK, 0}, rp)

	-- pool_shutdown waits for all fire-and-forget jobs to finish cleanly
	pool_shutdown(pool)
	test_equal("all fire-and-forget + future proc jobs finished", 105, shared_get(sv))
	shared_destroy(sv)
end procedure

-- Test 2: empty pool_map & default pool_create()
procedure test_pool_defaults()
	sequence pool = pool_create()
	test_true("default pool_size >= 1", pool_size(pool) >= 1)
	test_equal("empty pool_map returns {}", {}, pool_map(pool, routine_id("square_item"), {}))
	pool_shutdown(pool)
end procedure

test_pool_submit_and_map()
test_pool_defaults()

test_report()
