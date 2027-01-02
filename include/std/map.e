--****
-- # Map (Hash Table)
--
-- Fast open-addressing hash table mapping arbitrary Euphoria keys to arbitrary values.
--
-- - **Namespace:** `map`
-- - **Include:** `include std/map.e`
-- - **Thread-Safety:** Isolated per thread (`eumem`-backed handle)
--
-- > [!WARNING]
-- > `map` handles are indices into the calling thread's private `eumem:ram_space`
-- > heap. **Never** pass or return a `std/map.e` handle across OS threads
-- > (`thread_create()`, `chan_send()`, `try_call()`). To share a map across OS
-- > threads, use `std/syncmap.e` (`namespace syncmap`), or serialize to a plain
-- > sequence with `pairs()` and rebuild via `new_from_kvpairs()`.
--
-- > [!IMPORTANT]
-- > Because `new()` attaches an automatic `delete_routine` via `eumem:malloc()`,
-- > variables storing a `map` must be declared as `map`, `atom`, or `object` —
-- > **not** `integer`. Resources are released automatically when the handle's
-- > reference count drops to zero or when passed to built-in `delete()`.
--
-- A **map** is an associative array (dictionary) where **values** (any Euphoria
-- object) are indexed by unique **keys** (any Euphoria object):
--
-- ```euphoria
-- include std/map.e
--
-- map custrec = new()
-- put(custrec, "Name", "Joe Blow")
-- put(custrec, "Address", "555 High Street")
-- put(custrec, "Phone", 555675632)
--
-- object data = get(custrec, "Phone") -- 555675632
-- ```
--
-- Maps grow and rehash dynamically as entries are added. (Legacy `threshold()`,
-- `type_of()`, and `optimize()` remain as compatibility stubs/wrappers; the
-- current implementation uses a single dynamically resized hash table without
-- a `LARGE_MAP` split.)

namespace map

include std/hash.e
include std/datetime.e
include std/error.e
include std/eumem.e
include std/get.e
include std/io.e
include std/math.e
include std/pretty.e
include std/primes.e
include std/search.e
include std/serialize.e
include std/sort.e
include std/stats.e as stats
include std/text.e
include std/types.e
include std/console.e
include euphoria/info.e

enum
	MAP_SIZE,
	MAP_SLOTS,
	MAP_MAX,
	$

enum
	SLOT_HASH,
	SLOT_KEY,
	SLOT_VALUE,
	$

constant type_is_map   = "Eu:StdMap"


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

enum type EMPTY_KEY
	EMPTY = -2,
	REMOVED,
	$
end type


constant
	EMPTY_SLOT   = { EMPTY, 0, 0 },
	REMOVED_SLOT = { REMOVED, 0, 0 },
	$

ifdef BITS32 then
	constant DEFAULT_HASH = HSIEH30
elsedef
	constant DEFAULT_HASH = HSIEH30
end ifdef

function hash( object x )
	return eu:hash( x, DEFAULT_HASH )
end function

--****
-- ### Types
--

--**
-- defines the datatype 'map'.
--
-- **Comments:**
-- Used when declaring a map variable.
--
-- **Example 1:**
-- ```euphoria
--   map SymbolTable = new() -- Create a new map to hold the symbol table.
-- ```
public type map( object m )
	if not atom( m ) then
		return 0
	end if
	if length( eumem:ram_space ) < m then
		return 0
	end if
	if m < 1 then
		return 0
	end if
	if length( eumem:ram_space[m] ) != MAP_MAX then
		return 0
	end if
	if not atom( eumem:ram_space[m][MAP_SIZE] ) then
		return 0
	end if
	if not sequence( eumem:ram_space[m][MAP_SLOTS] ) then
		return 0
	end if
	if not atom( eumem:ram_space[m][MAP_MAX] ) then
		return 0
	end if
	return 1
end type

constant
	DEFAULT_SIZE  = 8,
	$

function new_map_seq( integer size )
	integer slots = DEFAULT_SIZE * 2
	if size <= DEFAULT_SIZE then
		size = DEFAULT_SIZE
	else
		size = floor( size * 1.5 )
		while slots < size do
			-- TODO: check for overflow
			slots *= 2
		end while
	end if
	return { 0, repeat( EMPTY_SLOT, slots ), floor( size * 2/3 ) }
end function

--****
-- ### Routines
--

--**
-- calculates a Hashing value from the supplied data.
--
-- **Parameters:**
-- - `key_p`: The data for which you want a hash value calculated.
-- - `max_hash_p`: The returned value will be no larger than this value.
--
-- **Returns:**
--   An **integer**, the value of which depends only on the supplied data.
--
-- **Comments:**
--   This is used whenever you need a single number to represent the data you supply.
--   It can calculate the number based on all the data you give it, which can be
--   an atom or sequence of any value.
--
-- **Example 1:**
-- ```euphoria
--   integer h1
--   -- calculate a hash value and ensure it will be a value from 1 to 4097.
--   h1 = calc_hash( symbol_name, 4097 )
-- ```
--
public function calc_hash(object key_p, integer max_hash_p)
	integer ret_

    ret_ = eu:hash(key_p, stdhash:HSIEH30)
	return remainder(ret_, max_hash_p) + 1 -- 1-based

end function

--**
-- deprecated.
--
-- **Parameters:**
-- - `new_value_p`: unused
-- value.
--
-- **Returns:**
-- Zero..
--
public function threshold(integer new_value_p = 0)
	return 0
end function
	
--**
-- deprecated
--
-- **Parameters:**
-- - `m`: A map
--
-- **Returns:**
-- Zero.
--
public function type_of(map the_map_p)
	return 0
end function
	
--**
-- changes the width (that is the number of buckets) of a map.
--
-- **Parameters:**
-- - `m`: the map to resize
-- - `requested_size_p`: a lower limit for the new size.
--
-- **Comments:**
-- If `requested_size_p` is not greater than zero, a new width is automatically derived from the current one.
--
-- **See Also:**
-- 		`statistics`, `optimize`
public procedure rehash( map the_map_p, integer requested_size_p = 0 )
	eumem:ram_space[the_map_p] = rehash_seq( eumem:ram_space[the_map_p], requested_size_p )
end procedure


--**
-- creates a new map data structure.
--
-- **Parameters:**
-- - `initial_size_p`: An estimate of how many initial elements will be stored
--   in the map.
--
-- **Returns:**
-- 		An empty **map**.
--
-- **Comments:**
--   A new object of type map is created.  The resources allocated for the map will
--   be automatically cleaned up if the reference count of the returned value drops
--  to zero, or if passed in a call to `delete`.
--
-- **Example 1:**
-- ```euphoria
--   map m = new()  -- m is now an empty map
--   x = new()    -- the resources for the map previously stored in x are released automatically
--   delete( m )  -- the resources for the map are released
-- ```
public function new( integer initial_size_p = DEFAULT_SIZE )
	return eumem:malloc( new_map_seq( initial_size_p ) )
