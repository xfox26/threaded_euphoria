--****
-- # Sorting
--
-- Sequence sorting and merging routines supporting standard ordering, custom
-- comparator functions, and multi-column record sorting.
--
-- - **Namespace:** `stdsort`
-- - **Include:** `include std/sort.e`
-- - **Thread-Safety:** Thread-safe (pure value-semantics sorting)

namespace stdsort

--****
-- ## Constants

public constant
--**
-- Ascending sort order, always the default.
--
-- When a sequence is sorted in `ASCENDING` order, its first element
-- is the smallest as per the sort order and its last element is the
-- largest
	ASCENDING = 1,

	--** The normal sort order used by the custom comparison routine.
	NORMAL_ORDER = ASCENDING,

--**
-- Descending sort order, which is the reverse of `ASCENDING`.
	DESCENDING = -1,

	--** Reverses the sense of the order returned by a custom comparison routine.
	REVERSE_ORDER = DESCENDING


--****
-- ## Routines

--**
-- Sort the elements of a sequence in ascending or descending order.
--
-- Elements may be any mix of atoms and sequences; ordering follows the built-in
-- `compare()` function.
--
-- **Parameters:**
-- - `x` (`sequence`): Sequence to sort.
-- - `order` (`integer`, default `ASCENDING`): Sort direction (`ASCENDING` or `DESCENDING`).
--
-- **Returns:**
-- `sequence` — A sorted copy of `x` (the caller's original sequence is unchanged).
--
-- > [!NOTE]
-- > `sort()` uses the Shell sort algorithm, which is **not stable**: elements that
-- > compare equal may change order relative to each other.
--
-- > [!TIP]
-- > For very large sequences on multi-core machines, consider `parallel_sort()` in
-- > `std/parallel.e` to sort chunks concurrently across OS threads.
--
-- **Example:**
-- ```euphoria
-- include std/sort.e
--
-- constant student_ages = {18, 21, 16, 23, 17, 16, 20, 20, 19}
-- sequence sorted_ages = sort(student_ages)
-- -- {16, 16, 17, 18, 19, 20, 20, 21, 23}
-- ```
--
-- **See Also:**
-- `custom_sort()`, `sort_columns()`, `insertion_sort()`, `merge()`, `compare()`, `std/parallel.e`
public function sort(sequence x, integer order = ASCENDING)
	integer gap, j, first, last
	object tempi, tempj

	if order >= 0 then
		order = -1
	else
		order = 1
	end if


	last = length(x)
	gap = floor(last / 10) + 1
	while 1 do
		first = gap + 1
		for i = first to last do
			tempi = x[i]
			j = i - gap
			while 1 do
				tempj = x[j]
				if eu:compare(tempi, tempj) != order then
					j += gap
					exit
				end if
				x[j+gap] = tempj
				if j <= gap then
					exit
				end if
				j -= gap
			end while
			x[j] = tempi
		end for
		if gap = 1 then
			return x
		else
			gap = floor(gap / 7) + 1
		end if
	end while
end function

--**
-- Sort the elements of a sequence according to a user-defined comparison routine.
--
-- **Parameters:**
-- - `custom_compare` (`integer`): `routine_id` of the comparator function.
-- - `x` (`sequence`): Sequence of items to sort.
-- - `data` (`object`, default `{}`): Optional user data. Pass `{}` for no user data,
--   an atom, or a non-empty sequence (only `data[1]` is passed to the comparator).
-- - `order` (`integer`, default `NORMAL_ORDER`): `NORMAL_ORDER` or `REVERSE_ORDER`.
--
-- **Returns:**
-- `sequence` — A sorted copy of `x`.
--
-- > [!IMPORTANT]
-- > **Comparator contract:**
-- > - Return a **negative** integer (`-1`) if `a` must appear before `b`.
-- > - Return `0` if `a` and `b` are equivalent (relative order does not matter).
-- > - Return a **positive** integer (`1`) if `a` must appear after `b`.
-- > - When `data` is omitted or `{}`, signature is `function cmp(object a, object b)`.
-- > - When `data` is an atom or non-empty sequence, signature is
-- >   `function cmp(object a, object b, object user_data)` — it may return either an
-- >   integer result or `{integer_result, updated_user_data}`.
-- > - The comparison must define a strict weak ordering (transitive and consistent).
--
-- > [!NOTE]
-- > `order = REVERSE_ORDER` reverses the sense of the comparator's return value.
-- > `custom_sort()` uses Shell sort and is **not stable**.
--
-- **Examples:**
-- ```euphoria
-- include std/sort.e
-- include std/text.e
--
-- constant students = {{"Anne", 18}, {"Bob", 21}, {"Chris", 16}, {"Diane", 23}}
--
-- function byage(object a, object b)
--     if equal(a[2], b[2]) then
--         return compare(upper(a[1]), upper(b[1]))
--     end if
--     return compare(a[2], b[2])
-- end function
--
-- sequence asc  = custom_sort(routine_id("byage"), students)
-- sequence desc = custom_sort(routine_id("byage"), students, , REVERSE_ORDER)
-- ```
--
-- **See Also:**
-- `sort()`, `sort_columns()`, `merge()`, `insertion_sort()`, `compare()`, `NORMAL_ORDER`, `REVERSE_ORDER`
public function custom_sort(integer custom_compare, sequence x, object data = {}, integer order = NORMAL_ORDER)
	integer gap, j, first, last
	object tempi, tempj, result
	sequence args = {0, 0}

	if order >= 0 then
		order = -1
	else
		order = 1
	end if

	if atom(data) then
		args &= data
	elsif length(data) then
		args = append(args, data[1])
	end if

	last = length(x)
	gap = floor(last / 10) + 1
	while 1 do
		first = gap + 1
		for i = first to last do
			tempi = x[i]
			args[1] = tempi
			j = i - gap
			while 1 do
				tempj = x[j]
				args[2] = tempj
				result = call_func(custom_compare, args)
				if sequence(result) then
					args[3] = result[2]
					result = result[1]
				end if
				if eu:compare(result, 0) != order then
					j += gap
					exit
				end if
				x[j+gap] = tempj
				if j <= gap then
					exit
				end if
				j -= gap
			end while
			x[j] = tempi
		end for
		if gap = 1 then
			return x
		else
			gap = floor(gap / 7) + 1
		end if
	end while
end function


function column_compare(object a, object b, object cols)
-- Local function used by sort_columns()
	integer sign
	integer column

	for i = 1 to length(cols) do
		if cols[i] < 0 then
			sign = -1
			column = -cols[i]
		else
			sign = 1
			column = cols[i]
		end if
		if column <= length(a) then
			if column <= length(b) then
				if not equal(a[column], b[column]) then
					return sign * eu:compare(a[column], b[column])
				end if
			else
				return sign * -1
			end if
		else
			if column <= length(b) then
				return sign * 1
			else
				return 0
			end if
		end if
	end for
	return 0
end function

--**
-- Sort a sequence of records (sub-sequences) by one or more column indices.
--
-- Positive column indices sort ascending; negative indices sort descending.
-- Records shorter than a requested column index sort before records that have
-- that column.
--
-- **Parameters:**
-- - `x` (`sequence`): Sequence of sub-sequences (rows/records) to sort.
-- - `column_list` (`sequence`): Ordered list of 1-based column indices (negate for descending).
--
-- **Returns:**
-- `sequence` — A sorted copy of `x`.
--
-- > [!NOTE]
-- > Uses `custom_sort()` (Shell sort), which is **not stable**.
--
-- **Example:**
-- ```euphoria
-- include std/sort.e
-- include std/filesys.e
--
-- sequence dirlist = dir(".")
-- -- Sort by Size descending, then Name ascending
-- sequence sorted = sort_columns(dirlist, {-D_SIZE, D_NAME})
-- ```
--
-- **See Also:**
-- `sort()`, `custom_sort()`, `compare()`
public function sort_columns(sequence x, sequence column_list)
	return custom_sort(routine_id("column_compare"), x, {column_list})
end function


--**
-- Merge two pre-sorted sequences into a single sorted sequence.
--
-- This operation is stable: when elements from `a` and `b` compare equal,
-- elements from `a` are emitted before elements from `b`.
--
-- **Parameters:**
-- - `a` (`sequence`): First pre-sorted sequence.
-- - `b` (`sequence`): Second pre-sorted sequence (need not match length of `a`).
-- - `compfunc` (`integer`, default `-1`): `-1` to use built-in `compare()`, or
--   the `routine_id` of a 3-argument comparator `cmp(object x, object y, object userdata)`.
-- - `userdata` (`object`, default `""`): Extra argument always passed as the third
--   parameter to `compfunc`.
--
-- **Returns:**
-- `sequence` — Merged sequence containing all elements of `a` and `b`.
--
-- > [!IMPORTANT]
-- > Unlike `custom_sort()`, `merge()` **always** invokes `compfunc` with three
-- > arguments `{a[i], b[j], userdata}` — even when `userdata` is omitted.
--
-- **Example:**
-- ```euphoria
-- include std/sort.e
--
-- sequence x = sort({5, 3, 7, 1, 9, 0}) -- {0, 1, 3, 5, 7, 9}
-- sequence y = sort({6, 8, 10, 2})      -- {2, 6, 8, 10}
-- sequence m = merge(x, y)              -- {0, 1, 2, 3, 5, 6, 7, 8, 9, 10}
-- ```
--
-- **See Also:**
-- `sort()`, `insertion_sort()`, `custom_sort()`, `compare()`
public function merge(sequence a, sequence b, integer compfunc = -1, object userdata = "")
	integer al,bl,n,r
	sequence s
	
	al = 1
	bl = 1
	n = 1
	s = repeat(0, length(a) + length(b))
	if compfunc >= 0 then
		while al <= length(a) and bl <= length(b) do
			r = call_func(compfunc,{a[al], b[bl], userdata})
			if r <= 0 then
				s[n] = a[al]
				al += 1
			else
				s[n] = b[bl]
				bl += 1
			end if
			n += 1
		end while
		
	else
		while al <= length(a) and bl <= length(b) do
			r = compare(a[al], b[bl])
			if r <= 0 then
				s[n] = a[al]
				al += 1
			else
				s[n] = b[bl]
				bl += 1
			end if
			n += 1
		end while
	end if
	
	if al > length(a) then
		s[n .. $] = b[bl .. $]
	elsif bl > length(b) then
		s[n .. $] = a[al .. $]
	end if
	
	return s
end function

--**
-- Sort a sequence (and optionally insert an element or merge another sequence)
-- using stable insertion sort.
--
-- Usually much faster than `sort()` when `s` is already mostly sorted, making it
-- ideal for maintaining a sorted sequence incrementally.
--
-- **Parameters:**
-- - `s` (`sequence`): Sequence to sort.
-- - `e` (`object`, default `""`): Optional atom to insert into `s`, or a sequence
--   with more than one element to sort independently and `merge()` with `s`.
-- - `compfunc` (`integer`, default `-1`): `-1` to use built-in `compare()`, or
--   the `routine_id` of a 3-argument comparator `cmp(object x, object y, object userdata)`.
-- - `userdata` (`object`, default `""`): Extra argument always passed as the third
--   parameter to `compfunc`.
--
-- **Returns:**
-- `sequence` — Sorted sequence containing `s` (and `e` when provided).
--
-- > [!NOTE]
-- > Insertion sort is **stable** (equal elements preserve their relative order),
-- > unlike `sort()` and `custom_sort()`. Note that when `e` is a 1-element sequence,
-- > it is not merged in; pass an atom or a sequence of length >= 2.
--
-- **Example:**
-- ```euphoria
-- include std/sort.e
--
-- sequence sorted = {}
-- sorted = insertion_sort(sorted, 42)
-- sorted = insertion_sort(sorted, 10)
-- -- sorted is {10, 42}
-- ```
--
-- **See Also:**
-- `sort()`, `merge()`, `custom_sort()`, `compare()`
public function insertion_sort(sequence s, object e = "",  integer compfunc = -1, object userdata = "")
	object key
	integer a
	
	if atom(e) then
		s &= e
	elsif length(e) > 1 then
		return merge(insertion_sort(s,,compfunc, userdata), insertion_sort(e,,compfunc, userdata), compfunc, userdata)
	end if

	if compfunc = -1 then
		
		for j = 2 to length(s) label "outer" do
			key = s[j]
			for i = j - 1 to 1 by -1 do
				if compare(s[i], key) <= 0 then
					a = i+1
					if a != j then
						s[a+1 .. j] = s[a .. j-1]
						s[a] = key
					end if
					continue "outer"
				end if
				a = i
			end for
			s[a+1 .. j] = s[a .. j-1]
			s[a] = key
		end for
	else
		for j = 2 to length(s) label "outer" do
			key = s[j]
			for i = j - 1 to 1 by -1 do
				if call_func(compfunc,{s[i], key, userdata}) <= 0 then
					a = i+1
					if a != j then
						s[a+1 .. j] = s[a .. j-1]
						s[a] = key
					end if
					continue "outer"
				end if
				a = i
			end for
			s[a+1 .. j] = s[a .. j-1]
			s[a] = key
		end for
	end if	
	return s
end function
