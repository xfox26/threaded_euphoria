--****
-- # Declarative Data Parallelism
--
-- High-level data-parallel helpers built on top of `pool_create()`,
-- `pool_map()`, and `pool_shutdown()` from `std/thread.e`.
--
-- Every function handles small or empty inputs cleanly, creates and shuts down
-- its worker pool automatically, and preserves deterministic result order.
--
-- - **Namespace:** `parallel`
-- - **Include:** `include std/parallel.e`
-- - **Thread-Safety:** Thread-safe (spawns and joins isolated OS worker pools internally)
-- - **Platforms:** Linux, Windows
--
-- > [!TIP]
-- > Each call creates and destroys a fresh worker pool. For small inputs (for example,
-- > fewer than 64 items in `par_sort()`) or when running many consecutive batches in a
-- > hot loop, prefer sequential helpers or a reusable pool via `pool_create()`,
-- > `pool_map()`, and `pool_shutdown()` from `std/thread.e`.
--
-- > [!WARNING]
-- > Callbacks (`rid`, `pred_rid`, `map_rid`, `match_rid`) execute inside isolated worker
-- > threads. Never pass or return thread-local handles from `std/map.e`, `std/stack.e`,
-- > or `std/eumem.e`. Use pure Euphoria sequences, channels, or `std/syncmap.e` instead.

namespace parallel

public include std/thread.e
include std/filesys.e
include std/sort.e

function resolve_workers(integer workers, integer item_count)
	if workers <= 0 then
		workers = thread_cpu_count()
	end if
	if workers < 1 then
		workers = 1
	end if
	if item_count > 0 and workers > item_count then
		workers = item_count
	end if
	return workers
end function

function make_chunks(sequence items, integer num_chunks)
	integer n = length(items)
	if n = 0 then
		return {}
	end if
	if num_chunks < 1 then
		num_chunks = 1
	end if
	if num_chunks > n then
		num_chunks = n
	end if
	sequence chunks = repeat({}, num_chunks)
	integer base = floor(n / num_chunks)
	integer rem = remainder(n, num_chunks)
	integer pos = 1
	for i = 1 to num_chunks do
		integer sz = base
		if i <= rem then
			sz += 1
		end if
		chunks[i] = items[pos .. pos + sz - 1]
		pos += sz
	end for
	return chunks
end function

function filter_chunk_worker(sequence args)
	sequence chunk = args[1]
	integer pred_rid = args[2]
	sequence kept = {}
	for i = 1 to length(chunk) do
		if call_func(pred_rid, {chunk[i]}) != 0 then
			kept = append(kept, chunk[i])
		end if
	end for
	return kept
end function

function map_chunk_worker(sequence args)
	sequence chunk = args[1]
	integer map_rid = args[2]
	integer n = length(chunk)
	sequence out = repeat(0, n)
	for i = 1 to n do
		out[i] = call_func(map_rid, {chunk[i]})
	end for
	return out
end function

function sort_chunk_worker(sequence chunk)
	return sort(chunk)
end function

function merge_two_sorted(sequence a, sequence b)
	integer la = length(a)
	integer lb = length(b)
	sequence out = repeat(0, la + lb)
	integer ia = 1
	integer ib = 1
	integer io = 1
	while ia <= la and ib <= lb do
		if compare(a[ia], b[ib]) <= 0 then
			out[io] = a[ia]
			ia += 1
		else
			out[io] = b[ib]
			ib += 1
		end if
		io += 1
	end while
	while ia <= la do
		out[io] = a[ia]
		ia += 1
		io += 1
	end while
	while ib <= lb do
		out[io] = b[ib]
		ib += 1
		io += 1
	end while
	return out
end function