end function

function lookup( object key, integer hashval = hash( key ), sequence slots )
	integer mask = length( slots ) - 1
	integer index = and_bits( hashval, mask ) + 1
	ifdef BITS64 then
		integer index_hash = index
	elsedef
		atom index_hash = index
	end ifdef
	sequence slot

	integer perturb = hashval
	integer this_hash
	object this_key
	integer looks = 0
	integer removed_slot = 0
	while this_hash != hashval or not equal( this_key, key ) with entry do
		index_hash *= 4
		index_hash += index
		index_hash += perturb
		index_hash += 1
		index_hash = and_bits( 0xffff_ffff, index_hash )
		index = and_bits( mask, index_hash )
		index += 1
		perturb = floor( perturb / 32 )
	entry
		slot = slots[index]
		this_hash = slot[SLOT_HASH]
		if this_hash = EMPTY then
			return index
		elsif looks > length( slots ) then
			return removed_slot
		elsif this_hash = REMOVED then
			removed_slot = index
		end if
		this_key = slot[SLOT_KEY]
		looks += 1
	end while
	return index
end function


function rehash_seq( sequence old_map, integer size = 0 )
	integer old_size = old_map[MAP_SIZE]
	integer index

	if size = 0 then
		if old_size > 50_000 then
			size = old_size * 2
		else
			size = old_size * 4
		end if
	elsif size < old_size then
		size = old_size
		if size < DEFAULT_SIZE then
			size = DEFAULT_SIZE
		end if
	end if

	sequence new_map = new_map_seq( size )
	sequence slots = new_map[MAP_SLOTS]
	new_map[MAP_SLOTS] = 0
	new_map[MAP_SIZE] = old_map[MAP_SIZE]

	sequence old_slots = old_map[MAP_SLOTS]
	for i = 1 to length( old_slots ) do
		sequence old_slot = old_slots[i]
		integer old_hash = old_slot[SLOT_HASH]
		if old_hash != -1 then
			index = lookup( old_slot[SLOT_KEY], old_hash, slots )
			slots[index] = old_slot
		end if
	end for
	new_map[MAP_SLOTS] = slots
	return new_map
end function


--**
-- returns either the supplied map or a new map.
--
-- **Parameters:**
-- - `the_map_p`: An object, that could be an existing map
-- - `initial_size_p`: An estimate of how many initial elements will be stored
--   in a new map.
--
-- **Returns:**
-- A **map**,
-- 		If `m` is an existing map then it is returned otherwise this
--      returns a new empty **map**.
--
-- **Comments:**
--   This is used to return a new map if the supplied variable isn't already
--   a map.
--
-- **Example 1:**
-- ```euphoria
--   map m = new_extra( foo() ) -- If foo() returns a map it is used, otherwise
--                              --  a new map is created.
-- ```
--
public function new_extra(object the_map_p, integer initial_size_p = 8)
	if map(the_map_p) then
		return the_map_p
	else
		return new(initial_size_p)
	end if
end function

--**
-- compares two maps to test equality.
--
-- **Parameters:**
-- - `map_1_p`: A map
-- - `map_2_p`: A map
-- - `scope_p`: An integer that specifies what to compare.
--   - 'k' or 'K' to only compare keys.
--   - 'v' or 'V' to only compare values.
--   - 'd' or 'D' to compare both keys and values. This is the default.
--
-- **Returns:**
--   An **integer**,
-- - -1 if they are not equal.
-- - 0 if they are literally the same map.
-- - 1 if they contain the same keys and/or values.
--
-- **Example 1:**
-- ```euphoria
--   map map_1_p = foo()
--   map map_2_p = bar()
--   if compare(map_1_p, map_2_p, 'k') >= 0 then
--        ... -- two maps have the same keys
-- ```
--
public function compare(map map_1_p, map map_2_p, integer scope_p = 'd')
	sequence data_set_1_
	sequence data_set_2_

	if map_1_p = map_2_p then
		return 0
	end if
	
	switch scope_p do
		case 'v', 'V' then
			data_set_1_ = stdsort:sort(values(map_1_p))
			data_set_2_ = stdsort:sort(values(map_2_p))
			
		case 'k', 'K' then
			data_set_1_ = keys(map_1_p, 1)
			data_set_2_ = keys(map_2_p, 1)
			
		case else
			data_set_1_ = pairs(map_1_p, 1)
			data_set_2_ = pairs(map_2_p, 1)

	end switch
				
	if equal(data_set_1_, data_set_2_) then
		return 1
	end if
	
	return -1
	
end function

--**
-- checks whether map has a given key.
--
-- **Parameters:**
-- - `the_map_p`: the map to inspect
-- - `the_key_p`: an object to be looked up
--
-- **Returns:**
-- 		An **integer**, 0 if not present, 1 if present.
--
-- **Example 1:**
-- ```euphoria
--   map the_map_p
--   the_map_p = new()
--   put(the_map_p, "name", "John")
--   ? has(the_map_p, "name") -- 1
--   ? has(the_map_p, "age")  -- 0
-- ```
--
-- **See Also:**
--   `get`
--
public function has( map the_map_p, object key )
	integer hashval = hash( key )
	sequence slots = eumem:ram_space[the_map_p][MAP_SLOTS]
	integer index = lookup( key, hashval, slots )

	return hashval = slots[index][SLOT_HASH]
end function

--**
-- retrieves the value associated to a key in a map.
--
-- **Parameters:**
-- - `the_map_p`: the map to inspect
-- - `the_key_p`: an object, the the_key_p being looked tp
-- - `default_value_p`: an object, a default value returned if `the_key_p` not found.
--                         The default is 0.
--
-- **Returns:**
-- 		An **object**, the value that corresponds to `the_key_p` in `the_map_p`.
--      If `the_key_p` is not in `the_map_p`, `default_value_p` is returned instead.
--
-- **Example 1:**
-- ```euphoria
--   map ages
--   ages = new()
--   put(ages, "Andy", 12)
--   put(ages, "Budi", 13)
--
--   integer age
--   age = get(ages, "Budi", -1)
--   if age = -1 then
--       puts(1, "Age unknown")
--   else
--       printf(1, "The age is %d", age)
--   end if
-- ```
--
-- **See Also:**
--   `has`
--
public function get( map the_map_p, object key, object default = 0 )
	integer hashval = hash( key )
	sequence slots = eumem:ram_space[the_map_p][MAP_SLOTS]
	integer index = lookup( key, hashval, slots )
	sequence slot = slots[index]
	if hashval = slot[SLOT_HASH] then
		return slot[SLOT_VALUE]
	end if
	return default
