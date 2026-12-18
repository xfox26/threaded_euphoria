include std/unittest.e
include std/sync/map.e

procedure map_worker(sequence m, integer wid, integer n)
	for i = 1 to n do
		sequence k = sprintf("w%d_k%d", {wid, i})
		smap_set(m, k, i)
		atom ignored = smap_add(m, "total", 1)
		if ignored then end if
	end for
end procedure

sequence m = smap_create(8)
test_equal("empty map len", 0, smap_len(m))
test_equal("missing key default", "none", smap_get(m, "absent", "none"))
test_equal("missing key has", 0, smap_has(m, "absent"))

smap_set(m, "lang", "Euphoria")
test_equal("get inserted key", "Euphoria", smap_get(m, "lang"))
test_equal("has inserted key", 1, smap_has(m, "lang"))
smap_delete(m, "lang")
test_equal("deleted key absent", 0, smap_has(m, "lang"))

-- Concurrent stress: 4 workers x 50 inserts + shared counter
sequence tids = repeat(0, 4)
for w = 1 to 4 do
	tids[w] = thread_create(routine_id("map_worker"), {m, w, 50}, 1)
end for
for w = 1 to 4 do
	sequence ignored = thread_join(tids[w])
	if length(ignored) then end if
end for

test_equal("concurrent total counter", 200, smap_get(m, "total"))
test_equal("concurrent map len (200 keys + total)", 201, smap_len(m))
test_equal("sample worker key", 25, smap_get(m, "w3_k25"))

smap_clear(m)
test_equal("cleared map len", 0, smap_len(m))
smap_destroy(m)

test_report()
