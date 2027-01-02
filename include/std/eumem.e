--****
-- # Pseudo Memory
--
-- Index-based pseudo-RAM heap emulated with a Euphoria sequence (`ram_space`)
-- and a free list. Primarily used to emulate pass-by-reference handles such as
-- `std/map.e` and `std/stack.e`.
--
-- - **Namespace:** `eumem`
-- - **Include:** `include std/eumem.e`
-- - **Thread-Safety:** Isolated per thread (each OS thread has its own `ram_space`; never pass handles across threads)
-- - **Platforms:** Linux, Windows, macOS, BSD, ARM
--
-- > [!WARNING]
-- > `ram_space` is **thread-local**. Under `std/thread.e`, every worker thread
-- > receives its own isolated copy of `ram_space` and `ram_free_list`. **NEVER**
-- > pass `eumem` handles — or handles built on `eumem` such as `std/map.e` and
-- > `std/stack.e` — across OS threads (via `thread_create()` args, return values,
-- > or channels). Doing so causes dangling indexes, silent corruption, or
-- > cross-thread crashes. Use pure Euphoria sequences, `std/channel.e`, or
-- > `std/syncmap.e` for cross-thread data sharing.

namespace eumem


--**
-- Thread-local (pseudo) RAM heap sequence.
--
-- Acquire slots with `malloc()` and release them with `free()` (or automatic
-- cleanup via `delete()` when `cleanup_p = 1`).
--
-- > [!WARNING]
-- > Do **not** share indices into `ram_space` across OS threads.
--
-- **See Also:**
-- `malloc()`, `free()`, `valid()`, `std/map.e`, `std/stack.e`, `std/syncmap.e`
export sequence ram_space = {}


procedure cleanup_ram_space( object rs )
	ram_space = {}
end procedure

integer ram_free_list = 0
integer free_rid

--**
-- Allocate a slot in the thread-local pseudo-RAM heap `ram_space`.
--
-- **Parameters:**
-- - `mem_struct_p` (`object`, default `1`): Initial sequence stored in the slot.
--   If an atom/integer, a sequence of that many zeros is allocated (default `1`
--   produces `{0}`).
-- - `cleanup_p` (`integer`, default `1`): Non-zero to attach `free()` via
--   `delete_routine()` so the slot is released automatically when the handle's
--   reference count drops to zero or when passed to `delete()`. Pass `0` to
--   manage the slot manually with `free()`.
--
-- **Returns:**
-- `atom` — Handle (index into `ram_space`). When `cleanup_p` is non-zero, store
-- the handle in an `atom` or `object` (never an `integer`), because attaching a
-- `delete_routine()` promotes the handle to a double-precision atom.
--
-- > [!WARNING]
-- > Handles belong exclusively to the calling OS thread's `ram_space`. Do not
-- > send them to other threads or store them in cross-thread channels.
--
-- **Example:**
-- ```euphoria
-- include std/eumem.e
--
-- atom my_spot = eumem:malloc({10, 20})
-- ram_space[my_spot] = {30, 40}
-- ```
--
-- **See Also:**
-- `free()`, `valid()`, `ram_space`, `delete_routine()`, `delete()`
export function malloc(object mem_struct_p = 1, integer cleanup_p = 1)
	integer temp_

	if atom(mem_struct_p) then
		mem_struct_p = repeat(0, mem_struct_p)
	end if
	if ram_free_list = 0 then
		ram_space = append(ram_space, mem_struct_p)
		if cleanup_p then
			return delete_routine( length(ram_space), free_rid )
		else
			return length(ram_space)
		end if
	end if
	
	temp_ = ram_free_list
	ram_free_list = ram_space[temp_]
	ram_space[temp_] = mem_struct_p

	if cleanup_p then
		return delete_routine( temp_, free_rid )
	else
		return temp_
	end if
end function

--**
-- Deallocate a slot in `ram_space` and return it to the thread-local free list.
--
-- **Parameters:**
-- - `mem_p` (`atom`): Handle to a previously acquired `ram_space` location.
--
-- > [!IMPORTANT]
-- > Call `free()` manually **only** for handles allocated with `cleanup_p = 0`.
-- > For handles created with `cleanup_p = 1`, use `delete()` instead (or let
-- > reference counting clean them up automatically).
--
-- **Example:**
-- ```euphoria
-- include std/eumem.e
--
-- atom my_spot = eumem:malloc(1, 0)
-- ram_space[my_spot] = {"hello"}
-- eumem:free(my_spot)
-- ```
--
-- **See Also:**
-- `malloc()`, `valid()`, `ram_space`, `delete()`
export procedure free(atom mem_p)
	if object( ram_space ) then
		if mem_p < 1 then return end if
		if mem_p > length(ram_space) then return end if

		ram_space[mem_p] = ram_free_list
		ram_free_list = floor(mem_p)
	end if
end procedure
free_rid = routine_id("free")

--**
-- Validate a pseudo-memory handle and optionally check its sequence length.
--
-- **Parameters:**
-- - `mem_p` (`object`): Handle to a previously acquired `ram_space` location.
-- - `mem_struct_p` (`object`, default `1`): If an integer `>= 0`, verifies that
--   `ram_space[mem_p]` is a sequence of that exact length. If a negative integer
--   or a sequence, skips the exact-length check.
--
-- **Returns:**
-- `integer` — `1` if `mem_p` is an in-bounds integer handle (and matches the
-- requested length check), or `0` otherwise.
--
-- > [!NOTE]
-- > This routine checks only that `mem_p` is an integer within `1..length(ram_space)`
-- > and (when `mem_struct_p` is a non-negative integer) that the stored value is a
-- > sequence of length `mem_struct_p`. It cannot detect whether a handle was freed
-- > and reused by another caller, nor does it validate handles from other threads.
--
-- **Example:**
-- ```euphoria
-- include std/eumem.e
--
-- atom my_spot = eumem:malloc(2, 0)
-- ram_space[my_spot] = {10, 20}
-- if eumem:valid(my_spot, 2) then
--     eumem:free(my_spot)
-- end if
-- ```
--
-- **See Also:**
-- `malloc()`, `free()`, `ram_space`
export function valid(object mem_p, object mem_struct_p = 1)
	if not integer(mem_p) then return 0 end if
	if mem_p < 1 then return 0 end if
	if mem_p > length(ram_space) then return 0 end if
	
	if sequence(mem_struct_p) then return 1 end if
	
	if atom(ram_space[mem_p]) then 
		if mem_struct_p >= 0 then
			return 0
		end if

		return 1
	end if

	if length(ram_space[mem_p]) != mem_struct_p then
		return 0
	end if

	return 1
end function
