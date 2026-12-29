--****
-- == HTTP Client (Basic, Plaintext Only)
--
-- **WARNING — NOT RECOMMENDED FOR PRODUCTION OR HTTPS:**
-- This module provides a minimal, pure-Euphoria **HTTP/1.1 plaintext-only**
-- client (no TLS/HTTPS, no HTTP/2, no cookie jar, no gzip/brotli
-- decompression, no connection pooling) intended solely for simple localhost,
-- LAN, or dependency-free **Pure** builds.
--
-- For production code and real-world HTTP/HTTPS/HTTP2 workloads, **use
-- `EULibCurl`** (`include ext/eulibcurl/...`, pre-installed in the official
-- Threaded Euphoria **Bundle** flavor):
-- https://github.com/xfox26/EULibCurl
--
-- <<LEVELTOC level=2 depth=4>>
--

namespace http

include std/base64.e
include std/convert.e
include std/get.e
include std/rand.e
include std/search.e
include std/sequence.e
include std/text.e
include std/types.e
include std/net/dns.e
include std/net/socket.e as sock
include std/net/url.e as url
include euphoria/info.e

ifdef not EUC_DLL then
include std/task.e
end ifdef

constant USER_AGENT_HEADER =
	sprintf("User-Agent: Euphoria-HTTP/%d.%d\r\n", {
		version_major(), version_minor() })

enum R_HOST, R_PORT, R_PATH, R_REQUEST
constant FR_SIZE = 4

--****
-- === Error Codes
--

public enum by -1
	ERR_MALFORMED_URL = -1,
	ERR_INVALID_PROTOCOL,
	ERR_INVALID_DATA,
	ERR_INVALID_DATA_ENCODING,
	ERR_HOST_LOOKUP_FAILED,
	ERR_CONNECT_FAILED,
	ERR_SEND_FAILED,
	ERR_RECEIVE_FAILED

--****
-- === Constants
--

public enum
	FORM_URLENCODED,
	MULTIPART_FORM_DATA

public enum
	--**
	-- No encoding is necessary
	ENCODE_NONE = 0,
	--**
	-- Use Base64 encoding
	ENCODE_BASE64

constant ENCODING_STRINGS = {
	"application/x-www-form-urlencoded",
	"multipart/form-data"
}

type natural(integer n)
	return n >= 0
end type

--****
-- === Internal Helpers
--

function parse_hex_int(sequence s)
	s = trim(s)
	if length(s) = 0 then
		return -1
	end if
	-- Strip optional chunk extension (;ext=val)
	integer semi = find(';', s)
	if semi > 0 then
		s = trim(s[1 .. semi - 1])
	end if
	if length(s) = 0 then
		return -1
	end if
	integer val = 0
	for i = 1 to length(s) do
		integer c = s[i]
		integer d = -1
		if c >= '0' and c <= '9' then
			d = c - '0'
		elsif c >= 'a' and c <= 'f' then
			d = c - 'a' + 10
		elsif c >= 'A' and c <= 'F' then
			d = c - 'A' + 10
		else
			return -1
		end if
		val = val * 16 + d
	end for
	return val
end function

-- Decodes an RFC 9112 chunked transfer-encoded body.
-- Returns the decoded sequence on success, or ERR_INVALID_DATA_ENCODING.
function decode_chunked(sequence body)
	sequence out = ""
	integer pos = 1
	integer len = length(body)

	while pos <= len do
		integer crlf = match("\r\n", body, pos)
		if crlf = 0 then
			return ERR_INVALID_DATA_ENCODING
		end if
		integer chunk_size = parse_hex_int(body[pos .. crlf - 1])
		if chunk_size < 0 then
			return ERR_INVALID_DATA_ENCODING
		end if
		pos = crlf + 2
		if chunk_size = 0 then
			return out
		end if
		if pos + chunk_size - 1 > len then
			return ERR_INVALID_DATA_ENCODING
		end if
		out &= body[pos .. pos + chunk_size - 1]
		pos += chunk_size
		if pos + 1 <= len and equal(body[pos .. pos + 1], "\r\n") then
			pos += 2
		end if
	end while

	return out
end function

function header_value(sequence headers, sequence name)
	name = lower(name)
	for i = 2 to length(headers) do
		if length(headers[i]) >= 2 and equal(headers[i][1], name) then
			return headers[i][2]
		end if
	end for
	return ""
end function

function is_chunked(sequence headers)
	sequence te = lower(header_value(headers, "transfer-encoding"))
	return match("chunked", te) > 0
end function

