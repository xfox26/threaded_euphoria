--****
-- # URL Handling
--
-- Pure-Euphoria URL parsing, query-string parsing, and RFC 3986
-- percent-encoding/decoding with bracketed IPv6 host support and `#fragment`
-- stripping.
--
-- - **Namespace:** `url`
-- - **Include:** `include std/net/url.e`
-- - **Thread-Safety:** Thread-safe (do not pass `std/map.e` handles returned by `parse_querystring()` or `parse(..., 1)` across OS threads)
-- - **Platforms:** Linux, Windows, macOS, BSD, ARM

namespace url

include std/get.e
include std/map.e

--****
-- ### Helpers
--

constant
	PAIR_SEP_A = '&',
	PAIR_SEP_B = ';',
	HEX_SIG    = '%',
	WHITESPACE = '+',
	VALUE_SEP  = '=',
	-- RFC 3986 unreserved characters: ALPHA / DIGIT / "-" / "." / "_" / "~"
	unreserved = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~",
	hexnums    = "0123456789ABCDEF"

function hex_digit_val(integer c)
	if c >= '0' and c <= '9' then
		return c - '0'
	elsif c >= 'A' and c <= 'F' then
		return c - 'A' + 10
	elsif c >= 'a' and c <= 'f' then
		return c - 'a' + 10
	end if
	return -1
end function

--****
-- ## Query String Parsing

--**
-- Parse a URL query string into a `std/map.e` map.
--
-- **Parameters:**
-- - `query_string` (`object`): Query string to parse (e.g. `"name=John&age=18"`).
--   A non-sequence (e.g. `0`) or empty string returns an empty map.
--
-- **Returns:**
-- `map:map` — Map containing the decoded key/value pairs. Keys without an `=`
-- separator are stored with an empty string `""` value.
--
-- > [!NOTE]
-- > Both `&` and `;` are accepted as pair separators, `+` decodes as ASCII
-- > space, additional `=` characters inside values (e.g. Base64 padding) are
-- > preserved, and duplicate keys follow last-write-wins semantics. Malformed
-- > `%` sequences are kept literally.
--
-- > [!WARNING]
-- > The returned `map:map` is backed by thread-local `std/eumem.e` storage.
-- > Never pass it across OS threads.
--
-- **Example:**
-- ```euphoria
-- include std/map.e
-- include std/net/url.e
--
-- map qs = url:parse_querystring("name=John&age=18")
-- printf(1, "%s is %s years old\n", { map:get(qs, "name"), map:get(qs, "age") })
-- ```
--
-- **See Also:**
-- `parse()`, `decode()`, `std/map.e`, `std/eumem.e`
public function parse_querystring(object query_string)
	map:map the_map = map:new()

	if atom(query_string) or length(query_string) = 0 then
		return the_map
	end if

	integer len = length(query_string)
	integer i = 1
	integer in_value = 0
	sequence keybuf = ""
	sequence valbuf = ""

	while i <= len do
		integer char = query_string[i]
		switch char do
			case HEX_SIG then
				integer decoded_char = HEX_SIG
				if i + 2 <= len then
					integer hi = hex_digit_val(query_string[i + 1])
					integer lo = hex_digit_val(query_string[i + 2])
					if hi >= 0 and lo >= 0 then
						decoded_char = hi * 16 + lo
						i += 2
					end if
				end if
				if in_value then
					valbuf &= decoded_char
				else
					keybuf &= decoded_char
				end if

			case WHITESPACE then
				if in_value then
					valbuf &= ' '
				else
					keybuf &= ' '
				end if

			case VALUE_SEP then
				if not in_value then
					in_value = 1
				else
					-- Preserve additional '=' characters inside values (e.g. base64)
					valbuf &= char
				end if

			case PAIR_SEP_A, PAIR_SEP_B then
				if length(keybuf) > 0 then
					map:put(the_map, keybuf, valbuf)
				end if
				keybuf = ""
				valbuf = ""
				in_value = 0

			case else
				if in_value then
					valbuf &= char
				else
					keybuf &= char
				end if
		end switch
		i += 1
	end while

	if length(keybuf) > 0 then
		map:put(the_map, keybuf, valbuf)
	end if

	return the_map
end function

--****
-- ## URL Parse Accessor Constants
--
-- Index constants for the 7-element sequence returned by `parse()`.
-- Absent components (hostname, port, path, user, password, query string) are
-- returned as integer `0`.

