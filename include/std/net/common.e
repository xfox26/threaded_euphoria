--****
-- # Common Internet Routines
--
-- Helper routines for IPv4/IPv6 address validation and parsing,
-- `host:port` formatting, and legacy regex URL parsing.
--
-- - **Namespace:** `common`
-- - **Include:** `include std/net/common.e`
-- - **Thread-Safety:** Thread-safe (pure functions with immutable compiled regex handles)
-- - **Platforms:** Linux, Windows, macOS, BSD, ARM
--
-- > [!TIP]
-- > For robust RFC 3986 URL parsing, query strings, and percent-encoding,
-- > prefer `std/net/url.e`.

namespace common

include std/get.e
include std/regex.e
include std/sequence.e as seq

constant
	DEFAULT_PORT = 80,
	re_ipv4 = regex:new("""^(\d{1,2}|1\d\d|2[0-4]\d|25[0-5])\.(\d{1,2}|1\d\d|2[0-4]\d|25[0-5])\.(\d{1,2}|1\d\d|2[0-4]\d|25[0-5])\.(\d{1,2}|1\d\d|2[0-4]\d|25[0-5])$"""),
	re_http_url = regex:new("""(http|https|ftp|ftps|gopher|gophers)://([^/]+)(/[^?]+)?(\?.*)?""", regex:CASELESS),
	re_mail_url = regex:new("""(mailto):(([^@]+)@([^?]+))(\?.*)?""")

function is_valid_port_str(sequence s)
	if length(s) = 0 then
		return 0
	end if
	for i = 1 to length(s) do
		if s[i] < '0' or s[i] > '9' then
			return 0
		end if
	end for
	sequence val = stdget:value(s)
	if val[1] != stdget:GET_SUCCESS or not integer(val[2]) then
		return 0
	end if
	return val[2] >= 0 and val[2] <= 65_535
end function

function is_hex_group(sequence s)
	if length(s) < 1 or length(s) > 4 then
		return 0
	end if
	for i = 1 to length(s) do
		integer c = s[i]
		if not ((c >= '0' and c <= '9') or (c >= 'a' and c <= 'f') or (c >= 'A' and c <= 'F')) then
			return 0
		end if
	end for
	return 1
end function

--****
-- ## IP Address Handling

--**
-- Check whether `address` is a valid dotted-quad IPv4 address (`#.#.#.#`).
--
-- **Parameters:**
-- - `address` (`sequence`): Address string to check.
--
-- **Returns:**
-- `integer` — `1` if valid IPv4, `0` otherwise.
--
-- **See Also:**
-- `is_ipv6()`, `is_inetaddr()`, `parse_ip_address()`
public function is_ipv4(sequence address)
	return regex:is_match(re_ipv4, address)
end function

--**
-- Check whether `address` is a valid IPv6 address (without brackets or port).
--
-- Supports compressed `::` notation and IPv4-mapped addresses such as
-- `::ffff:192.0.2.1`.
--
-- **Parameters:**
-- - `address` (`sequence`): Address string to check.
--
-- **Returns:**
-- `integer` — `1` if valid IPv6, `0` otherwise.
--
-- **See Also:**
-- `is_ipv4()`, `is_inetaddr()`, `join_host_port()`
public function is_ipv6(sequence address)
	integer len = length(address)
	if len < 2 then
		return 0
	end if

	-- Optional IPv4 tail (e.g. ::ffff:192.0.2.1)
	integer has_ipv4_tail = 0
	integer last_colon = 0
	for i = len to 1 by -1 do
		if address[i] = ':' then
			last_colon = i
			exit
		end if
	end for
	if last_colon > 0 and eu:find('.', address, last_colon + 1) > 0 then
		if not is_ipv4(address[last_colon + 1 .. $]) then
			return 0
		end if
		has_ipv4_tail = 1
		if last_colon > 1 and address[last_colon - 1] = ':' then
			-- Keep the trailing "::" so compression is preserved
			address = address[1 .. last_colon]
		else
			address = address[1 .. last_colon - 1]
		end if
	end if

	integer dbl = match("::", address)
	if dbl > 0 then
		-- At most one "::" allowed
		if match("::", address, dbl + 2) > 0 then
			return 0
		end if
		sequence left_str = address[1 .. dbl - 1]
		sequence right_str = address[dbl + 2 .. $]
		sequence left_parts = {}
		sequence right_parts = {}
		if length(left_str) > 0 then
			left_parts = seq:split(left_str, ':')
		end if
		if length(right_str) > 0 then
			right_parts = seq:split(right_str, ':')
		end if
		for i = 1 to length(left_parts) do
			if not is_hex_group(left_parts[i]) then
				return 0
			end if
		end for
		for i = 1 to length(right_parts) do
			if not is_hex_group(right_parts[i]) then
				return 0
			end if
		end for
		integer total = length(left_parts) + length(right_parts)
		if has_ipv4_tail then
			return total < 6
		end if
		return total < 8
	end if

	sequence parts = seq:split(address, ':')
	integer expected = 8
	if has_ipv4_tail then
		expected = 6
	end if
	if length(parts) != expected then
		return 0
	end if
	for i = 1 to length(parts) do
		if not is_hex_group(parts[i]) then
			return 0
		end if
	end for
	return 1
