--****
-- == Thread-Safe Concurrent Map
--
-- <<LEVELTOC level=2 depth=4>>
--
-- === General Notes
--
-- A sharded, thread-safe key-value map built on top of ##mutex_*## and
-- ##shared_*## from ##std/thread.e##. Safe to share across any number of OS
-- threads without manual locking. Call [[:smap_destroy]] when all threads are
-- done using the map.
--
-- Keys and values can be any Euphoria object (strings, numbers, nested sequences).
--
-- **Single-Threaded Use:** For single-threaded or thread-local maps, prefer
-- [[:std/map.e]] (##namespace map##), which provides an O(1) hash table without
-- mutex/copy overhead, a richer API, and automatic cleanup via reference counting.
--

namespace sync_map

public include std/thread.e
include std/hash.e

constant DEFAULT_SHARDS = 16

function key_shard(object key, integer num_shards)
	atom h = hash(key, HSIEH30)
	if h < 0 then
		h = -h
	end if
	return remainder(h, num_shards) + 1
end function

function find_key_index(sequence entries, object key)
	for i = 1 to length(entries) do
		if equal(entries[i][1], key) then
			return i
		end if
	end for
	return 0
end function

--**
-- Create a new thread-safe concurrent map.
--
-- Parameters:
-- 		# ##num_shards## : number of lock shards (default ##16##).
--
-- Returns:
-- A **sequence** handle representing the concurrent map.
public function smap_create(integer num_shards = DEFAULT_SHARDS)
	if num_shards < 1 then
		num_shards = 1
	end if
	sequence shards = repeat(0, num_shards)
	for i = 1 to num_shards do
		atom mtx = mutex_create()
		atom data = shared_create({})
		shards[i] = {mtx, data}
	end for
	return shards
end function

--**
-- Set ##key## to ##val## in concurrent map ##m##.
public procedure smap_set(sequence m, object key, object val)
	sequence shard = m[key_shard(key, length(m))]
	atom mtx = shard[1]
	atom data = shard[2]
	mutex_lock(mtx)
	sequence entries = shared_get(data)
	integer idx = find_key_index(entries, key)
	if idx > 0 then
		entries[idx][2] = val
	else
		entries = append(entries, {key, val})
	end if
	shared_set(data, entries)
	mutex_unlock(mtx)
end procedure

--**
-- Get the value associated with ##key##, or ##default_val## if not present.
public function smap_get(sequence m, object key, object default_val = 0)
	sequence shard = m[key_shard(key, length(m))]
	atom mtx = shard[1]
	atom data = shard[2]
	mutex_lock(mtx)
	sequence entries = shared_get(data)
	mutex_unlock(mtx)
	integer idx = find_key_index(entries, key)
	if idx > 0 then
		return entries[idx][2]
	end if
	return default_val
end function

--**
-- Return ##1## if ##key## exists in concurrent map ##m##, else ##0##.
public function smap_has(sequence m, object key)
	sequence shard = m[key_shard(key, length(m))]
	atom mtx = shard[1]
	atom data = shard[2]
	mutex_lock(mtx)
	sequence entries = shared_get(data)
	mutex_unlock(mtx)
	return find_key_index(entries, key) > 0
end function

--**
-- Remove ##key## from concurrent map ##m## if present.
public procedure smap_delete(sequence m, object key)
	sequence shard = m[key_shard(key, length(m))]
	atom mtx = shard[1]
	atom data = shard[2]
	mutex_lock(mtx)
	sequence entries = shared_get(data)
	integer idx = find_key_index(entries, key)
	if idx > 0 then
		entries = entries[1 .. idx - 1] & entries[idx + 1 .. $]
		shared_set(data, entries)
	end if
	mutex_unlock(mtx)
end procedure

--**
-- Atomically add ##delta## to the numeric value stored at ##key## (initializing
-- to ##0## if missing) and return the updated value.
public function smap_add(sequence m, object key, atom delta)
	sequence shard = m[key_shard(key, length(m))]
	atom mtx = shard[1]
	atom data = shard[2]
	mutex_lock(mtx)
	sequence entries = shared_get(data)
	integer idx = find_key_index(entries, key)
	atom new_val = delta
	if idx > 0 then
		new_val = entries[idx][2] + delta
		entries[idx][2] = new_val
	else
		entries = append(entries, {key, new_val})
	end if
	shared_set(data, entries)
	mutex_unlock(mtx)
	return new_val
end function

--**
-- Return the total number of entries across all shards.
public function smap_len(sequence m)
	integer total = 0
	for i = 1 to length(m) do
		atom mtx = m[i][1]
		atom data = m[i][2]
		mutex_lock(mtx)
		total += length(shared_get(data))
		mutex_unlock(mtx)
	end for
	return total
end function

--**
-- Return a snapshot sequence of all keys currently stored in ##m##.
public function smap_keys(sequence m)
	sequence keys = {}
	for i = 1 to length(m) do
		atom mtx = m[i][1]
		atom data = m[i][2]
		mutex_lock(mtx)
		sequence entries = shared_get(data)
		mutex_unlock(mtx)
		for j = 1 to length(entries) do
			keys = append(keys, entries[j][1])
		end for
	end for
	return keys
end function

--**
-- Clear all entries from concurrent map ##m##.
public procedure smap_clear(sequence m)
	for i = 1 to length(m) do
		atom mtx = m[i][1]
		atom data = m[i][2]
		mutex_lock(mtx)
		shared_set(data, {})
		mutex_unlock(mtx)
	end for
end procedure

--**
-- Destroy all internal locks and shared buckets owned by ##m##.
public procedure smap_destroy(sequence m)
	for i = 1 to length(m) do
		shared_destroy(m[i][2])
		mutex_destroy(m[i][1])
	end for
end procedure
