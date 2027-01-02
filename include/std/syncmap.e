--****
-- # Thread-Safe Concurrent Map
--
-- A sharded, thread-safe key-value map built on top of `mutex_*` and
-- `shared_*` from `std/thread.e`. Safe to share across any number of OS
-- threads without manual locking.
--
-- - **Namespace:** `syncmap`
-- - **Include:** `include std/syncmap.e`
-- - **Thread-Safety:** Thread-safe (sharded per-bucket OS mutexes + shared storage)
--
-- Keys and values can be any Euphoria object (strings, numbers, nested sequences).
--
-- ### Drop-in Compatibility with `std/map.e`
--
-- This module mirrors the naming and argument order of `std/map.e` wherever
-- structurally possible, so single-threaded code using `map` can be migrated
-- to multi-threaded code with minimal changes (for example, changing
-- `include std/map.e` to `include std/syncmap.e as map`).
--
-- > [!IMPORTANT]
-- > The handle returned by `syncmap:new()` is a **`sequence`** of `{mutex, shared_var}`
-- > shards — **not** an `eumem` `map` atom. Declare variables holding a concurrent
-- > map as `sequence` (or `object`), not `map`. Also note the optional argument to
-- > `new()` is `num_shards` (lock shards, default `16`), not an element capacity hint.
--
-- > [!WARNING]
-- > Call `syncmap:delete(m)` explicitly once all threads have finished using `m`
-- > to release OS mutexes and shared buckets. Unlike `std/map.e`, concurrent maps
-- > are **not** automatically reclaimed by reference counting.
--
-- > [!NOTE]
-- > Each shard stores entries via `shared_get()`/`shared_set()` with linear lookup,
-- > so single-key operations are **O(n / `num_shards`)** rather than O(1).
-- > Aggregate readers (`size()`, `keys()`, `values()`, `pairs()`) lock one shard
-- > at a time and therefore return an **eventual snapshot** under concurrent writes.
--
-- > [!TIP]
-- > For single-threaded or strictly thread-local maps needing O(1) lookup and
-- > automatic cleanup, use `std/map.e` (`namespace map`).

namespace syncmap

public include std/thread.e
include std/error.e
include std/hash.e
include std/sort.e as stdsort

constant DEFAULT_SHARDS = 16

--****
-- ## Operation Codes for `put()`

public enum
	--** Replace any existing value at `key`, or insert a new entry.
	PUT,
	--** Add `val` to the existing value (or insert `val` if absent).
	ADD,
	--** Subtract `val` from the existing value (or insert `val` if absent).
	SUBTRACT,
	--** Multiply the existing value by `val` (crashes if `key` is absent).
	MULTIPLY,
	--** Divide the existing value by `val` (crashes if `key` is absent).
	DIVIDE,
	--** Append `val` as a single element to the existing sequence (or insert `{val}` if absent).
	APPEND,
	--** Concatenate `val` onto the existing value using `&` (or insert `val` if absent).
	CONCAT,
	--** Insert `val` only if `key` is absent; leave existing value unchanged.
	LEAVE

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

--****
-- ## Routines

