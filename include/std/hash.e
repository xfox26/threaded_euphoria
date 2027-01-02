--****
-- # Hashing Algorithms
--
-- Fast, non-cryptographic hash functions built into the Euphoria MT runtime
-- for hash tables, checksums, and object fingerprinting.
--
-- - **Namespace:** `stdhash`
-- - **Include:** `include std/hash.e`
-- - **Thread-Safety:** Thread-safe (pure stateless built-in)
--
-- > [!WARNING]
-- > None of the algorithms in `std/hash.e` are cryptographically secure. Do **not**
-- > use them for passwords, signatures, tokens, or integrity verification against
-- > untrusted input. `MD5` and `SHA256` are unimplemented runtime stubs that always
-- > return `0`. For cryptographic hashing (e.g. SHA-256, HMAC), use `eu-crypto` from
-- > the Euphoria MT Bundle.

namespace stdhash

--****
-- ## Type Constants

public enum
	--** Hsieh SuperFastHash truncated to a 30-bit Euphoria `integer`. Fast with good dispersion.
	HSIEH30 = -6,
	--** Hsieh SuperFastHash returning a 32-bit unsigned `atom`. Fast with very good dispersion.
	HSIEH32,
	--** Adler-32 checksum. Very fast; reasonable dispersion, especially for short strings.
	ADLER32,
	--** Fletcher-32 checksum. Very fast with good dispersion.
	FLETCHER32,
	--** Reserved constant (unimplemented runtime stub; always returns `0`).
	MD5,
	--** Reserved constant (unimplemented runtime stub; always returns `0`).
	SHA256

--****
-- ## Routines

--**
-- Calculate a non-cryptographic hash value for `source` using algorithm `algo`.
--
-- **Parameters:**
-- - `source` (`object`): Any Euphoria object (atom or arbitrarily nested sequence).
-- - `algo` (`atom`): Algorithm selector:
--   - `HSIEH30`: Hsieh hash truncated to a 30-bit Euphoria `integer`. Fast and good dispersion.
--   - `HSIEH32`: Hsieh hash returning a 32-bit `atom`. Fast and very good dispersion.
--   - `ADLER32`: Adler-32 checksum. Very fast, especially on small strings.
--   - `FLETCHER32`: Fletcher-32 checksum. Very fast with good dispersion.
--   - `MD5`: **Unimplemented stub** — currently returns `0`.
--   - `SHA256`: **Unimplemented stub** — currently returns `0`.
--   - Any value `>= 0` or any non-integer `< 0`: cyclic polynomial variant
--     `hash = hash * algo + c`. Fast with good to excellent dispersion depending
--     on `algo` (decimals give better dispersion, slightly slower).
--     For `0 <= algo < 1`, the runtime uses `(algo + 69096)`.
--
-- **Returns:**
-- `atom` — 32-bit unsigned hash value for most algorithms, or a 30-bit signed
-- `integer` for `HSIEH30`. (`MD5` and `SHA256` currently return `0`.)
--
-- > [!WARNING]
-- > Do **not** use `hash()` for security-sensitive purposes (passwords, MACs,
-- > digital signatures, or tamper detection). Use `eu-crypto` for cryptographic
-- > digests such as SHA-256.
--
-- **Example:**
-- ```euphoria
-- include std/hash.e
--
-- ? hash("The quick brown fox jumps over the lazy dog", 0         ) -- 3071488335
-- ? hash("The quick brown fox jumps over the lazy dog", 99        ) -- 4122557553
-- ? hash("The quick brown fox jumps over the lazy dog", 99.94     ) --   95918096
-- ? hash("The quick brown fox jumps over the lazy dog", -99.94    ) -- 4175585990
-- ? hash("The quick brown fox jumps over the lazy dog", HSIEH30   ) --   96435427
-- ? hash("The quick brown fox jumps over the lazy dog", HSIEH32   ) --   96435427
-- ? hash("The quick brown fox jumps over the lazy dog", ADLER32   ) -- 1541148634
-- ? hash("The quick brown fox jumps over the lazy dog", FLETCHER32) -- 1730140417
-- ? hash(123,                                           99        ) -- 1188623852
-- ? hash(1.23,                                          99        ) -- 3808916725
-- ? hash({1, {2, 3, {4, 5, 6}, 7}, 8.9},                99        ) --  526266621
-- ```
--
-- **See Also:**
-- `HSIEH30`, `HSIEH32`, `ADLER32`, `FLETCHER32`, `std/map.e`, `std/syncmap.e`, `map:calc_hash()`
-- <built-in> function hash(object source, atom algo)