-- returns: { host, port, path, base_request } or negative ERR_*
function format_base_request(sequence request_type, sequence req_url, object headers)
	object parsed_url = url:parse(req_url)
	if atom(parsed_url) then
		return ERR_MALFORMED_URL
	elsif not equal(lower(parsed_url[URL_PROTOCOL]), "http") then
		return ERR_INVALID_PROTOCOL
	end if

	sequence host = parsed_url[URL_HOSTNAME]
	integer port = parsed_url[URL_PORT]
	integer noport = 0
	if port = 0 then
		port = 80
		noport = 1
	end if

	sequence path
	if sequence(parsed_url[URL_PATH]) and length(parsed_url[URL_PATH]) > 0 then
		path = parsed_url[URL_PATH]
	else
		path = "/"
	end if

	if sequence(parsed_url[URL_QUERY_STRING]) then
		path &= "?" & parsed_url[URL_QUERY_STRING]
	end if

	sequence host_hdr = host
	if find(':', host) > 0 then
		host_hdr = "[" & host & "]"
	end if

	-- Only include explicit port in Host header when specified in the URL
	sequence request
	if noport then
		request = sprintf("%s %s HTTP/1.1\r\nHost: %s\r\n", {
			request_type, path, host_hdr })
	else
		request = sprintf("%s %s HTTP/1.1\r\nHost: %s:%d\r\n", {
			request_type, path, host_hdr, port })
	end if

	integer has_user_agent = 0
	integer has_connection = 0
	integer has_authorization = 0

	if sequence(headers) then
		for i = 1 to length(headers) do
			object header = headers[i]
			sequence hname = lower(header[1])
			if equal(hname, "user-agent") then
				has_user_agent = 1
			elsif equal(hname, "connection") then
				has_connection = 1
			elsif equal(hname, "authorization") then
				has_authorization = 1
			end if
			request &= sprintf("%s: %s\r\n", header)
		end for
	end if

	-- HTTP Basic Auth from URL user[:pass]@ when no explicit Authorization header is set
	if not has_authorization and sequence(parsed_url[URL_USER]) then
		sequence creds = parsed_url[URL_USER] & ":"
		if sequence(parsed_url[URL_PASSWORD]) then
			creds &= parsed_url[URL_PASSWORD]
		end if
		request &= "Authorization: Basic " & base64:encode(creds) & "\r\n"
	end if

	if not has_user_agent then
		request &= USER_AGENT_HEADER
	end if
	if not has_connection then
		request &= "Connection: close\r\n"
	end if

	sequence formatted_request = repeat(0, FR_SIZE)
	formatted_request[R_HOST] = host
	formatted_request[R_PORT] = port
	formatted_request[R_PATH] = path
	formatted_request[R_REQUEST] = request
	return formatted_request
end function

function form_urlencode(sequence kvpairs)
	sequence data = ""
	for i = 1 to length(kvpairs) do
		object kvpair = kvpairs[i]
		if i > 1 then
			data &= "&"
		end if
		data &= kvpair[1] & "=" & url:encode(kvpair[2])
	end for
	return data
end function

function multipart_form_data_encode(sequence kvpairs, sequence boundary)
	sequence data = ""

	for i = 1 to length(kvpairs) do
		object kvpair = kvpairs[i]
		if i > 1 then
			data &= "\r\n"
		end if

		data &= "--" & boundary & "\r\n"
		data &= "Content-Disposition: form-data; name=\"" & kvpair[1] & "\""
		if length(kvpair) = 5 then
			data &= "; filename=\"" & kvpair[3] & "\"\r\n"
			data &= "Content-Type: " & kvpair[4] & "\r\n"

			switch kvpair[5] do
				case ENCODE_NONE then
				case ENCODE_BASE64 then
					data &= "Content-Transfer-Encoding: base64\r\n"
					kvpair[2] = base64:encode(kvpair[2], 76)
			end switch
		else
			data &= "\r\n"
		end if

		data &= "\r\n" & kvpair[2]
	end for

	return data & "\r\n--" & boundary & "--"
end function

constant rand_chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"
constant rand_chars_len = length(rand_chars)

function random_boundary(natural len)
	sequence boundary = repeat(0, len)
	for i = 1 to len do
		boundary[i] = rand_chars[rand(rand_chars_len)]
	end for
	return boundary
end function