--**
-- Create a new sharded, thread-safe concurrent map.
--
-- **Parameters:**
-- - `num_shards` (`integer`, default `16`): Number of independent lock shards.
--   Values `< 1` are clamped to `1`.
--
-- **Returns:**
-- `sequence` — Handle of `{mutex, shared_var}` shard pairs safe to pass to
-- worker threads via `thread_create()`, `chan_send()`, or `pool_submit()`.
--
-- > [!WARNING]
-- > Remember to call `syncmap:delete(m)` once all threads have stopped using `m`
-- > to destroy the underlying OS mutexes and shared buckets.
--
-- **Example:**
-- ```euphoria
-- include std/syncmap.e
--
-- sequence counts = syncmap:new(32)
-- syncmap:put(counts, "hits", 1, syncmap:ADD)
-- ? syncmap:get(counts, "hits", 0) -- 1
-- syncmap:delete(counts)
-- ```
--
-- **See Also:**
-- `delete()`, `put()`, `get()`, `std/map.e`, `std/thread.e`
public function new(integer num_shards = DEFAULT_SHARDS)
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
-- Add or update an entry in concurrent map `m`.
--
-- **Parameters:**
-- - `m`: the concurrent map handle
-- - `key`: key object
-- - `val`: value object to store or apply
-- - `op`: operation code (default `PUT`). Valid values match `std/map.e`:
-- 		  `PUT`, `ADD`, `SUBTRACT`, `MULTIPLY`, `DIVIDE`, `APPEND`,
-- 		  `CONCAT`, `LEAVE`.
--
-- **See Also:**
--   `get`, `add`, `remove`, `has`
public procedure put(sequence m, object key, object val, object op = PUT)
	sequence shard = m[key_shard(key, length(m))]
	atom mtx = shard[1]
	atom data = shard[2]
	mutex_lock(mtx)
	sequence entries = shared_get(data)
	integer idx = find_key_index(entries, key)
	integer crashed = 0
	sequence err_msg = ""

	switch op do
		case PUT then
			if idx > 0 then
				entries[idx][2] = val
			else
				entries = append(entries, {key, val})
			end if

		case ADD then
			if idx > 0 then
				entries[idx][2] = val + entries[idx][2]
			else
				entries = append(entries, {key, val})
			end if

		case SUBTRACT then
			if idx > 0 then
				entries[idx][2] = entries[idx][2] - val
			else
				entries = append(entries, {key, val})
			end if

		case MULTIPLY then
			if idx > 0 then
				entries[idx][2] = val * entries[idx][2]
			else
				crashed = 1
				err_msg = "Inappropriate initial operation given to syncmap.e:put()"
			end if

		case DIVIDE then
			if idx > 0 then
				entries[idx][2] = entries[idx][2] / val
			else
				crashed = 1
				err_msg = "Inappropriate initial operation given to syncmap.e:put()"
			end if

		case APPEND then
			if idx > 0 then
				entries[idx][2] = append(entries[idx][2], val)
			else
				entries = append(entries, {key, {val}})
			end if

		case CONCAT then
			if idx > 0 then
				entries[idx][2] = entries[idx][2] & val
			else
				entries = append(entries, {key, val})
			end if

		case LEAVE then
			if idx = 0 then
				entries = append(entries, {key, val})
			end if

		case else
			crashed = 1
			err_msg = "Unknown operation given to syncmap.e:put()"
	end switch

	if not crashed then
		shared_set(data, entries)
	end if
	mutex_unlock(mtx)
	if crashed then
		error:crash(err_msg)
	end if
end procedure

--**
-- Atomically add `delta` to the numeric value stored at `key` (initializing
-- to `0` if missing) and return the updated value.
--
-- **Parameters:**
-- - `m`: the concurrent map handle
-- - `key`: key object
-- - `delta`: numeric increment
--
-- **Returns:**
--   An **atom**, the updated value stored at `key`.
--
-- **See Also:**
--   `put`, `get`
public function add(sequence m, object key, atom delta)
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
-- Get the value associated with `key`, or `default_val` if not present.
--
-- **Parameters:**
-- - `m`: the concurrent map handle
-- - `key`: key object to look up
-- - `default_val`: value returned if `key` is absent (default `0`)
--
-- **See Also:**
--   `has`, `put`, `values`
public function get(sequence m, object key, object default_val = 0)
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
-- Return `1` if `key` exists in concurrent map `m`, else `0`.
--
-- **Parameters:**
-- - `m`: the concurrent map handle
-- - `key`: key object to inspect
--
-- **See Also:**
--   `get`, `put`, `remove`
public function has(sequence m, object key)
	sequence shard = m[key_shard(key, length(m))]
	atom mtx = shard[1]
	atom data = shard[2]
	mutex_lock(mtx)
	sequence entries = shared_get(data)
	mutex_unlock(mtx)
	return find_key_index(entries, key) > 0
end function

