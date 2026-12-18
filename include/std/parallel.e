--****
-- == Declarative Data Parallelism
--
-- <<LEVELTOC level=2 depth=4>>
--
-- === General Notes
--
-- High-level data-parallel helpers built on top of [[:pool_create]],
-- [[:pool_map]], and [[:pool_shutdown]] from ##std/thread.e##.
--
-- Every function handles small or empty inputs cleanly, creates and shuts down
-- its worker pool automatically, and preserves deterministic result order.
--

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
-- === Routines
--

--**
-- Apply ##rid(item)## to every element of ##items## in parallel and return results
-- in the original order.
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
-- Keep only elements of ##items## where ##pred_rid(item)## returns non-zero,
-- executing predicates in parallel and preserving original order.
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
-- Map ##items## in parallel using ##map_rid(item)## and fold all mapped values
-- left-to-right starting from ##init_val## using ##combine_rid(acc, val)##.
public function par_reduce(sequence items, integer map_rid, integer combine_rid, object init_val = 0, integer workers = 0)
	sequence mapped = par_map(items, map_rid, workers)
	object acc = init_val
	for i = 1 to length(mapped) do
		acc = call_func(combine_rid, {acc, mapped[i]})
	end for
	return acc
end function

--**
-- Sort ##items## in ascending order using parallel chunk sorting followed by
-- deterministic k-way merge.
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
-- Recursively walk ##root_dir##, traversing top-level subdirectories in parallel.
-- Optional ##match_rid(full_path)## filters which file paths are returned.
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
