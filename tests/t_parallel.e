include std/unittest.e
include std/parallel.e
include std/sort.e
include std/search.e

function square(integer x)
	return x * x
end function

function is_even(integer x)
	return remainder(x, 2) = 0
end function

function add_acc(atom a, atom b)
	return a + b
end function

function is_e_file(sequence path)
	return ends(".e", path)
end function

-- 1. par_map
test_equal("par_map empty", {}, par_map({}, routine_id("square"), 2))
test_equal("par_map 1..10", {1,4,9,16,25,36,49,64,81,100},
	par_map({1,2,3,4,5,6,7,8,9,10}, routine_id("square"), 4))

-- 2. par_filter
test_equal("par_filter evens", {2,4,6,8,10},
	par_filter({1,2,3,4,5,6,7,8,9,10}, routine_id("is_even"), 4))

-- 3. par_reduce
test_equal("par_reduce sum of squares 1..10", 385,
	par_reduce({1,2,3,4,5,6,7,8,9,10}, routine_id("square"), routine_id("add_acc"), 0, 4))

-- 4. par_sort (above parallel threshold >= 64)
sequence unsorted = {}
for i = 200 to 1 by -1 do
	unsorted = append(unsorted, remainder(i * 37, 200))
end for
test_equal("par_sort matches std sort", sort(unsorted), par_sort(unsorted, 4))

-- 5. par_walk_dir on include/std
sequence found = par_walk_dir("../include/std", routine_id("is_e_file"), 2)
test_true("par_walk_dir found std/thread.e", length(found) >= 10)

test_report()
