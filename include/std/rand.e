--****
-- # Random Numbers
--
-- Pseudo-random number generation, seeding, probabilities, dice rolls, and sampling.
--
-- - **Namespace:** `random`
-- - **Include:** `include std/rand.e`
-- - **Thread-Safety:** Isolated per thread (PRNG seed state is `_Thread_local`)
--
-- > [!WARNING]
-- > Euphoria's built-in PRNG state is **per-thread (`_Thread_local`)** and is
-- > **not cryptographically secure**. Calling `set_rand()` in one OS thread only
-- > affects that thread. Never use `rand()`, `rnd()`, or `sample()` for passwords,
-- > tokens, session IDs, or cryptographic keys — use `eu-crypto` or OS CSPRNG APIs instead.

namespace random

include std/types.e

--****
-- ## Routines

--**
-- Return a pseudo-random integer in the inclusive range `1 .. maximum`.
--
-- **Parameters:**
-- - `maximum` (`object`): Upper bound atom (or sequence of upper bounds).
--   Minimum value is `1`; maximum returnable value is `#FFFFFFFF` (`4_294_967_295`).
--
-- **Returns:**
-- `object` — Atom (or sequence matching `maximum`'s shape) in `1 .. maximum`.
--
-- **Comments:**
-- - Call `set_rand()` first when reproducible sequences are needed (e.g. tests or simulations).
--
-- > [!WARNING]
-- > `rand()` uses a per-thread, non-cryptographic PRNG. Do not use it for security-sensitive values.
--
-- **Example:**
-- ```euphoria
-- include std/rand.e
--
-- sequence s = rand({10, 20, 30})
-- -- s might be: {5, 17, 23}
-- ```
--
-- **See Also:**
-- `set_rand()`, `get_rand()`, `rand_range()`, `rnd()`, `math:ceil()`
-- <built-in> function rand(object maximum)

--**
-- returns a random integer from a specified inclusive integer range.
--
-- **Parameters:**
-- - `lo`: an atom, the lower bound of the range
-- - `hi`: an atom, the upper bound of the range.
--
-- **Returns:**
-- 		An **atom**, randomly drawn between `lo` and `hi` inclusive.
--
-- **Comments:**
--   This function may be applied to an atom or to all elements of a sequence.
-- 	 In order to get reproducible results from this function, you should
--   call `set_rand` with a reproducible value prior.
--
-- **Example 1:**
-- ```euphoria
-- s = rand_range(18, 24)
-- -- s could be any of: 18, 19, 20, 21, 22, 23 or 24
-- ```
--
-- **See Also:**
-- 	`rand`, `set_rand`, `rnd`
public function rand_range(atom lo, atom hi)

	if lo > hi then
		atom temp = hi
		hi = lo
		lo = temp
	end if

	if not t_integer32( lo ) or not t_integer32( hi ) then
   		hi = rnd() * (hi - lo)
   	else
		lo -= 1
   		hi = rand(hi - lo)
   	end if
   	
   	return lo + hi
end function

constant M_SET_RAND = 35,
         M_GET_RAND = 98

--**
-- returns a random floating point number in the range 0 to 1.
--
-- **Parameters:**
-- 		None.
--
-- **Returns:**
-- 		An **atom**, randomly drawn between 0.0 and 1.0 inclusive.
--
-- **Comments:**
-- 	 In order to get reproducible results from this function, you should
-- call `set_rand` with a reproducible value prior to calling this.
--
-- **Example 1:**
-- ```euphoria
-- set_rand(1001)
-- s = rnd()
--   -- s is 0.6277338201
-- ```
--
-- **See Also:**
-- 	`rand`, `set_rand`, `rand_range`
public function rnd()
	atom a,b,r

	 a = rand(#FFFFFFFF)
	 if a = 1 then return 0 end if
	 b = rand(#FFFFFFFF)
	 if b = 1 then return 0 end if

	 if a > b then
	 	r = b / a
	 else
	 	r = a / b
	 end if
	 
	 return r
end function

--**
-- Return a random floating-point number in the half-open interval `[0.0, 1.0)`.
--
-- **Returns:**
-- `atom` — Random value `>= 0.0` and strictly `< 1.0`.
--
-- **Comments:**
-- - Call `set_rand()` beforehand for reproducible results.
--
-- **Example:**
-- ```euphoria
-- include std/rand.e
--
-- set_rand(1001)
-- atom s = rnd_1()
-- ```
--
-- **See Also:**
-- `rand()`, `rnd()`, `set_rand()`, `rand_range()`
public function rnd_1()
	atom r
	
	while r >= 1.0 with entry do
	entry
		r = rnd()
	end while	 
	return r
end function

--**
-- resets the random number generator.
--
-- **Parameters:**
-- - `seed`: an object. The generator uses this initialize itself for the next
--                    random number generated. This can be a single integer or atom,
--                    or a sequence of two integers, or an empty sequence or any
--                    other sort of sequence.
--
-- **Comments:**
-- - Starting from a `seed`, the values returned by `rand` are
-- reproducible. This is useful for demos and stress tests based on random
-- data. Normally the numbers returned by the `rand` function are totally
-- unpredictable, and will be different each time you run your program.
-- Sometimes however you may wish to repeat the same series of numbers,
-- perhaps because you are trying to debug your program, or maybe you want
-- the ability to generate the same output (for example random picture) for your
-- user upon request.
-- - Internally there are actually two seed values.
--   - When `set_rand` is called with a single integer or atom, the two
--   internal seeds are derived from the parameter.
--   - When `set_rand` is called with a sequence of exactly two integers or atoms
--    the internal seeds are set to the parameter values.
--   - When `set_rand` is called with an empty sequence, the internal seeds are
--   set to random values and are unpredictable. This is how to reset the generator.
--   - When `set_rand` is called with any other sequence, the internal seeds are
-- set based on the length of the sequence and the hashed value of the sequence.
-- - Aside from an empty `seed` parameter, this sets the generator to a known state
-- and the random numbers generated after come in a predicable order, though they still
-- appear to be random.
--
-- **Example 1:**
-- ```euphoria
--  sequence s, t
-- s = repeat(0, 3)
-- t = s
--
-- set_rand(12345)
-- s[1] = rand(10)
-- s[2] = rand(100)
-- s[3] = rand(1000)
--
-- set_rand(12345)  -- same value for set_rand()
-- t[1] = rand(10)  -- same arguments to rand() as before
-- t[2] = rand(100)
-- t[3] = rand(1000)
-- -- at this point s and t will be identical
-- set_rand("") -- Reset the generator to an unknown seed.
-- t[1] = rand(10)  -- Could be anything now, no way to predict it.
-- ```
--
-- **See Also:**
-- 		`rand`
public procedure set_rand(object seed)
-- A given value of seed will cause the same series of
-- random numbers to be generated from the rand() function
	machine_proc(M_SET_RAND, seed)
end procedure

--**
-- Retrieve the calling thread's current PRNG internal seeds.
--
-- **Returns:**
-- `sequence` — Two-element sequence containing the calling thread's internal seed values.
--
-- **Comments:**
-- Save the seeds before calling code that may alter the generator, then restore
-- them with `set_rand()`.
--
-- **Example:**
-- ```euphoria
-- include std/rand.e
--
-- sequence seeds = get_rand()
-- some_func()     -- may reseed or advance the thread-local PRNG
-- set_rand(seeds) -- restore previous state
-- ```
--
-- **See Also:**
-- `set_rand()`, `rand()`
public function get_rand()
-- Get the generator's current seed values.
	return machine_func(M_GET_RAND, {})
end function

--**
-- simulates the probability of a desired outcome.
--
-- **Parameters:**
-- - `my_limit`: an atom. The desired chance of something happening.
-- - `top_limit`: an atom. The maximum chance of something happening. The
--                   default is 100.
--
-- **Returns:**
--    an integer. 1 if the desired chance happened otherwise 0.
--
-- **Comments:**
-- This simulates the chance of something happening. For example, if you
-- wnat something to happen with a probablity of 25 times out of 100 times then you code `chance(25)`
-- and if you want something to (most likely) occur 345 times out of 999 times, you code
-- `chance(345, 999)`.
--
-- **Example 1:**
-- ```euphoria
--  -- 65% of the days are sunny, so ...
--  if chance(65) then
--      puts(1, "Today will be a sunny day")
--  elsif chance(40) then
--      -- And 40% of non-sunny days it will rain.
--      puts(1, "It will rain today")
--  else
--      puts(1, "Today will be a overcast day")
--  end if
-- ```
--
-- **See Also:**
-- 		`rnd`, `roll`
public function chance(atom my_limit, atom top_limit = 100)
	return (rnd_1() * top_limit) <= my_limit
end function


--**
-- simulates the probability of a dice throw.
--
-- **Parameters:**
-- - `desired`: an object. One or more desired outcomes.
-- - `sides`: an integer. The number of sides on the dice. Default is 6.
--
-- **Returns:**
--    an integer. 0 if none of the desired outcomes occured, otherwise
--    the face number that was rolled.
--
-- **Comments:**
-- The minimum number of sides is two and there is no maximum.
--
-- **Example 1:**
-- ```euphoria
-- res = roll(1, 2)
--       --> Simulate a coin toss.
-- res = roll({1,6})
--       --> Try for a 1 or a 6 from a standard die toss.
-- res = roll({1,2,3,4}, 20)
--       --> Looking for any number under 5 from a 20-sided die.
-- ```
--
-- **See Also:**
-- 		`rnd`, `chance`
public function roll(object desired, integer sides = 6)
	integer rolled
	
	if sides < 2 then
		return 0
	end if
	if atom(desired) then
		desired = {desired}
	end if
	
	rolled =  rand(sides)
	if find(rolled, desired) then
		return rolled
	else
		return 0
	end if
end function

--**
-- Select a set of random samples from `population`.
--
-- **Parameters:**
-- - `population` (`sequence`): Items to sample from.
-- - `sample_size` (`integer`): Number of samples to select.
-- - `sampling_method` (`integer`, default `0`):
--   - `< 0`: **With replacement** — selected items may be drawn more than once.
--   - `= 0`: **Without replacement** — returns a single sequence of chosen items.
--   - `> 0`: **Without replacement** — returns `{chosen, remaining}` (unchosen items
--     keep their original order).
--
-- **Returns:**
-- `sequence` — Chosen sample sequence when `sampling_method <= 0`, or
-- `{samples, remainder_population}` when `sampling_method > 0`.
--
-- **Comments:**
-- - If `sample_size < 1`, returns `{}` (or `{{}, population}` when `sampling_method > 0`).
-- - Without replacement, if `sample_size >= length(population)`, the entire
--   population is returned in shuffled order.
-- - With replacement, `sample_size` may exceed `length(population)`.
--
-- **Example:**
-- ```euphoria
-- include std/rand.e
--
-- set_rand("example")
-- -- Without replacement
-- printf(1, "%s\n", { sample("abcdefghijklmnopqrstuvwxyz", 5) })
-- -- With replacement
-- printf(1, "%s\n", { sample("abcdefghijklmnopqrstuvwxyz", 5, -1) })
-- -- Return both drawn cards and remaining deck
-- sequence res = sample("ABCDEF", 2, 1)
-- -- res[1] has 2 chosen items, res[2] has the 4 remaining items
-- ```
--
-- **See Also:**
-- `rand()`, `set_rand()`, `sequence:shuffle()`
public function sample(sequence population, integer sample_size, integer sampling_method = 0)
	sequence lResult
	integer lIdx
	integer lChoice
	
	if sample_size < 1 then
		-- An empty sample requested.
		if sampling_method > 0 then
			return {{}, population}	
		else
			return {}
		end if
	end if
	
	if sampling_method >= 0 and sample_size >= length(population) then
		-- Adjust maximum sample size for WOR method.
		sample_size = length(population)
	end if
	
	lResult = repeat(0, sample_size)
	lIdx = 0
	while lIdx < sample_size do
		lChoice = rand(length(population))
		lIdx += 1
		lResult[lIdx] = population[lChoice]
		
		if sampling_method >= 0 then
			-- WOR method so remove the item from the population
			population = remove(population, lChoice)
		end if
	end while

	if sampling_method > 0 then
		return {lResult, population}	
	else
		return lResult
	end if
end function
