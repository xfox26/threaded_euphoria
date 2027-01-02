--****
-- # Utilities
--
-- Miscellaneous helper routines for inline conditional selection and sparse
-- indexed sequence construction.
--
-- - **Namespace:** `utils`
-- - **Include:** `include std/utils.e`
-- - **Thread-Safety:** Thread-safe (pure stateless routines)
-- - **Platforms:** Linux, Windows, macOS, BSD

namespace utils

--****
-- ## Routines

--**
-- Embed an inline conditional test inside an expression (`iif` stands for
-- *inline if* or *immediate if*).
--
-- **Parameters:**
-- - `test` (`atom`): Condition value; any non-zero value selects `ifTrue`.
-- - `ifTrue` (`object`): Value returned when `test` is non-zero.
-- - `ifFalse` (`object`): Value returned when `test` is zero.
--
-- **Returns:**
-- `object` — Either `ifTrue` or `ifFalse`, depending on `test`.
--
-- > [!WARNING]
-- > `iif()` evaluates **BOTH** `ifTrue` and `ifFalse` eagerly before the
-- > function is called — Euphoria has no lazy argument evaluation here.
-- > Never place division by zero, out-of-bounds/atom indexing, or expressions
-- > with unwanted side effects in an unselected branch. For example, this is
-- > **unsafe** when `var` may be an atom:
-- > ```euphoria
-- > object first = iif(sequence(var), var[1], var) -- CRASHES if var is an atom!
-- > ```
-- > Use an `if`/`else` block whenever a branch is only valid conditionally:
-- > ```euphoria
-- > object first
-- > if sequence(var) then
-- >     first = var[1]
-- > else
-- >     first = var
-- > end if
-- > ```
--
-- **Example:**
-- ```euphoria
-- include std/utils.e
--
-- sequence msg = sprintf("%s: %s", {
--     iif(err_type = 'E', "Fatal error", "Warning"),
--     err_text
-- })
-- ```
--
-- **See Also:**
-- `assign()`, `std/types.e`
public function iif(atom test, object ifTrue, object ifFalse)
	if test then
		return ifTrue
	end if
	return ifFalse
end function

--**
-- Build a sequence by assigning up to 10 values to explicit 1-based positions.
--
-- Pairs `(iN, valN)` are processed from left to right and stop at the first
-- index equal to `0`. The returned sequence has length equal to the largest
-- supplied index, with unassigned slots initialized to `0`.
--
-- **Parameters:**
-- - `i1` (`integer`): 1-based target index for `val1`.
-- - `val1` (`object`): Value placed at position `i1`.
-- - `i2`..`i10` (`integer`, default `0`): Optional 1-based indices; scanning
--   stops at the first `0`.
-- - `val2`..`val10` (`object`, default `0`): Values placed at the
--   corresponding indices `i2`..`i10`.
--
-- **Returns:**
-- `sequence` — Sequence of length `max(i1, ..., iN)` with assigned elements
-- populated and all other positions set to `0`.
--
-- > [!NOTE]
-- > Passing a very large index allocates a dense sequence of that length
-- > initialized with `0`. Passing a negative index raises a subscript error.
--
-- **Example:**
-- ```euphoria
-- include std/utils.e
--
-- sequence s = assign(2, "second", 4, "fourth")
-- -- s is {0, "second", 0, "fourth"}
-- ```
--
-- **See Also:**
-- `iif()`, `std/sequence.e`
public function assign(integer i1, object val1, 
                       integer i2  = 0, object val2  = 0,
                       integer i3  = 0, object val3  = 0,
                       integer i4  = 0, object val4  = 0,
                       integer i5  = 0, object val5  = 0,
                       integer i6  = 0, object val6  = 0,
                       integer i7  = 0, object val7  = 0,
                       integer i8  = 0, object val8  = 0,
                       integer i9  = 0, object val9  = 0,
                       integer i10 = 0, object val10 = 0)
	   sequence s = {i1, val1, i2, val2, i3, val3, i4, val4, i5, val5, i6, val6, i7, val7, i8, val8, i9, val9, i10, val10}
	   for i = 3 to 19 by 2 do
	       if s[i] = 0 then
	           return assign_s(s[1..i-1])
	       end if
	   end for
	   return assign_s(s)
end function

function assign_s(sequence s)
    integer maxi
    sequence ret
    maxi=0
    for i = 1 to length(s) by 2 do
            if s[i] > maxi then
                    maxi = s[i]
            end if
    end for
    ret = repeat(0,maxi)
    for i = 1 to length(s) by 2 do
            ret[s[i]] = s[i+1]
    end for
    return ret     
end function
--**
-- @nodoc@
public function iff(atom test, object ifTrue, object ifFalse)
	return iif(test, ifTrue, ifFalse)
end function