--**
-- Field indices into the sequence returned by `parse()`.
public enum
	--** Protocol (scheme) of the URL (e.g. `"http"`, `"mailto"`).
	URL_PROTOCOL,
	--** Hostname or IP address (without brackets for IPv6), or `0`.
	URL_HOSTNAME,
	--** TCP port (`0` if unspecified or non-numeric).
	URL_PORT,
	--** Protocol-specific pathname (e.g. `"/index.html"`), or `0`.
	URL_PATH,
	--** Username from `user[:pass]@`, or `0`.
	URL_USER,
	--** Password from `user:pass@`, or `0`.
	URL_PASSWORD,
	--** Raw query string (without `?`), parsed `map:map` when `querystring_also` is non-zero, or `0`.
	URL_QUERY_STRING

--**
-- Parse a URL into its components.
--
-- Supports standard URLs (`http`, `https`, `ftp`, `ws`, `wss`, etc.),
-- `file:///path`, `mailto:user@domain?subject=...`, and bracketed IPv6 hosts
-- (`http://[::1]:8080/path?q=1`).
--
-- **Parameters:**
-- - `url` (`sequence`): URL string to parse.
-- - `querystring_also` (`integer`, default `0`): Non-zero to parse the query
--   string into a `std/map.e` map via `parse_querystring()`.
--
-- **Returns:**
-- `object` — A 7-element `sequence` indexed by `URL_PROTOCOL`..`URL_QUERY_STRING`,
-- or `0` if `url` has no scheme separator (`:`) after position 1.
--
-- > [!NOTE]
-- > Any `#fragment` suffix is stripped before parsing and is not returned.
-- > Non-numeric port values default to `0` (via `stdget:defaulted_value()`).
--
-- > [!WARNING]
-- > When `querystring_also` is non-zero and a query string is present,
-- > `URL_QUERY_STRING` holds a thread-local `std/map.e` handle that must not be
-- > passed across OS threads.
--
-- **Example:**
-- ```euphoria
-- include std/net/url.e
--
-- sequence parsed =
--     url:parse("http://user:pass@www.debian.org:80/index.html?name=John&age=39")
-- -- { "http", "www.debian.org", 80, "/index.html", "user", "pass", "name=John&age=39" }
-- ```
--
-- **See Also:**
-- `parse_querystring()`, `encode()`, `decode()`, `URL_PROTOCOL`, `URL_HOSTNAME`, `URL_PORT`, `std/net/common.e`, `std/net/http.e`
public function parse(sequence url, integer querystring_also = 0)
	integer colon_pos = find(':', url)
	if colon_pos <= 1 then
		return 0
	end if

	-- Strip #fragment before parsing authority/path/query
	integer frag_pos = find('#', url)
	if frag_pos > 0 then
		url = url[1 .. frag_pos - 1]
	end if

	sequence protocol = url[1 .. colon_pos - 1]
	object host_name = 0
	integer port = 0
	object path = 0
	object user_name = 0
	object password = 0
	object query_string = 0

	integer len = length(url)
	integer pos = colon_pos + 1

	-- Consume up to two leading slashes (authority prefix)
	if pos <= len and url[pos] = '/' then
		pos += 1
	end if
	if pos <= len and url[pos] = '/' then
		pos += 1
	end if

	-- file:///path -> directly into path section
	if pos <= len and url[pos] = '/' then
		integer qs_file = find('?', url, pos)
		if qs_file > 0 then
			if qs_file > pos then
				path = url[pos .. qs_file - 1]
			end if
			query_string = url[qs_file + 1 .. $]
		else
			path = url[pos .. $]
		end if
		if querystring_also and sequence(query_string) and length(query_string) then
			query_string = parse_querystring(query_string)
		end if
		return { protocol, host_name, port, path, user_name, password, query_string }
	end if

	if pos > len then
		return { protocol, host_name, port, path, user_name, password, query_string }
	end if

	-- Determine authority boundary: earliest of '/', '?', or end of string
	integer first_slash = find('/', url, pos)
	integer qs_start = find('?', url, pos)
	integer auth_end = len + 1
	if first_slash > 0 and first_slash < auth_end then
		auth_end = first_slash
	end if
	if qs_start > 0 and qs_start < auth_end then
		auth_end = qs_start
	end if

	sequence authority = url[pos .. auth_end - 1]

	-- Parse optional user[:pass]@ strictly inside authority
	integer at_pos = find('@', authority)
	integer host_start = 1
	if at_pos > 0 then
		sequence userinfo = authority[1 .. at_pos - 1]
		integer pw_colon = find(':', userinfo)
		if pw_colon > 0 then
			user_name = userinfo[1 .. pw_colon - 1]
			password = userinfo[pw_colon + 1 .. $]
		else
			user_name = userinfo
		end if
		host_start = at_pos + 1
	end if

	sequence hostport = authority[host_start .. $]
	if length(hostport) > 0 then
		if hostport[1] = '[' then
			integer close_br = find(']', hostport)
			if close_br > 0 then
				host_name = hostport[2 .. close_br - 1]
				if close_br < length(hostport) and hostport[close_br + 1] = ':' then
					sequence pstr = hostport[close_br + 2 .. $]
					port = stdget:defaulted_value(pstr, 0)
				end if
			else
				host_name = hostport
			end if
		else
			integer port_colon = find(':', hostport)
			if port_colon > 0 then
				host_name = hostport[1 .. port_colon - 1]
				sequence pstr = hostport[port_colon + 1 .. $]
				port = stdget:defaulted_value(pstr, 0)
			else
				host_name = hostport
			end if
		end if
	end if

	-- Path section
	if first_slash > 0 and (qs_start = 0 or first_slash < qs_start) then
		if qs_start > 0 then
			path = url[first_slash .. qs_start - 1]
		else
			path = url[first_slash .. $]
		end if
	end if

	-- Query string section
	if qs_start > 0 then
		query_string = url[qs_start + 1 .. $]
		if querystring_also and length(query_string) then
			query_string = parse_querystring(query_string)
		end if
	end if

	return { protocol, host_name, port, path, user_name, password, query_string }