function walk_recursive(sequence dir_path, integer match_rid)
	sequence results = {}
	object entries = dir(dir_path)
	if atom(entries) then
		return {}
	end if
	for i = 1 to length(entries) do
		sequence e = entries[i]
		sequence name = e[D_NAME]
		if equal(name, ".") or equal(name, "..") then
			continue
		end if
		sequence full = dir_path
		if length(full) > 0 and full[$] != '/' and full[$] != '\\' then
			full &= SLASH
		end if
		full &= name
		if find('d', e[D_ATTRIBUTES]) then
			results &= walk_recursive(full, match_rid)
		else
			if match_rid < 0 or call_func(match_rid, {full}) != 0 then
				results = append(results, full)
			end if
		end if
	end for
	return results
end function

function walk_subtree_worker(sequence args)
	return walk_recursive(args[1], args[2])
end function

--****
-- ## Routines

--**
-- Apply `rid(item)` to every element of `items` in parallel and return results
-- in the original order.
--
-- **Parameters:**
-- - `items` (`sequence`): Input elements to transform.
-- - `rid` (`integer`): `routine_id` of a 1-argument Euphoria function.
-- - `workers` (`integer`, default `0`): Maximum worker threads (`0` uses
--   `thread_cpu_count()`, clamped to `[1, length(items)]`).
--
-- **Returns:**
-- `sequence` — Transformed results matching the exact order of `items` (`{}` if empty).
--
-- > [!NOTE]
-- > When `length(items) <= 1` or resolved `workers <= 1`, `par_map()` executes
-- > inline on the calling thread without spawning a worker pool.
--
-- > [!WARNING]
-- > Do not pass or return `std/map.e`, `std/stack.e`, or `std/eumem.e` handles
-- > inside `rid`. Workers run on isolated heaps with a snapshot of module globals.
--
-- **Example:**
-- ```euphoria
-- include std/parallel.e
--
-- function square(atom x)
--     return x * x
-- end function
--
-- sequence out = par_map({1, 2, 3, 4}, routine_id("square")) -- {1, 4, 9, 16}
-- ```
--
-- **See Also:**
-- `par_filter()`, `par_reduce()`, `pool_map()`, `pool_create()`, `std/thread.e`
public function par_map(sequence items, integer rid, integer workers = 0)
	integer n = length(items)
	if n = 0 then
		return {}
	end if
	integer w = resolve_workers(workers, n)
	if w <= 1 or n <= 1 then
		sequence out = repeat(0, n)
		for i = 1 to n do
			out[i] = call_func(rid, {items[i]})
		end for
		return out
	end if
	sequence chunks = make_chunks(items, w)
	sequence jobs = repeat(0, length(chunks))
	for i = 1 to length(chunks) do
		jobs[i] = {chunks[i], rid}
	end for
	sequence pool = pool_create(w)
	sequence chunk_results = pool_map(pool, routine_id("map_chunk_worker"), jobs)
	pool_shutdown(pool)
	sequence out = {}
	for i = 1 to length(chunk_results) do
		out &= chunk_results[i]
	end for
	return out
end function

--**
-- Keep only elements of `items` where `pred_rid(item)` returns non-zero,
-- executing predicates in parallel and preserving original order.
--
-- **Parameters:**
-- - `items` (`sequence`): Input elements to filter.
-- - `pred_rid` (`integer`): `routine_id` of a 1-argument predicate function
--   returning non-zero to keep an item or `0` to drop it.
-- - `workers` (`integer`, default `0`): Maximum worker threads (`0` uses
--   `thread_cpu_count()`, clamped to `[1, length(items)]`).
--
-- **Returns:**
-- `sequence` — Retained elements in their original relative order (`{}` if empty).
--
-- > [!NOTE]
-- > When `length(items) <= 1` or resolved `workers <= 1`, filtering runs inline
-- > on the calling thread without creating a worker pool.
--
-- > [!WARNING]
-- > Keep `pred_rid` free of thread-local handles from `std/map.e`, `std/stack.e`,
-- > or `std/eumem.e`; pass pure data or `std/syncmap.e` handles instead.
--
-- **Example:**
-- ```euphoria
-- include std/parallel.e
--
-- function is_even(integer x)
--     return remainder(x, 2) = 0
-- end function
--
-- sequence evens = par_filter({1, 2, 3, 4, 5, 6}, routine_id("is_even")) -- {2, 4, 6}
-- ```
--
-- **See Also:**
-- `par_map()`, `par_reduce()`, `std/thread.e`
public function par_filter(sequence items, integer pred_rid, integer workers = 0)
	integer n = length(items)
	if n = 0 then
		return {}
	end if
	integer w = resolve_workers(workers, n)
	if w <= 1 or n <= 1 then
		return filter_chunk_worker({items, pred_rid})
	end if
	sequence chunks = make_chunks(items, w)
	sequence jobs = repeat(0, length(chunks))
	for i = 1 to length(chunks) do
		jobs[i] = {chunks[i], pred_rid}
	end for
	sequence pool = pool_create(w)
	sequence kept_chunks = pool_map(pool, routine_id("filter_chunk_worker"), jobs)
	pool_shutdown(pool)
	sequence out = {}
	for i = 1 to length(kept_chunks) do
		out &= kept_chunks[i]
	end for
	return out