end function

--**
-- Return the value located by traversing a sequence of nested maps.
--
-- **Parameters:**
-- - `the_map_p` (`map`): Root map to traverse.
-- - `the_keys_p` (`sequence`): Sequence of keys defining the path through nested maps.
-- - `default_value_p` (`object`, default `0`): Value returned if any intermediate
--   entry is missing/not a map, or if the final key is absent.
--
-- **Returns:**
-- `object` — Value at the nested key path, or `default_value_p`.
--
-- **See Also:**
-- `get()`, `nested_put()`, `has()`
public function nested_get( map the_map_p, sequence the_keys_p, object default_value_p = 0)
	for i = 1 to length( the_keys_p ) - 1 do
		object val_ = get( the_map_p, the_keys_p[1], 0 )

		if not map( val_ ) then
			-- not a map
			return default_value_p
		else
			the_map_p = val_
			the_keys_p = the_keys_p[2..$]
		end if
	end for

	return get( the_map_p, the_keys_p[1], default_value_p )
end function

--**
-- adds or updates an entry on a map.
--
-- **Parameters:**
-- - `the_map_p`: the map where an entry is being added or updated
-- - `the_key_p`: an object, the the_key_p to look up
-- - `the_value_p`: an object, the value to add, or to use for updating.
-- - `operation`: an integer, indicating what is to be done with `the_value_p`. Defaults to PUT.
-- - `trigger_p`: Deprecated. This parameter defaults to zero and is not used.
--
-- **Comments:**
-- - The operation parameter can be used to modify the existing value.  Valid operations are:
--
--   - `PUT` —  This is the default, and it replaces any value in there already
--   - `ADD` —  Equivalent to using the += operator
--   - `SUBTRACT` —  Equivalent to using the -= operator
--   - `MULTIPLY` —  Equivalent to using the *= operator
--   - `DIVIDE` — Equivalent to using the /= operator
--   - `APPEND` — Appends the value to the existing data
--   - `CONCAT` — Equivalent to using the &= operator
--   - `LEAVE` —  If it already exists, the current value is left unchanged
--               otherwise the new value is added to the map.
--
-- **Example 1:**
-- ```euphoria
--   map ages
--   ages = new()
--   put(ages, "Andy", 12)
--   put(ages, "Budi", 13)
--   put(ages, "Budi", 14)
--
--   -- ages now contains 2 entries: "Andy" => 12, "Budi" => 14
-- ```
--
-- **See Also:**
-- 		`remove`, `has`,  `nested_put`
--
public procedure put( map the_map_p, object key, object val, object op = PUT, object deprecated = 0 )
	integer hashval = hash( key )
	sequence the_map_seq = eumem:ram_space[the_map_p]
	eumem:ram_space[the_map_p] = 0
	sequence slots = the_map_seq[MAP_SLOTS]

	integer index = lookup( key, hashval, slots )
	integer old_hash = slots[index][SLOT_HASH]

	if old_hash < 0 then
		-- adding to the map, so check size
		if the_map_seq[MAP_SIZE] > the_map_seq[MAP_MAX] then
			slots = {}
			the_map_seq = rehash_seq( the_map_seq )
			slots = the_map_seq[MAP_SLOTS]
			index = lookup( key, hashval, slots )
			old_hash = slots[index][SLOT_HASH]
		end if
		the_map_seq[MAP_SIZE] += 1
	end if

	the_map_seq[MAP_SLOTS] = 0

	switch op do
		case PUT then
			slots[index] = { hashval, key, val }
		case ADD then
			if old_hash < 0 then
				slots[index] = { hashval, key, val }
			else
				slots[index] = { hashval, key, val + slots[index][SLOT_VALUE] }
			end if
		case SUBTRACT then
			if old_hash < 0 then
				slots[index] = { hashval, key, val }
			else
				slots[index] = { hashval, key, slots[index][SLOT_VALUE] - val }
			end if

		case MULTIPLY then
			if old_hash < 0 then
				error:crash("Inappropriate initial operation given to map.e:put()")
			else
				slots[index] = { hashval, key, val * slots[index][SLOT_VALUE] }
			end if

		case DIVIDE then
			if old_hash < 0 then
				error:crash("Inappropriate initial operation given to map.e:put()")
			else
				slots[index] = { hashval, key, slots[index][SLOT_VALUE] / val }
			end if

		case APPEND then
			if old_hash < 0 then
				slots[index] = { hashval, key, {val} }
			else
				slots[index] = { hashval, key, append( slots[index][SLOT_VALUE], val ) }
			end if

		case CONCAT then
			if old_hash < 0 then
				slots[index] = { hashval, key, val }
			else
				slots[index] = { hashval, key, slots[index][SLOT_VALUE] & val }
			end if

		case LEAVE then
			if old_hash < 0 then
				slots[index] = { hashval, key, val }
			end if
		case else
			error:crash("Unknown operation given to map.e:put()")
			
	end switch

	the_map_seq[MAP_SLOTS] = slots
	eumem:ram_space[the_map_p] = the_map_seq
end procedure


--**
-- adds or updates an entry on a map.
--
-- **Parameters:**
-- - `the_map_p`: the map where an entry is being added or updated
-- - `the_keys_p`: a sequence of keys for the nested maps
-- - `the_value_p`: an object, the value to add, or to use for updating.
-- - `operation_p`: an integer, indicating what is to be done with `value`. Defaults to PUT.
-- - `deprecated_trigger_p`: Deprecated. This parameter defaults to zero and is not used.
--
--
-- **Comments:**
-- Valid operations are:
--
-- - `PUT` —  This is the default, and it replaces any value in there already
-- - `ADD` —  Equivalent to using the += operator
-- - `SUBTRACT` —  Equivalent to using the -= operator
-- - `MULTIPLY` —  Equivalent to using the *= operator
-- - `DIVIDE` — Equivalent to using the /= operator
-- - `APPEND` — Appends the value to the existing data
-- - `CONCAT` — Equivalent to using the &= operator
--
-- - If existing entry with the same key is already in the map, the value of the entry is updated.
--
-- **Example 1:**
-- ```euphoria
-- map city_population
-- city_population = new()
-- nested_put(city_population, {"United States", "California", "Los Angeles"},
--     3819951 )
-- nested_put(city_population, {"Canada",        "Ontario",    "Toronto"},
--     2503281 )
-- ```
--
-- **See Also:**
--   `put`
--
public procedure nested_put( map the_map_p, sequence the_keys_p, object the_value_p,
			integer operation_p = PUT, object deprecated_trigger_p = 0)
	atom temp_map_

	if length( the_keys_p ) = 1 then
		put( the_map_p, the_keys_p[1], the_value_p, operation_p )
	else
		temp_map_ = new_extra( get( the_map_p, the_keys_p[1] ) )
		nested_put( temp_map_, the_keys_p[2..$], the_value_p, operation_p )
		put( the_map_p, the_keys_p[1], temp_map_, PUT )
	end if