function execute_request(sequence host, integer port, sequence request, integer timeout)
	sequence conn_host
	integer conn_port

	if proxy_port > 0 and length(proxy_ip) > 0 then
		conn_host = proxy_ip
		conn_port = proxy_port
	else
		conn_host = host
		conn_port = port
	end if

	object addrinfo = dns:host_by_name(conn_host)
	if atom(addrinfo) or length(addrinfo) < 3 or length(addrinfo[3]) = 0 then
		return ERR_HOST_LOOKUP_FAILED
	end if

	object sock_obj = sock:create(sock:AF_INET, sock:SOCK_STREAM, 0)
	if atom(sock_obj) then
		return ERR_CONNECT_FAILED
	end if

	if sock:connect(sock_obj, addrinfo[3][1], conn_port) != sock:OK then
		sock:close(sock_obj)
		return ERR_CONNECT_FAILED
	end if

	if sock:send_all(sock_obj, request, 0) != length(request) then
		sock:close(sock_obj)
		return ERR_SEND_FAILED
	end if

	atom start_time = time()
	integer got_header = 0
	integer content_length = -1
	sequence content = ""
	sequence headers = {}

	while time() - start_time < timeout label "top" do
		if got_header and content_length >= 0 and length(content) >= content_length then
			exit
		end if

		integer remaining = timeout - floor(time() - start_time)
		if remaining < 1 then
			remaining = 1
		end if

		object has_data = sock:select(sock_obj, {}, {}, remaining)
		if atom(has_data) or length(has_data) = 0 or length(has_data[1]) < 2 then
			exit "top"
		end if

		if equal(has_data[1][sock:SELECT_IS_READABLE], 1) then
			object data = sock:receive(sock_obj, 0)
			if atom(data) then
				if data = 0 then
					exit "top"
				else
					sock:close(sock_obj)
					return ERR_RECEIVE_FAILED
				end if
			end if

			content &= data
			ifdef not EUC_DLL then
				task_yield()
			end ifdef

			if not got_header then
				integer header_end_pos = match("\r\n\r\n", content)
				if header_end_pos then
					sequence raw_header = content[1 .. header_end_pos - 1]
					content = content[header_end_pos + 4 .. $]

					sequence header_lines = split(raw_header, "\r\n")
					headers = append(headers, split(header_lines[1], " "))
					for i = 2 to length(header_lines) do
						sequence line = header_lines[i]
						integer colon = find(':', line)
						if colon > 0 then
							sequence hname = lower(trim(line[1 .. colon - 1]))
							sequence hval = trim(line[colon + 1 .. $])
							headers = append(headers, { hname, hval })
							if equal(hname, "content-length") then
								content_length = to_number(hval)
							end if
						end if
					end for

					got_header = 1
				end if
			end if
		end if
	end while

	sock:close(sock_obj)

	if not got_header then
		return ERR_RECEIVE_FAILED
	end if

	if content_length >= 0 and length(content) > content_length then
		content = content[1 .. content_length]
	elsif is_chunked(headers) then
		object decoded = decode_chunked(content)
		if atom(decoded) then
			return decoded
		end if
		content = decoded
	end if

	return { headers, content }
end function

--****
-- === Configuration Routines
--

--@nodoc@
function redirect_url(sequence request, sequence headers)
	sequence loc = header_value(headers, "location")
	if length(loc) = 0 then
		return sprintf("http://%s:%d%s", { request[R_HOST], request[R_PORT], request[R_PATH] })
	end if
	if loc[1] = '/' then
		sequence host_hdr = request[R_HOST]
		if find(':', host_hdr) > 0 then
			host_hdr = "[" & host_hdr & "]"
		end if
		if request[R_PORT] = 80 then
			return "http://" & host_hdr & loc
		end if
		return sprintf("http://%s:%d%s", { host_hdr, request[R_PORT], loc })
	end if
	return loc
end function

sequence proxy_ip = {}
integer proxy_port = 0

--**
-- Configure the HTTP client to route requests through an HTTP proxy server.
-- Pass `"", 0` to disable proxy usage.
--
-- Parameters:
--   * ##ip## - IP address or hostname of the proxy server
--   * ##port## - TCP port of the proxy server (`0` disables the proxy)

public procedure set_proxy_server(sequence ip, integer port)
	proxy_ip = ip
	proxy_port = port
end procedure

--****
-- === Get / Post Routines
--
-- Note: For production code or any HTTPS / HTTP/2 request, use `EULibCurl`
-- (`https://github.com/xfox26/EULibCurl`).
--

