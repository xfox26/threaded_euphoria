include std/unittest.e
include std/syncmap.e

procedure map_worker(sequence m, integer wid, integer n)
	for i = 1 to n do
		sequence k = sprintf("w%d_k%d", {wid, i})
		syncmap:put(m, k, i)
		atom ignored = syncmap:add(m, "total", 1)
		if ignored then end if
	end for
end procedure

sequence m = syncmap:new(8)
test_equal("empty map size", 0, syncmap:size(m))
test_equal("missing key default", "none", syncmap:get(m, "absent", "none"))
test_equal("missing key has", 0, syncmap:has(m, "absent"))

syncmap:put(m, "lang", "Euphoria")
test_equal("get inserted key", "Euphoria", syncmap:get(m, "lang"))
test_equal("has inserted key", 1, syncmap:has(m, "lang"))

-- put() operation codes aligned with std/map.e
syncmap:put(m, "lang", " 4.2", syncmap:CONCAT)
test_equal("put CONCAT", "Euphoria 4.2", syncmap:get(m, "lang"))
syncmap:put(m, "lang", "ignored", syncmap:LEAVE)
test_equal("put LEAVE keeps existing", "Euphoria 4.2", syncmap:get(m, "lang"))
syncmap:put(m, "n", 10)
syncmap:put(m, "n", 5, syncmap:ADD)
syncmap:put(m, "n", 3, syncmap:SUBTRACT)
syncmap:put(m, "n", 4, syncmap:MULTIPLY)
syncmap:put(m, "n", 2, syncmap:DIVIDE)
test_equal("put arithmetic ops", 24, syncmap:get(m, "n"))
syncmap:put(m, "items", "a", syncmap:APPEND)
syncmap:put(m, "items", "b", syncmap:APPEND)
test_equal("put APPEND", {"a", "b"}, syncmap:get(m, "items"))

test_equal("sorted keys", {"items", "lang", "n"}, syncmap:keys(m, 1))
test_equal("values by key_list with defaults", {24, -1, "Euphoria 4.2"},
	syncmap:values(m, {"n", "missing", "lang"}, -1))
test_equal("sorted pairs", {{"items", {"a", "b"}}, {"lang", "Euphoria 4.2"}, {"n", 24}},
	syncmap:pairs(m, 1))

syncmap:remove(m, "lang")
test_equal("removed key absent", 0, syncmap:has(m, "lang"))
syncmap:remove(m, "n")
syncmap:remove(m, "items")
test_equal("empty after removes", 0, syncmap:size(m))

-- Concurrent stress: 4 workers x 50 inserts + shared counter
sequence tids = repeat(0, 4)
for w = 1 to 4 do
	tids[w] = thread_create(routine_id("map_worker"), {m, w, 50}, 1)
end for
for w = 1 to 4 do
	sequence ignored = thread_join(tids[w])
	if length(ignored) then end if
end for

test_equal("concurrent total counter", 200, syncmap:get(m, "total"))
test_equal("concurrent map size (200 keys + total)", 201, syncmap:size(m))
test_equal("sample worker key", 25, syncmap:get(m, "w3_k25"))
test_equal("keys length matches size", 201, length(syncmap:keys(m)))
test_equal("values length matches size", 201, length(syncmap:values(m)))
test_equal("pairs length matches size", 201, length(syncmap:pairs(m)))

syncmap:clear(m)
test_equal("cleared map size", 0, syncmap:size(m))
syncmap:delete(m)

test_report()