end function

--**
-- Map `items` in parallel using `map_rid(item)` and fold all mapped values
-- left-to-right starting from `init_val` using `combine_rid(acc, val)`.
--
-- **Parameters:**
-- - `items` (`sequence`): Input elements to map and reduce.
-- - `map_rid` (`integer`): `routine_id` of a 1-argument mapping function run in parallel.
-- - `combine_rid` (`integer`): `routine_id` of a 2-argument folding function
--   `combine(acc, val)` executed sequentially on the calling thread.
-- - `init_val` (`object`, default `0`): Initial accumulator value.
-- - `workers` (`integer`, default `0`): Maximum worker threads for the map phase
--   (`0` uses `thread_cpu_count()`).
--
-- **Returns:**
-- `object` — Final accumulated value (`init_val` if `items` is empty).
--
-- > [!NOTE]
-- > Because the reduction fold runs deterministically left-to-right on the calling
-- > thread after `par_map()` completes, `combine_rid` does not need to be commutative
-- > or associative.
--
-- **Example:**
-- ```euphoria
-- include std/parallel.e
--
-- function square(atom x)
--     return x * x
-- end function
--
-- function add_acc(atom acc, atom val)
--     return acc + val
-- end function
--
-- atom total = par_reduce({1, 2, 3, 4}, routine_id("square"), routine_id("add_acc"), 0) -- 30
-- ```
--
-- **See Also:**
-- `par_map()`, `par_filter()`, `par_sort()`, `std/thread.e`
public function par_reduce(sequence items, integer map_rid, integer combine_rid, object init_val = 0, integer workers = 0)
	sequence mapped = par_map(items, map_rid, workers)
	object acc = init_val
	for i = 1 to length(mapped) do
		acc = call_func(combine_rid, {acc, mapped[i]})
	end for
	return acc
end function

--**
-- Sort `items` in ascending order using parallel chunk sorting followed by
-- deterministic k-way merge.
--
-- **Parameters:**
-- - `items` (`sequence`): Sequence of comparable Euphoria objects to sort.
-- - `workers` (`integer`, default `0`): Maximum worker threads (`0` uses
--   `thread_cpu_count()`, clamped to `[1, length(items)]`).
--
-- **Returns:**
-- `sequence` — Sorted copy of `items` in ascending `compare()` order.
--
-- > [!TIP]
-- > For fewer than `64` items (or when resolved `workers <= 1`), `par_sort()`
-- > automatically falls back to sequential `std/sort.e`'s `sort()` to avoid
-- > thread-pool startup overhead.
--
-- **Example:**
-- ```euphoria
-- include std/parallel.e
--
-- sequence sorted = par_sort({5, 1, 4, 2, 3}) -- {1, 2, 3, 4, 5}
-- ```
--
-- **See Also:**
-- `sort()`, `par_map()`, `std/sort.e`, `std/thread.e`
public function par_sort(sequence items, integer workers = 0)
	integer n = length(items)
	if n <= 1 then
		return items
	end if
	integer w = resolve_workers(workers, n)
	if w <= 1 or n < 64 then
		return sort(items)
	end if
	sequence chunks = make_chunks(items, w)
	sequence pool = pool_create(w)
	sequence sorted_chunks = pool_map(pool, routine_id("sort_chunk_worker"), chunks)
	pool_shutdown(pool)
	while length(sorted_chunks) > 1 do
		sequence next_round = {}
		integer i = 1
		while i <= length(sorted_chunks) do
			if i + 1 <= length(sorted_chunks) then
				next_round = append(next_round, merge_two_sorted(sorted_chunks[i], sorted_chunks[i + 1]))
				i += 2
			else
				next_round = append(next_round, sorted_chunks[i])
				i += 1
			end if
		end while
		sorted_chunks = next_round
	end while
	return sorted_chunks[1]