--**
-- Post data to a plaintext HTTP resource.
--
-- Parameters:
--   * ##req_url## - URL to send the POST request to (`http://` only)
--   * ##data## - Form data (key/value pairs, pre-encoded string, or
--     `{ MULTIPART_FORM_DATA, fields }`)
--   * ##headers## - Additional `{ name, value }` headers (optional)
--   * ##follow_redirects## - Maximum `303` redirects to follow (default `10`)
--   * ##timeout## - Maximum seconds to wait for a response (default `15`)
--
-- Returns:
--   A negative **integer** error code on failure, or a 2-element **sequence**
--   `{ headers, body }`.
--
-- Comments:
--   For HTTPS, HTTP/2, cookies, compression, or production workloads, use
--   **`EULibCurl`** (`https://github.com/xfox26/EULibCurl`).
--
-- See Also:
--   [[:http_get]]

public function http_post(sequence req_url, object data, object headers = 0,
		natural follow_redirects = 10, natural timeout = 15)

	if not sequence(data) or length(data) = 0 then
		return ERR_INVALID_DATA
	end if

	object content = 0
	object request = 0
	sequence content_1 = {}

	while follow_redirects > 0 and sequence(content) and length(content) = 2
			and length(content_1) >= 1 and length(content_1[1]) >= 2
			and equal(content_1[1][2], "303") with entry do
		follow_redirects -= 1
		req_url = redirect_url(request, content_1)
	entry
		request = format_base_request("POST", req_url, headers)
		if atom(request) then
			return request
		end if

		object payload = data
		integer data_type
		if ascii_string(payload) or sequence(payload[1]) then
			data_type = FORM_URLENCODED
		else
			if payload[1] < 1 or payload[1] > 2 then
				return ERR_INVALID_DATA_ENCODING
			end if
			data_type = payload[1]
			payload = payload[2]
		end if

		sequence content_type = ENCODING_STRINGS[data_type]
		if sequence(payload) and length(payload) > 0 and sequence(payload[1]) then
			if data_type = FORM_URLENCODED then
				payload = form_urlencode(payload)
			else
				sequence boundary = random_boundary(20)
				content_type &= "; boundary=" & boundary
				payload = multipart_form_data_encode(payload, boundary)
			end if
		end if

		request[R_REQUEST] &= sprintf("Content-Type: %s\r\n", { content_type })
		request[R_REQUEST] &= sprintf("Content-Length: %d\r\n", { length(payload) })
		request[R_REQUEST] &= "\r\n"
		request[R_REQUEST] &= payload

		content = execute_request(request[R_HOST], request[R_PORT], request[R_REQUEST], timeout)
		if atom(content) or length(content) != 2 then
			return content
		end if
		content_1 = content[1]
	end while

	return content
end function

--**
-- Get a plaintext HTTP resource.
--
-- Parameters:
--   * ##req_url## - URL to fetch (`http://` only)
--   * ##headers## - Additional `{ name, value }` headers (optional)
--   * ##follow_redirects## - Maximum redirects to follow (default `10`)
--   * ##timeout## - Maximum seconds to wait for a response (default `15`)
--
-- Returns:
--   A negative **integer** error code on failure, or a 2-element **sequence**
--   `{ headers, body }`.
--
-- Comments:
--   Plaintext HTTP/1.1 only. For HTTPS, HTTP/2, cookies, compression, or
--   production workloads, use **`EULibCurl`**
--   (`https://github.com/xfox26/EULibCurl`).
--
-- Example 1:
-- <eucode>
-- include std/console.e
-- include std/net/http.e
--
-- object result = http_get("http://127.0.0.1:8080/health")
-- if atom(result) then
--     printf(1, "HTTP error: %d\n", result)
--     abort(1)
-- end if
--
-- display(result[1])
-- printf(1, "Content: %s\n", { result[2] })
-- </eucode>
--
-- See Also:
--   [[:http_post]]

public function http_get(sequence req_url, object headers = 0, natural follow_redirects = 10,
		natural timeout = 15)
	object request = 0
	object content = 0
	sequence content_1 = {}

	while follow_redirects > 0 and sequence(content) and length(content) = 2
			and length(content_1) >= 1 and length(content_1[1]) >= 2
			and find(content_1[1][2], {"301", "302", "303", "307", "308"}) with entry do
		follow_redirects -= 1
		req_url = redirect_url(request, content_1)
	entry
		request = format_base_request("GET", req_url, headers)
		if atom(request) then
			return request
		end if
		request[R_REQUEST] &= "\r\n"
		content = execute_request(request[R_HOST], request[R_PORT], request[R_REQUEST], timeout)
		if atom(content) or length(content) != 2 then
			return content
		end if
		content_1 = content[1]
	end while

	return content
end function