end function

--**
-- Check whether `address` is a valid IPv4 or IPv6 address, optionally with a port.
--
-- Accepted formats:
-- - IPv4: `127.0.0.1` or `127.0.0.1:8080`
-- - IPv6: `::1`, `2001:db8::1`, `[::1]`, or `[::1]:8080`
--
-- **Parameters:**
-- - `address` (`sequence`): Address string to validate.
--
-- **Returns:**
-- `integer` — `1` if valid inet address, `0` otherwise.
--
-- > [!NOTE]
-- > Wildcard addresses `0.0.0.0` and `::` (and port `0`) are accepted because
-- > servers commonly bind to all interfaces or ephemeral ports.
--
-- **See Also:**
-- `is_ipv4()`, `is_ipv6()`, `parse_ip_address()`, `join_host_port()`
public function is_inetaddr(sequence address)
	integer len = length(address)
	if len = 0 then
		return 0
	end if

	-- Bracketed IPv6 with optional :PORT
	if address[1] = '[' then
		integer close_br = eu:find(']', address)
		if close_br = 0 then
			return 0
		end if
		sequence host = address[2 .. close_br - 1]
		if not is_ipv6(host) then
			return 0
		end if
		if close_br = len then
			return 1
		end if
		if address[close_br + 1] != ':' then
			return 0
		end if
		return is_valid_port_str(address[close_br + 2 .. $])
	end if

	-- Bare IPv6 (contains at least two colons)
	integer first_colon = eu:find(':', address)
	if first_colon > 0 and eu:find(':', address, first_colon + 1) > 0 then
		return is_ipv6(address)
	end if

	-- IPv4 with optional :PORT
	if first_colon > 0 then
		sequence host = address[1 .. first_colon - 1]
		sequence port_str = address[first_colon + 1 .. $]
		return is_ipv4(host) and is_valid_port_str(port_str)
	end if

	return is_ipv4(address)
end function

--**
-- Split `"host:port"` (or `"[ipv6]:port"` / bare IPv6) into `{host, port}`.
--
-- **Parameters:**
-- - `address` (`sequence`): IPv4 address, IPv6 address, or hostname, optionally
--   suffixed with `:PORT`. IPv6 addresses with a port must be bracketed
--   (`"[::1]:8080"`).
-- - `port` (`integer`, default `-1`): Optional override port (`0..65535`). When
--   omitted or outside `0..65535`, any valid `:PORT` suffix is parsed; otherwise
--   default port `80` is returned.
--
-- **Returns:**
-- `sequence` — `{ host_string, integer_port }`.
--
-- **Example:**
-- ```euphoria
-- include std/net/common.e
-- sequence addr
-- addr = parse_ip_address("11.1.1.1")        -- {"11.1.1.1", 80}
-- addr = parse_ip_address("11.1.1.1:110")    -- {"11.1.1.1", 110}
-- addr = parse_ip_address("11.1.1.1", 345)   -- {"11.1.1.1", 345}
-- addr = parse_ip_address("[::1]:8080")      -- {"::1", 8080}
-- addr = parse_ip_address("::1", 443)        -- {"::1", 443}
-- ```
--
-- **See Also:**
-- `join_host_port()`, `is_inetaddr()`, `std/net/socket.e`
public function parse_ip_address(sequence address, integer port = -1)
	integer override_port = (port >= 0 and port <= 65_535)
	sequence host = address
	integer parsed_port = DEFAULT_PORT

	if length(address) > 0 and address[1] = '[' then
		integer close_br = eu:find(']', address)
		if close_br > 0 then
			host = address[2 .. close_br - 1]
			if not override_port and close_br < length(address) and address[close_br + 1] = ':' then
				sequence pstr = address[close_br + 2 .. $]
				if is_valid_port_str(pstr) then
					sequence val = stdget:value(pstr)
					parsed_port = val[2]
				end if
			end if
		end if
	else
		integer first_colon = eu:find(':', address)
		if first_colon > 0 and eu:find(':', address, first_colon + 1) = 0 then
			-- Single colon: IPv4 or hostname with :PORT
			host = address[1 .. first_colon - 1]
			if not override_port then
				sequence pstr = address[first_colon + 1 .. $]
				if is_valid_port_str(pstr) then
					sequence val = stdget:value(pstr)
					parsed_port = val[2]
				end if
			end if
		end if
		-- Otherwise: no colon or bare IPv6 (keep host intact)
	end if

	if override_port then
		parsed_port = port
	end if

	return { host, parsed_port }