end procedure

--**
-- removes an entry with given key from a map.
--
-- **Parameters:**
-- - `the_map_p`: the map to operate on
-- - `key`: an object, the key to remove.
--
-- **Comments:**
-- - If `key` is not on `the_map_p`, the `the_map_p` is returned unchanged.
-- - If you need to remove all entries, see `clear`
--
-- **Example 1:**
-- ```euphoria
--   map the_map_p
--   the_map_p = new()
--   put(the_map_p, "Amy", 66.9)
--   remove(the_map_p, "Amy")
--   -- the_map_p is now an empty map again
-- ```
--
-- **See Also:**
-- 		`clear`, `has`
public procedure remove( map the_map_p, object key )
	integer hashval = hash( key )
	sequence slots = eumem:ram_space[the_map_p][MAP_SLOTS]

	integer index = lookup( key, hashval, slots )
	if hashval = slots[index][SLOT_HASH] then
		slots = {}
		eumem:ram_space[the_map_p][MAP_SLOTS][index] = REMOVED_SLOT
		eumem:ram_space[the_map_p][MAP_SIZE] -= 1
	end if
end procedure

--**
-- removes all entries in a map.
--
-- **Parameters:**
-- - `the_map_p`: the map to operate on
--
-- **Comments:**
-- - This is much faster than removing each entry individually.
-- - If you need to remove just one entry, see `remove`
--
-- **Example 1:**
-- ```euphoria
--   map the_map_p
--   the_map_p = new()
--   put(the_map_p, "Amy", 66.9)
--   put(the_map_p, "Betty", 67.8)
--   put(the_map_p, "Claire", 64.1)
--   ...
--   clear(the_map_p)
--   -- the_map_p is now an empty map again
-- ```
--
-- **See Also:**
-- 		`remove`, `has`
--
public procedure clear( map the_map_p )
	eumem:ram_space[the_map_p][MAP_SLOTS] = repeat( EMPTY_SLOT, length( eumem:ram_space[the_map_p][MAP_SLOTS] ) )
	eumem:ram_space[the_map_p][MAP_SIZE]  = 0
end procedure

--**
-- returns the number of entries in a map.
--
-- **Parameters:**
--   `the_map_p` : the map being queried
--
-- **Returns:**
--   An **integer**, the number of entries it has.
--
-- **Comments:**
--   For an empty map, size will be zero
--
-- **Example 1:**
-- ```euphoria
--   map the_map_p
--   put(the_map_p, 1, "a")
--   put(the_map_p, 2, "b")
--   ? size(the_map_p) -- outputs 2
-- ```
--
-- **See Also:**
--   `statistics`
--
public function size( map the_map_p )
	return eumem:ram_space[the_map_p][MAP_SIZE]
end function

--****
-- ## Statistics Index Constants

public enum
	--** Slot array capacity (note: currently set to `length(slots)` rather than entry count).
	NUM_ENTRIES,
	--** Number of unique hash codes currently in use.
	NUM_IN_USE,
	--** Number of hash buckets (currently equal to `NUM_IN_USE`).
	NUM_BUCKETS,
	--** Size of largest bucket (`1` if non-empty, `0` if empty).
	LARGEST_BUCKET,
	--** Size of smallest bucket (`1` if non-empty, `0` if empty).
	SMALLEST_BUCKET,
	--** Average bucket size (`1` if non-empty, `0` if empty).
	AVERAGE_BUCKET,
	--** Standard deviation of bucket sizes (`0` in open-addressing implementation).
	STDEV_BUCKET

--**
-- retrieves characteristics of a map.
--
-- **Parameters:**
-- - `the_map_p`: the map being queried
--
-- **Returns:**
--   A  **sequence**, of 7 integers:
-- - `NUM_ENTRIES` — number of entries
-- - `NUM_IN_USE` — number of buckets in use
-- - `NUM_BUCKETS` — number of buckets
-- - `LARGEST_BUCKET` — size of largest bucket
-- - `SMALLEST_BUCKET` — size of smallest bucket
-- - `AVERAGE_BUCKET` — average size for a bucket
-- - `STDEV_BUCKET` — standard deviation for the bucket length series
--
-- **Example 1:**
-- ```euphoria
--   sequence s = statistics(mymap)
--   printf(1, "The average size of the buckets is %d", s[AVERAGE_BUCKET])
-- ```
--
public function statistics(map the_map_p)
	sequence statistic_set_
	sequence lengths_
	integer length_
	sequence temp_map_
	
	temp_map_ = eumem:ram_space[the_map_p]
	sequence slots = temp_map_[MAP_SLOTS]
	statistic_set_ = repeat( 0, STDEV_BUCKET )

	statistic_set_[NUM_ENTRIES] = length( slots )
	
	map hashes = new()
	
	for i = 1 to length( slots ) do
		sequence slot = slots[i]
		if slot[SLOT_HASH] != -1 then
			put( hashes, slot[SLOT_HASH], 1, ADD )
		end if
	end for
	sequence buckets = values( hashes )
	if length( buckets ) then
		statistic_set_[NUM_BUCKETS]     = length( buckets )
		statistic_set_[NUM_IN_USE]      = length( buckets )
		statistic_set_[SMALLEST_BUCKET] = 1
		statistic_set_[LARGEST_BUCKET]  = 1
		statistic_set_[STDEV_BUCKET]    = 0
		statistic_set_[AVERAGE_BUCKET]  = 1
	end if
	
	return statistic_set_
end function

--**
-- returns all keys in a map.
--
-- **Parameters:**
-- - `the_map_p`: the map being queried
-- - `sorted_result`: optional integer. 0 [default] means do not sort the
--                        output and 1 means to sort the output before returning.
--
-- **Returns:**
--   A **sequence** made of all the keys in the map.
--
-- **Comments:**
--   If `sorted_result` is not used, the order of the keys returned is not predicable.
--
-- **Example 1:**
-- ```euphoria
--   map the_map_p
--   the_map_p = new()
--   put(the_map_p, 10, "ten")
--   put(the_map_p, 20, "twenty")
--   put(the_map_p, 30, "thirty")
--   put(the_map_p, 40, "forty")
--
--   sequence keys
--   keys = keys(the_map_p) -- keys might be {20,40,10,30} or some other order
--   keys = keys(the_map_p, 1) -- keys will be {10,20,30,40}
-- ```
--
-- **See Also:**
--   `has`, `values`, `pairs`
--
public function keys( map the_map_p, integer sorted_result = 0 )
	sequence slots = eumem:ram_space[the_map_p][MAP_SLOTS]
	sequence keys = repeat( 0, eumem:ram_space[the_map_p][MAP_SIZE] )
	integer kx = 0
	for i = 1 to length( slots ) do
		if slots[i][SLOT_HASH] >= 0 then
			kx += 1
			keys[kx] = slots[i][SLOT_KEY]
			if kx = length( keys ) then
				exit
			end if
		end if
	end for
	if sorted_result then
		return stdsort:sort( keys )
	end if
	return keys