--**
-- Remove `key` from concurrent map `m` if present.
--
-- **Parameters:**
-- - `m`: the concurrent map handle
-- - `key`: key object to remove
--
-- **See Also:**
--   `clear`, `has`
public procedure remove(sequence m, object key)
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
-- Clear all entries from concurrent map `m`.
--
-- **Parameters:**
-- - `m`: the concurrent map handle
--
-- **See Also:**
--   `remove`, `delete`
public procedure clear(sequence m)
	for i = 1 to length(m) do
		atom mtx = m[i][1]
		atom data = m[i][2]
		mutex_lock(mtx)
		shared_set(data, {})
		mutex_unlock(mtx)
	end for
end procedure

--**
-- Return the total number of entries across all shards.
--
-- Locks one shard at a time, so under concurrent writes the returned count is
-- an **eventual snapshot** rather than a globally atomic count.
--
-- **Parameters:**
-- - `m` (`sequence`): Concurrent map handle.
--
-- **Returns:**
-- `integer` — Total number of entries counted across shards.
--
-- **See Also:**
-- `keys()`, `values()`, `pairs()`, `clear()`
public function size(sequence m)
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
-- Return a snapshot sequence of all keys currently stored in `m`.
--
-- **Parameters:**
-- - `m`: the concurrent map handle
-- - `sorted_result`: optional integer; if non-zero, sort the keys before returning (default `0`).
--
-- **See Also:**
--   `values`, `pairs`, `has`
public function keys(sequence m, integer sorted_result = 0)
	sequence result = {}
	for i = 1 to length(m) do
		atom mtx = m[i][1]
		atom data = m[i][2]
		mutex_lock(mtx)
		sequence entries = shared_get(data)
		mutex_unlock(mtx)
		for j = 1 to length(entries) do
			result = append(result, entries[j][1])
		end for
	end for
	if sorted_result then
		return stdsort:sort(result)
	end if
	return result
end function

--**
-- Return values, without their keys, from concurrent map `m`.
--
-- **Parameters:**
-- - `m`: the concurrent map handle
-- - `key_list`: optional sequence of keys whose values to return
-- - `default_values`: optional default value or sequence of default values when `key_list` is provided
--
-- **See Also:**
--   `get`, `keys`, `pairs`
public function values(sequence m, object key_list = 0, object default_values = 0)
	if sequence(key_list) then
		if atom(default_values) then
			default_values = repeat(default_values, length(key_list))
		elsif length(default_values) < length(key_list) then
			default_values &= repeat(default_values[$], length(key_list) - length(default_values))
		end if

		for i = 1 to length(key_list) do
			key_list[i] = get(m, key_list[i], default_values[i])
		end for
		return key_list
	end if

	sequence result = {}
	for i = 1 to length(m) do
		atom mtx = m[i][1]
		atom data = m[i][2]
		mutex_lock(mtx)
		sequence entries = shared_get(data)
		mutex_unlock(mtx)
		for j = 1 to length(entries) do
			result = append(result, entries[j][2])
		end for
	end for
	return result
end function

--**
-- Return all `{key, value}` pairs currently stored in concurrent map `m`.
--
-- **Parameters:**
-- - `m`: the concurrent map handle
-- - `sorted_result`: optional integer; if non-zero, sort the pairs before returning (default `0`).
--
-- **See Also:**
--   `get`, `keys`, `values`
public function pairs(sequence m, integer sorted_result = 0)
	sequence result = {}
	for i = 1 to length(m) do
		atom mtx = m[i][1]
		atom data = m[i][2]
		mutex_lock(mtx)
		sequence entries = shared_get(data)
		mutex_unlock(mtx)
		for j = 1 to length(entries) do
			result = append(result, entries[j])
		end for
	end for
	if sorted_result then
		return stdsort:sort(result)
	end if
	return result
end function

--**
-- Destroy all internal OS mutexes and shared buckets owned by `m`.
--
-- **Parameters:**
-- - `m` (`sequence`): Concurrent map handle.
--
-- > [!WARNING]
-- > Must be called explicitly **exactly once** after all worker threads have
-- > finished accessing `m`. Unlike `std/map.e`, concurrent maps are not
-- > automatically freed by reference counting.
--
-- **See Also:**
-- `new()`, `clear()`, `shared_destroy()`, `mutex_destroy()`
public procedure delete(sequence m)
	for i = 1 to length(m) do
		shared_destroy(m[i][2])
		mutex_destroy(m[i][1])
	end for
end procedure
