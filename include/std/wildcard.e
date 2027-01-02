--****
-- # Wildcard Matching
--
-- Simple glob-style string pattern matching using `*` and `?` wildcards.
--
-- - **Namespace:** `wildcard`
-- - **Include:** `include std/wildcard.e`
-- - **Thread-Safety:** Thread-safe (pure stateless string matching)

namespace wildcard

ifdef not UNIX then
	include std/text.e
end ifdef

--****
-- ## Routines

function qmatch(sequence p, sequence s)
-- find pattern p in string s
-- p may have '?' wild cards (but not '*')
	integer k
	
	if not find('?', p) then
		return match(p, s) -- fast
	end if
	-- must allow for '?' wildcard
	for i = 1 to length(s) - length(p) + 1 do
		k = i
		for j = 1 to length(p) do
			if p[j] != s[k] and p[j] != '?' then
				k = 0
				exit
			end if
			k += 1
		end for
		if k != 0 then
			return i
		end if
	end for
	return 0
end function

constant END_MARKER = -1

--**
-- Determine whether a string matches a pattern containing `*` and `?` wildcards.
--
-- The `*` wildcard matches zero or more characters, and `?` matches any single character.
-- There is no escape syntax to match literal `*` or `?` characters.
--
-- **Parameters:**
-- - `pattern` (`sequence`): Pattern string to match against.
-- - `string` (`sequence`): Input string to test.
--
-- **Returns:**
-- `integer` — `1` (true) if `string` matches `pattern`, otherwise `0` (false).
--
-- > [!WARNING]
-- > Character comparisons in `is_match()` are **always case-sensitive** on both
-- > Linux and Windows — unlike native Windows filesystem globs. To perform
-- > case-insensitive matching (for example, matching `*.EXE` against `app.exe`),
-- > normalize both arguments with `lower()` or `upper()` from `std/text.e` first.
--
-- > [!TIP]
-- > To detect a pattern anywhere inside `string`, wrap it with `*`:
-- > `is_match("*" & pattern & "*", string)`. For literal escaping, character
-- > classes, alternation, or capture groups, use `std/regex.e` instead.
--
-- **Examples:**
-- ```euphoria
-- include std/wildcard.e
-- include std/text.e
--
-- integer m1 = is_match("A?B*", "AQBXXYY")           -- 1 (true)
-- integer m2 = is_match("*xyz*", "AAAbbbxyz")        -- 1 (true)
-- integer m3 = is_match("A*B*C", "a111b222c")        -- 0 (case mismatch)
-- integer m4 = is_match(lower("*.TXT"), lower("Note.txt")) -- 1 (true)
-- ```
--
-- **See Also:**
-- `lower()`, `upper()`, `std/text.e`, `std/regex.e`, `match()`, `find()`
public function is_match(sequence pattern, sequence string)
	integer p, f, t 
	sequence match_string
	
	pattern = pattern & END_MARKER
	string = string & END_MARKER
	p = 1
	f = 1
	while f <= length(string) do
		if not find(pattern[p], {string[f], '?'}) then
			if pattern[p] = '*' then
				while pattern[p] = '*' do
					p += 1
				end while
				if pattern[p] = END_MARKER then
					return 1
				end if
				match_string = ""
				while pattern[p] != '*' do
					match_string = match_string & pattern[p]
					if pattern[p] = END_MARKER then
						exit
					end if
					p += 1
				end while
				if pattern[p] = '*' then
					p -= 1
				end if
				t = qmatch(match_string, string[f..$])
				if t = 0 then
					return 0
				else
					f += t + length(match_string) - 2
				end if
			else
				return 0
			end if
		end if
		p += 1
		f += 1
		if p > length(pattern) then
			return f > length(string) 
		end if
	end while
	return 0
end function