end function

--**
-- returns values, without their keys, from a map.
--
-- **Parameters:**
-- - `the_map`: the map being queried
-- - `keys`: optional, key list of values to return.
-- - `default_values`: optional default values for keys list
--
-- **Returns:**
--   A **sequence**, of all values stored in `the_map`.
--
-- **Comments:**
-- - The order of the values returned may not be the same as the putting order.
-- - Duplicate values are not removed.
-- - You use the `keys` parameter to return a specific set of values from
--     the map. They are returned in the same order as the `keys` parameter. If
--     no `default_values` is given and one is needed, 0 will be used.
-- - If `default_values` is an atom, it represents the default value for all
--     values in `keys`.
-- - If `default_values` is a sequence, and its length is less than `keys`,
--     then the last item in `default_values` is used for the rest of the `keys`.
--
-- **Example 1:**
-- ```euphoria
--   map the_map_p
--   the_map_p = new()
--   put(the_map_p, 10, "ten")
--   put(the_map_p, 20, "twenty")
--   put(the_map_p, 30, "thirty")
--   put(the_map_p, 40, "forty")
--
--   sequence values
--   values = values(the_map_p)
--   -- values might be {"twenty","forty","ten","thirty"}
--   -- or some other order
-- ```
--
-- **Example 2:**
-- ```euphoria
--   map the_map_p
--   the_map_p = new()
--   put(the_map_p, 10, "ten")
--   put(the_map_p, 20, "twenty")
--   put(the_map_p, 30, "thirty")
--   put(the_map_p, 40, "forty")
--
--   sequence values
--   values = values(the_map_p, { 10, 50, 30, 9000 })
--   -- values WILL be { "ten", 0, "thirty", 0 }
--   values = values(the_map_p, { 10, 50, 30, 9000 }, {-1,-2,-3,-4})
--   -- values WILL be { "ten", -2, "thirty", -4 }
-- ```
--
-- **See Also:**
--   `get`, `keys`, `pairs`
--
public function values( map the_map, object keys=0, object default_values=0 )
	if sequence(keys) then
		if atom(default_values) then
			default_values = repeat(default_values, length(keys))
		elsif length(default_values) < length(keys) then
			default_values &= repeat(default_values[$], length(keys) - length(default_values))
		end if

		for i = 1 to length(keys) do
			keys[i] = get(the_map, keys[i], default_values[i])
		end for

		return keys
	end if

	sequence slots = eumem:ram_space[the_map][MAP_SLOTS]
	sequence values = repeat( 0, eumem:ram_space[the_map][MAP_SIZE] )
	integer vx = 0
	for i = 1 to length( slots ) do
		if slots[i][SLOT_HASH] >= 0 then
			vx += 1
			values[vx] = slots[i][SLOT_VALUE]
			if vx = length( values ) then
				exit
			end if
		end if
	end for
	return values
end function

--**
--
-- returns all key:value pairs in a map.
--
-- **Parameters:**
-- - `the_map_p`: the map to get the data from
-- - `sorted_result`: optional integer. 0 [default] means do not sort the
--                         output and 1 means to sort the output before returning.
--
-- **Returns:**
--   A **sequence**, of all key:value pairs stored in `the_map_p`. Each pair is a
--   sub-sequence in the form `{key, value}`
--
-- **Comments:**
--   If `sorted_result` is not used, the order of the values returned is not predicable.
--
-- **Example 1:**
-- ```euphoria
-- map the_map_p
--
-- the_map_p = new()
-- put(the_map_p, 10, "ten")
-- put(the_map_p, 20, "twenty")
-- put(the_map_p, 30, "thirty")
-- put(the_map_p, 40, "forty")
--
-- sequence keyvals
-- keyvals = pairs(the_map_p)
-- -- might be {{20,"twenty"},{40,"forty"},{10,"ten"},{30,"thirty"}}
--
-- keyvals = pairs(the_map_p, 1)
-- -- will be {{10,"ten"},{20,"twenty"},{30,"thirty"},{40,"forty"}}
-- ```
--
-- **See Also:**
-- 		`get`, `keys`, `values`
--
public function pairs( map the_map, integer sorted_result = 0 )
	sequence slots = eumem:ram_space[the_map][MAP_SLOTS]
	sequence pairs = repeat( 0, eumem:ram_space[the_map][MAP_SIZE] )
	integer px = 0
	for i = 1 to length( slots ) do
		if slots[i][SLOT_HASH] >= 0 then
			px += 1
			pairs[px] = { slots[i][SLOT_KEY], slots[i][SLOT_VALUE] }
			if px = length( pairs ) then
				exit
			end if
		end if
	end for
	if sorted_result then
		return stdsort:sort( pairs )
	end if
	return pairs
end function

--**
-- rehashes a map to increase performance. This procedure is deprecated in
-- favor of `rehash`.
--
-- **Parameters:**
-- - `the_map_p`: the map being optimized
-- - `deprecated_max_p`: unused
-- - `deprecated_grow_p`: unused.
--
-- **Comments:**
--      This rehashes the map until either the maximum bucket size is less than
--      the desired maximum or the maximum bucket size is less than the largest
--      size statistically expected (mean + 3 standard deviations).
--
-- **See Also:**
-- 		`statistics`, `rehash`
--
public procedure optimize(map the_map_p, integer deprecated_max_p = 0, atom deprecated_grow_p = 0)
	rehash( the_map_p )
end procedure