end function

--**
-- Join a host (IPv4, IPv6, or hostname) and port into `"host:port"` format.
--
-- Automatically wraps bare IPv6 literals in brackets (`"[::1]:8080"`).
--
-- **Parameters:**
-- - `host` (`sequence`): IPv4 address, IPv6 address, or hostname string.
-- - `port` (`integer`): Port number (`0..65535`).
--
-- **Returns:**
-- `sequence` — Formatted `"host:port"` or `"[ipv6]:port"` string.
--
-- **See Also:**
-- `parse_ip_address()`, `is_ipv6()`, `std/net/socket.e`
public function join_host_port(sequence host, integer port)
	if eu:find(':', host) > 0 and not (length(host) >= 2 and host[1] = '[' and host[$] = ']') then
		return sprintf("[%s]:%d", { host, port })
	end if
	return sprintf("%s:%d", { host, port })
end function

--****
-- ## URL Parsing (Legacy)
--
-- > [!TIP]
-- > For full RFC 3986 parsing (ports, userinfo, IPv6 hosts, fragments, and
-- > query-string decoding), use `url:parse()` in `std/net/url.e`.

--**
-- Field indices into the sequence returned by legacy `parse_url()`.
public constant
	--** Entire matched URL string.
	URL_ENTIRE        = 1,
	--** Scheme/protocol (e.g. `"http"`, `"mailto"`).
	URL_PROTOCOL      = 2,
	--** Domain/authority for HTTP/FTP/Gopher URLs.
	URL_HTTP_DOMAIN   = 3,
	--** Path component for HTTP/FTP/Gopher URLs (defaults to `"/"`).
	URL_HTTP_PATH     = 4,
	--** Query string (including leading `?`) for HTTP/FTP/Gopher URLs.
	URL_HTTP_QUERY    = 5,
	--** Full email address for `mailto:` URLs.
	URL_MAIL_ADDRESS  = 3,
	--** User part for `mailto:` URLs.
	URL_MAIL_USER     = 4,
	--** Domain part for `mailto:` URLs.
	URL_MAIL_DOMAIN   = 5,
	--** Query string for `mailto:` URLs.
	URL_MAIL_QUERY    = 6

--**
-- Parse a common URL using regular expressions (legacy).
--
-- Supports `http(s)`, `ftp(s)`, `gopher(s)`, and `mailto`.
--
-- **Parameters:**
-- - `url` (`sequence`): URL string to parse.
--
-- **Returns:**
-- `object` — A `sequence` indexed by the `URL_*` constants, or
-- `regex:ERROR_NOMATCH` (`-1`) on parse failure.
--
-- > [!NOTE]
-- > Kept for backwards compatibility. New code should prefer `url:parse()` in
-- > `std/net/url.e`, which handles ports, IPv6 hosts, userinfo, and `#fragment`
-- > stripping cleanly.
--
-- **See Also:**
-- `URL_PROTOCOL`, `URL_HTTP_DOMAIN`, `URL_HTTP_PATH`, `std/net/url.e`
public function parse_url(sequence url)
	object m

	m = regex:matches(re_http_url, url)
	if sequence(m) then
		if length(m) < URL_HTTP_PATH then
			m &= { "/" }
		end if
		if length(m) < URL_HTTP_QUERY then
			m &= { "" }
		end if

		return m
	end if

	m = regex:matches(re_mail_url, url)
	if sequence(m) then
		if length(m) < URL_MAIL_QUERY then
			m &= { "" }
		end if

		return m
	end if

	return regex:ERROR_NOMATCH
end function