end function

--**
-- Recursively walk `root_dir`, traversing top-level subdirectories in parallel.
-- Optional `match_rid(full_path)` filters which file paths are returned.
--
-- **Parameters:**
-- - `root_dir` (`sequence`): Root directory path to traverse.
-- - `match_rid` (`integer`, default `-1`): Optional `routine_id` of a 1-argument
--   filter function receiving `full_path` and returning non-zero to include the file
--   (`-1` includes all files).
-- - `workers` (`integer`, default `0`): Maximum worker threads (`0` uses
--   `thread_cpu_count()`, clamped to `[1, length(top_level_subdirs)]`).
--
-- **Returns:**
-- `sequence` — Deterministically sorted list of matching file paths (`{}` if
-- `root_dir` does not exist or cannot be read).
--
-- > [!NOTE]
-- > Parallelism is partitioned across the immediate subdirectories of `root_dir`;
-- > `.` and `..` entries are skipped. If `root_dir` has zero or one subdirectory,
-- > traversal runs on the calling thread.
--
-- > [!WARNING]
-- > If you supply `match_rid`, ensure it does not rely on thread-local handles from
-- > `std/map.e`, `std/stack.e`, or `std/eumem.e`.
--
-- **Example:**
-- ```euphoria
-- include std/parallel.e
-- include std/filesys.e
--
-- function is_eu(sequence path)
--     return equal(fileext(path), "e")
-- end function
--
-- sequence files = par_walk_dir("include/std", routine_id("is_eu"))
-- ```
--
-- **See Also:**
-- `walk_dir()`, `par_map()`, `par_filter()`, `std/filesys.e`, `std/thread.e`
public function par_walk_dir(sequence root_dir, integer match_rid = -1, integer workers = 0)
	object entries = dir(root_dir)
	if atom(entries) then
		return {}
	end if
	sequence files = {}
	sequence subdirs = {}
	for i = 1 to length(entries) do
		sequence e = entries[i]
		sequence name = e[D_NAME]
		if equal(name, ".") or equal(name, "..") then
			continue
		end if
		sequence full = root_dir
		if length(full) > 0 and full[$] != '/' and full[$] != '\\' then
			full &= SLASH
		end if
		full &= name
		if find('d', e[D_ATTRIBUTES]) then
			subdirs = append(subdirs, full)
		else
			if match_rid < 0 or call_func(match_rid, {full}) != 0 then
				files = append(files, full)
			end if
		end if
	end for
	if length(subdirs) = 0 then
		return sort(files)
	end if
	integer w = resolve_workers(workers, length(subdirs))
	if w <= 1 or length(subdirs) = 1 then
		for i = 1 to length(subdirs) do
			files &= walk_recursive(subdirs[i], match_rid)
		end for
		return sort(files)
	end if
	sequence jobs = repeat(0, length(subdirs))
	for i = 1 to length(subdirs) do
		jobs[i] = {subdirs[i], match_rid}
	end for
	sequence pool = pool_create(w)
	sequence sub_results = pool_map(pool, routine_id("walk_subtree_worker"), jobs)
	pool_shutdown(pool)
	for i = 1 to length(sub_results) do
		files &= sub_results[i]
	end for
	return sort(files)
end function