--**
-- loads a map from a file.
--
-- **Parameters:**
-- - `file_name_p`: The file to load from. This file may have been created
--                          by the `save_map` function. This can either be a
--                          name of a file or an already opened file handle.
--
-- **Returns:**
-- 		Either a **map**, with all the entries found in `file_name_p`, or **-1**
--      if the file failed to open, or **-2** if the file is incorrectly formatted.
--
-- **Comments:**
-- If `file_name_p` is an already opened file handle, this routine will read
-- from that file and not close it. Otherwise, the named file will be opened and
-- closed by this routine.
--
-- The input file can be either one created by the `save_map` function or
-- a manually created or edited text file. See `save_map` for details about
-- the required layout of the text file.
--
--
-- **Example 1:**
-- ```euphoria
-- include std/map.e
-- include std/error.e
--
-- sequence saved_map = "options.txt"
-- object loaded = load_map(saved_map)
-- if equal(loaded, -1) then
--     crash("Map '%s' failed to open", saved_map)
-- end if
--
-- map app_options = loaded
-- if get(app_options, "verbose", 1) = 3 then
--     -- verbose mode enabled
-- end if
-- ```
--
-- **See Also:**
--   `new`, `save_map`
--
public function load_map(object input_file_name)
	integer file_handle
	object line_in
	object logical_line
	integer has_comment
	integer delim_pos
	object data_value
	object data_key
	sequence conv_res
	atom new_map
	sequence line_conts =   ",${"

	if sequence(input_file_name) then
		file_handle = open(input_file_name, "rb")
	else
		file_handle = input_file_name
	end if

	if file_handle = -1 then
		return -1
	end if

	new_map = new(DEFAULT_SIZE) -- Assume a small map initially.

	-- Look for a non-printable byte in the first 10 bytes. If none are found
	-- then this is a text-formated file otherwise it is a 'raw' saved file.

	for i = 1 to 10 do
		delim_pos = getc(file_handle)
		if delim_pos = -1 then
			exit
		end if

		if not t_print(delim_pos) then
	    	if not t_space(delim_pos) then
	    		exit
	    	end if
	    end if

	    delim_pos = -1
	end for

	if delim_pos = -1 then
	-- A text format file
		close(file_handle)
		file_handle = open(input_file_name, "r")

		while sequence(logical_line) with entry do
			logical_line = search:match_replace({-2}, logical_line, "\\#3D")
			logical_line = search:match_replace({-3}, logical_line, "\\#23")
			logical_line = search:match_replace({-4}, logical_line, "\\#24")
			logical_line = search:match_replace({-5}, logical_line, "\\#2C")
			logical_line = search:match_replace({-6}, logical_line, "\\-")
			delim_pos = find('=', logical_line)
			if delim_pos > 0 then
				data_key = text:trim(logical_line[1..delim_pos-1])
				if length(data_key) > 0 then
					data_key = search:match_replace("\\#2C", data_key, ",")
					data_key = search:match_replace("\\#24", data_key, "$")
					data_key = search:match_replace("\\#22", data_key, "\"")
					data_key = search:match_replace("\\#3D", data_key, "=")
					data_key = search:match_replace("\\#23", data_key, "#")
					data_key = search:match_replace("\\-", data_key, "-")
					if not t_alpha(data_key[1]) then
						conv_res = stdget:value(data_key,,stdget:GET_LONG_ANSWER)
						if conv_res[1] = stdget:GET_SUCCESS then
							if conv_res[3] = length(data_key) then
								data_key = conv_res[2]
							end if
						end if
					end if

					data_value = text:trim(logical_line[delim_pos+1..$])
					if data_value[1] = '\"' and data_value[$] = '\"' then
					    data_value = data_value[2..$-1]
					end if
					data_value = search:match_replace("\\#2C", data_value, ",")
					data_value = search:match_replace("\\#24", data_value, "$")
					data_value = search:match_replace("\\#22", data_value, "\"")
					data_value = search:match_replace("\\#3D", data_value, "=")
					data_value = search:match_replace("\\#23", data_value, "#")
					data_value = search:match_replace("\\-", data_value, "-")
					conv_res = stdget:value(data_value,,stdget:GET_LONG_ANSWER)
					if conv_res[1] = stdget:GET_SUCCESS then
						if conv_res[3] = length(data_value) then
							data_value = conv_res[2]
						end if
					end if

					put(new_map, data_key, data_value)
				end if
			end if
		entry
			logical_line = -1
			while sequence(line_in) with entry do

				if atom(logical_line) then
					logical_line = ""
				end if
				
				has_comment = match("--", line_in)

				if has_comment != 0 then
					line_in = text:trim(line_in[1..has_comment-1])
				else
					line_in = text:trim(line_in)
				end if

				logical_line &= line_in

				if length(line_in) then
					if not find(line_in[$], line_conts) then
						-- This line is not being continued.

						-- Remove any ",$" combinations.
						logical_line = search:match_replace(`",$"`, logical_line, "")
						logical_line = search:match_replace(`,$`, logical_line, "")
						exit
					end if
				end if
			entry
				line_in = gets(file_handle)
                integer in_quote = 0, last_in = -1, cur_in = -1
                if not equal(line_in, -1) then
                    for i = 1 to length(line_in) do
                        cur_in = line_in[i]
                        if cur_in = '"' then
                            in_quote = not in_quote
                        elsif in_quote then
                            if cur_in = '=' then
                                cur_in = -2 
                            elsif cur_in = '#' then
                                cur_in = -3 
                            elsif cur_in = '$' then
                                cur_in = -4
                            elsif cur_in = ',' then
                                cur_in = -5
                            elsif cur_in = '-' and last_in = '-' then
                                cur_in = -6
                                line_in[i-1] = -6
                            end if
                        end if
                        line_in[i] = cur_in
                        last_in = cur_in
                    end for
                end if
			end while
		end while
	else
		io:seek(file_handle, 0)
		line_in  = serialize:deserialize(file_handle)
		if atom(line_in) then
			-- failed to decode the file.
			return -2
		end if

		if length(line_in) > 1 then
			switch line_in[1] do
				case 1, 2 then
					-- Saved Map Format version 1 and 2
					data_key   = serialize:deserialize(file_handle)
					data_value =  serialize:deserialize(file_handle)

					for i = 1 to length(data_key) do
						put(new_map, data_key[i], data_value[i])
					end for
				case else
					return -2
			end switch
		else
			-- Bad file format
			return -2
		end if
	end if

	if sequence(input_file_name) then
		close(file_handle)
	end if

	optimize(new_map)

	return new_map
end function

--****
-- ## Serialization Mode Constants

public enum
	--** Human-readable `key = value` text format.
	SM_TEXT,
	--** Compact binary format written via `std/serialize.e`.
	SM_RAW