end function

--****
-- ## URL Encoding and Decoding

--**
-- Percent-encode a byte string according to RFC 3986.
--
-- Leaves unreserved characters (`A-Z`, `a-z`, `0-9`, `-`, `.`, `_`, `~`) intact
-- and encodes every other byte (low 8 bits via `and_bits(c, #FF)`) as `%XX`.
--
-- **Parameters:**
-- - `what` (`sequence`): Byte string to encode.
-- - `spacecode` (`sequence`, default `"+"`): Replacement for ASCII space.
--   Defaults to `"+"` for `application/x-www-form-urlencoded`; pass `"%20"` for
--   strict RFC 3986 URL path segments.
--
-- **Returns:**
-- `sequence` — The percent-encoded string.
--
-- **Example:**
-- ```euphoria
-- include std/net/url.e
-- puts(1, url:encode("Fred & Ethel"))        -- "Fred+%26+Ethel"
-- puts(1, url:encode("Fred & Ethel", "%20")) -- "Fred%20%26%20Ethel"
-- ```
--
-- **See Also:**
-- `decode()`, `parse_querystring()`, `parse()`
public function encode(sequence what, sequence spacecode = "+")
	sequence encoded = ""

	for idx = 1 to length(what) do
		integer c = what[idx]
		if find(c, unreserved) then
			encoded &= c
		elsif c = ' ' then
			encoded &= spacecode
		else
			integer byte_val = and_bits(c, #FF)
			integer hi = floor(byte_val / 16)
			integer lo = byte_val - (hi * 16)
			encoded &= '%' & hexnums[hi + 1] & hexnums[lo + 1]
		end if
	end for

	return encoded
end function

--**
-- Decode a percent-encoded string (`%XX` hex sequences and `+` as spaces).
--
-- Malformed or truncated `%` sequences are preserved literally without raising
-- an error.
--
-- **Parameters:**
-- - `what` (`sequence`): Encoded string to decode.
--
-- **Returns:**
-- `sequence` — The decoded byte string.
--
-- > [!NOTE]
-- > Because `+` is always decoded as a space (`' '`), use this routine for
-- > form/query values rather than raw URL paths where a literal `+` may appear.
--
-- **Example:**
-- ```euphoria
-- include std/net/url.e
-- puts(1, url:decode("Fred+%26+Ethel")) -- "Fred & Ethel"
-- ```
--
-- **See Also:**
-- `encode()`, `parse_querystring()`, `parse()`
public function decode(sequence what)
	sequence out = ""
	integer len = length(what)
	integer k = 1

	while k <= len do
		integer c = what[k]
		if c = '+' then
			out &= ' '
		elsif c = '%' and k + 2 <= len then
			integer hi = hex_digit_val(what[k + 1])
			integer lo = hex_digit_val(what[k + 2])
			if hi >= 0 and lo >= 0 then
				out &= (hi * 16 + lo)
				k += 2
			else
				out &= c
			end if
		else
			out &= c
		end if
		k += 1
	end while

	return out
end function