--**
-- saves a map to a file.
--
-- **Parameters:**
-- - `m`: a map.
-- - `file_name_p`: Either a sequence, the name of the file to save to,
--                         or an open file handle as returned by `open`().
-- - `type`: an integer. SM_TEXT for a human-readable format (default),
--                SM_RAW for a smaller and faster format, but not human-readable.
--
-- **Returns:**
-- 	An **integer**, the number of keys saved to the file, or -1 if the
--                    save failed.
--
-- **Comments:**
-- If `file_name_p` is an already opened file handle, this routine will write
-- to that file and not close it. Otherwise, the named file will be created and
-- closed by this routine.
--
-- The `SM_TEXT` type saves the map keys and values in a text format which can
-- be read and edited by a standard text editor. Each entry in the map is saved as
-- a KEY/VALUE pair in the form:
--
-- ```text
-- key = value
-- ```
--
-- Note that if the 'key' value is a normal string value, it can be enclosed in
-- double quotes. If it is not thus quoted, the first character of the key
-- determines its Euphoria value type. A dash or digit implies an atom, a left-brace
-- implies a sequence, an alphabetic character implies a text string that extends to the
-- next equal `'='` symbol, and anything else is ignored.
--
-- Note that if a line contains a double-dash, then all text from the double-dash
-- to the end of the line will be ignored. This is so you can optionally add
-- comments to the saved map. Also, any blank lines are ignored too.
--
-- All text after the `'='` symbol is assumed to be the map item's value data.
--
-- Because some map data can be rather long, it is possible to split the text into
-- multiple lines, which will be considered by `load_map()` as a single *logical*
-- line. If a line ends with a comma (`,`) or a dollar sign (`$`), then the next actual
-- line is appended to the end of it. After all these physical lines have been
-- joined into one logical line, all combinations of `",$"` and `,$` are removed.
--
-- For example:
-- ```text
-- one = {"first",
--        "second",
--        "third",
--        $
--       }
-- second = "A long text ",$
--        "line that has been",$
--        " split into three lines"
-- third = {"first",
--        "second",
--        "third"}
-- ```
-- is equivalent to:
-- ```text
-- one = {"first","second","third"}
-- second = "A long text line that has been split into three lines"
-- third = {"first","second","third"}
-- ```
--
-- The `SM_RAW` type saves the map in an efficient manner. It is generally smaller
-- than the text format and is faster to process, but it is not human readable and
-- standard text editors cannot be used to edit it. In this format, the file will
-- contain three serialized sequences:
-- - Header sequence: `{2, "YYYYMMDDHHMMSS", version_string}`
-- - Keys: a list of all the keys
-- - Values: a list of the corresponding values for the keys.
--
-- **Example 1:**
-- ```euphoria
-- include std/map.e
-- include std/error.e
--
-- map app_options = new()
-- if save_map(app_options, "options.txt") = -1 then
--     crash("Failed to save application options")
-- end if
--
-- if save_map(app_options, "options.dat", SM_RAW) = -1 then
--     crash("Failed to save application options")
-- end if
-- ```
--
-- **See Also:**
--   `load_map`
--
public function save_map(map the_map_, object file_name_p, integer type_ = SM_TEXT)
	integer file_handle_ = -2
	sequence keys_
	sequence values_
	
	if sequence(file_name_p) then
		if type_ = SM_TEXT then
			file_handle_ = open(file_name_p, "w")
		else
			file_handle_ = open(file_name_p, "wb")
		end if
	else
		file_handle_ = file_name_p
	end if
	
	if file_handle_ < 0 then
		return -1
	end if
	
	keys_ = keys(the_map_)
	values_ = values(the_map_)
	
	if type_ = SM_RAW then
		puts(file_handle_, serialize:serialize({
				2, -- saved map version
				datetime:format(now_gmt(), "%Y%m%d%H%M%S" ), -- date of this saved map
				info:version_string()} -- Euphoria version
			 	))	
		puts(file_handle_, serialize:serialize(keys_))
		puts(file_handle_, serialize:serialize(values_))
	else
		for i = 1 to length(keys_) do
			keys_[i] = pretty:pretty_sprint(keys_[i], {2,0,1,0,"%d","%.15g",32,127,1,0})
			keys_[i] = search:match_replace("#", keys_[i], "\\#23")
			keys_[i] = search:match_replace("\"", keys_[i], "\\#22")
			keys_[i] = search:match_replace("$", keys_[i], "\\#24")
			keys_[i] = search:match_replace(",", keys_[i], "\\#2C")
			keys_[i] = search:match_replace("=", keys_[i], "\\#3D")
			keys_[i] = search:match_replace("-", keys_[i], "\\-")
			values_[i] = pretty:pretty_sprint(values_[i], {2,0,1,0,"%d","%.15g",32,127,1,0})
			values_[i] = search:match_replace("#", values_[i], "\\#23")
			values_[i] = search:match_replace("\"", values_[i], "\\#22")
			values_[i] = search:match_replace("$", values_[i], "\\#24")
			values_[i] = search:match_replace(",", values_[i], "\\#2C")
			values_[i] = search:match_replace("=", values_[i], "\\#3D")
			values_[i] = search:match_replace("-", values_[i], "\\-")
				
			printf(file_handle_, "%s = %s\n", {keys_[i], values_[i]})
		end for
	end if
	
	if sequence(file_name_p) then
		close(file_handle_)
	end if
	
	return length(keys_)
end function

--**
-- duplicates a map.
--
-- **Parameters:**
-- - `source_map`: map to copy from
-- - `dest_map`: optional, map to copy to
-- - `put_operation`: optional, operation to use when `dest_map` is used.
--                         The default is PUT.
--
-- **Returns:**
--   If `dest_map`  was not provided, an exact duplicate of `source_map` otherwise
--   `dest_map`, which does not have to be empty, is returned with the
--   new values copied from `source_map`, according to the `put_operation` value.
--
-- **Example 1:**
-- ```euphoria
--   map m1 = new()
--   put(m1, 1, "one")
--   put(m1, 2, "two")
--
--   map m2 = copy(m1)
--   printf(1, "%s, %s\n", { get(m2, 1), get(m2, 2) })
--   -- one, two
--
--   put(m1, 1, "one hundred")
--   printf(1, "%s, %s\n", { get(m1, 1), get(m1, 2) })
--   -- one hundred, two
--
--   printf(1, "%s, %s\n", { get(m2, 1), get(m2, 2) })
--   -- one, two
-- ```
--
-- **Example 2:**
-- ```euphoria
--   map m1 = new()
--   map m2 = new()
--
--   put(m1, 1, "one")
--   put(m1, 2, "two")
--   put(m2, 3, "three")
--
--   copy(m1, m2)
--
--   ? keys(m2)
--   -- { 1, 2, 3 }
-- ```
--
-- **Example 3:**
-- ```euphoria
--   map m1 = new()
--   map m2 = new()
--
--   put(m1, "XY", 1)
--   put(m1, "AB", 2)
--   put(m2, "XY", 3)
--
--   pairs(m1) --> { {"AB", 2}, {"XY", 1} }
--   pairs(m2) --> { {"XY", 3} }
--
--   -- Add same keys' values.
--   copy(m1, m2, ADD)
--
--   pairs(m2) --> { {"AB", 2}, {"XY", 4} }
-- ```
--
-- **See Also:**
--   `put`
--
public function copy(map source_map, object dest_map=0, integer put_operation = PUT)
	if map(dest_map) then
		-- Copies the contents of one map to another map.
		sequence kv = pairs( source_map )
		for i = 1 to length( kv ) do
			put( dest_map, kv[i][1], kv[i][2], put_operation )
		end for
		return dest_map
	else
		atom temp_map = eumem:malloc()

	 	eumem:ram_space[temp_map] = eumem:ram_space[source_map]

		return temp_map
	end if
end function

--**
-- converts a set of key:value pairs to a map.
--
-- **Parameters:**
-- - `kv_pairs`: A seqeuence containing any number of subsequences that
--                   have the format {KEY, VALUE}. These are loaded into a
--                   new map which is then returned by this function.
--
-- **Returns:**
--   A **map**, containing the data from `kv_pairs`
--
-- **Example 1:**
-- ```euphoria
-- map m1 = new_from_kvpairs( {
--     { "application", "Euphoria" },
--     { "version", "4.0" },
--     { "genre", "programming language" },
--     { "crc", 0x4F71AE10 }
-- })
--
-- v = map:get(m1, "application") --> "Euphoria"
-- ```
--
public function new_from_kvpairs(sequence kv_pairs)
	object new_map
	
	new_map = new( floor(7 * length(kv_pairs) / 2) )
	for i = 1 to length(kv_pairs) do
		if length(kv_pairs[i]) = 2 then
			put(new_map, kv_pairs[i][1], kv_pairs[i][2])
		end if
	end for
	
	return new_map	
end function

--**
-- converts a set of key:value pairs contained in a string to a map.
--
-- **Parameters:**
-- - `kv_string`: A string containing any number of lines that
--                   have the format KEY=VALUE. These are loaded into a
--                   new map which is then returned by this function.
--
-- **Returns:**
--   A **map**, containing the data from `kv_string`
--
-- **Comments:**
-- This function actually calls `keyvalues` to convert the string to
-- key-value pairs, which are then used to create the map.
--
-- **Example 1:**
-- Given that a file called `"xyz.config"` contains the lines:
-- ```text
-- application = Euphoria,
-- version     = 1.0,
-- genre       = "programming language",
-- crc         = 4F71AE10
-- ```
--
-- ```euphoria
-- map m1 = new_from_string( read_file("xyz.config", TEXT_MODE))
--
-- printf(1, "%s\n", {map:get(m1, "application")}) --> "Euphoria"
-- printf(1, "%s\n", {map:get(m1, "genre")})       --> "programming language"
-- printf(1, "%s\n", {map:get(m1, "version")})     --> "4.0"
-- printf(1, "%s\n", {map:get(m1, "crc")})         --> "4F71AE10"
-- ```
--
public function new_from_string(sequence kv_string)
	return new_from_kvpairs( text:keyvalues (kv_string) )
end function

--**
-- calls a user-defined routine for each of the items in a map.
--
-- **Parameters:**
-- - `source_map`: The map containing the data to process
-- - `user_rid`: The routine_id of a user defined processing function
-- - `user_data`: An object. Optional. This is passed, unchanged to each call
--                    of the user defined routine. By default, zero (0) is used.
-- - `in_sorted_order`: An integer. Optional. If non-zero the items in the
--                    map are processed in ascending key sequence otherwise
--                    the order is undefined. By default they are not sorted.
-- - `signal_boundary`: A integer; 0 (the default) means that the user
--                    routine is not called if the map is empty and when the
--                    last item is passed to the user routine, the Progress Code
--                    is not negative.
--
-- **Returns:**
-- An integer: 0 means that all the items were processed, and anything else is whatever
-- was returned by the user routine to abort the `for_each` process.
--
-- **Comments:**
-- - The user-defined routine is a function that must accept four parameters:
--   1. `object`: item key
--   2. `object`: item value
--   3. `object`: `user_data` value (passed through unchanged by `for_each()`)
--   4. `integer`: progress code:
--      - `abs(progress_code)` is the 1-based ordinal call number.
--      - If negative, it is the last call to the routine.
--      - If zero, the map is empty (only sent when `signal_boundary != 0`).
--      - When `signal_boundary = 0`, the progress code is always `>= 1`.
-- - The user routine must return 0 to get the next map item. Anything else will
-- cause `for_each` to stop running, and is returned to whatever called
-- `for_each`.
-- - Note that any changes that the user routine makes to the map do not affect the
-- order or number of times the routine is called. `for_each` takes a copy of the
-- map keys and data before the first call to the user routine and uses the copied
-- data to call the user routine.
--
-- **Example 1:**
-- ```euphoria
-- include std/map.e
-- include std/math.e
-- include std/io.e
--
-- function Process_A(object k, object v, object d, integer pc)
--     writefln("[] = []", {k, v})
--     return 0
-- end function
--
-- function Process_B(object k, object v, object d, integer pc)
--     if pc = 0 then
--       writefln("The map is empty")
--     else
--       integer c
--       c = abs(pc)
--       if c = 1 then
--           writefln("---[]---", {d}) -- Write the report title.
--       end if
--       writefln("[]: [:15] = []", {c, k, v})
--       if pc < 0 then
--           writefln(repeat('-', length(d) + 6), {}) -- Write the report end.
--       end if
--     end if
--     return 0
-- end function
--
-- map m1 = new()
-- map:put(m1, "application", "Euphoria")
-- map:put(m1, "version", "4.0")
-- map:put(m1, "genre", "programming language")
-- map:put(m1, "crc", "4F71AE10")
--
-- -- Unsorted
-- map:for_each(m1, routine_id("Process_A"))
-- -- Sorted
-- map:for_each(m1, routine_id("Process_B"), "List of Items", 1)
-- ```
--
-- The output from the first call could be:
-- ```text
-- application = Euphoria
-- version = 4.0
-- genre = programming language
-- crc = 4F71AE10
-- ```
--
-- The output from the second call should be:
-- ```text
-- ---List of Items---
-- 1: application     = Euphoria
-- 2: crc             = 4F71AE10
-- 3: genre           = programming language
-- 4: version         = 4.0
-- -------------------
-- ```
--
-- **See Also:**
-- `pairs()`, `keys()`, `values()`
public function for_each(map source_map, integer user_rid, object user_data = 0, 
			integer in_sorted_order = 0, integer signal_boundary = 0)
	sequence lKV
	object lRes
	integer progress_code
	
	lKV = pairs(source_map, in_sorted_order)	
	if length(lKV) = 0 and signal_boundary != 0 then
		return call_func(user_rid, {0,0,user_data,0} )
	end if
	
	for i = 1 to length(lKV) do
		if i = length(lKV) and signal_boundary then
			progress_code = -i
		else
			progress_code = i
		end if
	
		lRes = call_func(user_rid, {lKV[i][1], lKV[i][2], user_data, progress_code})
		if not equal(lRes, 0) then
			return lRes
		end if
	end for
	
	return 0
end function
