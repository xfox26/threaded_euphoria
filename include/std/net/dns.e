--****
-- == DNS & Name Resolution
--
-- Thread-safe hostname resolution backed by the OS `getaddrinfo()`
-- implementation (supporting both IPv4 and IPv6), plus the legacy
-- `host_by_name()` / `host_by_addr()` routines.
--
-- Notes:
--   Prefer [[:getaddrinfo]] or [[:resolve]] for all new code — they support
--   dual-stack IPv4/IPv6, honor `/etc/hosts` and OS resolver policies, and
--   are natively thread-safe across Linux and Windows.
--
-- <<LEVELTOC level=2 depth=4>>
--

namespace dns

enum
	M_SOCK_GETHOSTBYNAME = 79,
	M_SOCK_GETHOSTBYADDR = 80,
	M_SOCK_GETADDRINFO   = 358

--****
-- === Constants
--

public enum
	ADDR_FLAGS,
	ADDR_FAMILY,
	ADDR_TYPE,
	ADDR_PROTOCOL,
	ADDR_ADDRESS

public enum
	HOST_OFFICIAL_NAME,
	HOST_ALIASES,
	HOST_IPS,
	HOST_TYPE

public constant
	DNS_QUERY_STANDARD = 0,
	DNS_QUERY_ACCEPT_TRUNCATED_RESPONSE = 1,
	DNS_QUERY_USE_TCP_ONLY = 2,
	DNS_QUERY_NO_RECURSION = 4,
	DNS_QUERY_BYPASS_CACHE = 8,
	DNS_QUERY_NO_WIRE_QUERY = 16,
	DNS_QUERY_NO_LOCAL_NAME = 32,
	DNS_QUERY_NO_HOSTS_FILE = 64,
	DNS_QUERY_NO_NETBT = 128,
	DNS_QUERY_WIRE_ONLY = 256,
	DNS_QUERY_RETURN_MESSAGE = 512,
	DNS_QUERY_TREAT_AS_FQDN = #1000,
	DNS_QUERY_DONT_RESET_TTL_VALUES = #100000,
	DNS_QUERY_RESERVED = #FF000000,

	NS_C_IN = 1,
	NS_C_ANY = 255,
	NS_KT_RSA = 1,
	NS_KT_DH = 2,
	NS_KT_DSA = 3,
	NS_KT_PRIVATE = 254,
	NS_T_A = 1,
	NS_T_NS = 2,
	NS_T_PTR = 12,
	NS_T_MX = 15,
	NS_T_AAAA = 28,
	NS_T_A6 = 38,
	NS_T_ANY = 255

--****
-- === Modern Resolution Routines (IPv4 / IPv6)
--

--**
-- Resolve a hostname and/or service using the OS `getaddrinfo()` API.
--
-- Thread-safe on both Linux and Windows; supports IPv4 and IPv6 addresses.
--
-- Parameters:
--   # ##node## : hostname or IP literal string, or `0` for passive/wildcard bind
--   # ##service## : service name (e.g. `"http"`), port string (`"8080"`),
--     integer port (`1..65535`), or `0`
--   # ##family## : OS address family constant (`0` / `socket:AF_UNSPEC`,
--     `socket:AF_INET`, `socket:AF_INET6`)
--   # ##socktype## : OS socket type constant (`0`, `socket:SOCK_STREAM`,
--     `socket:SOCK_DGRAM`)
--
-- Returns:
--   On success, a **sequence** of 5-element sequences indexed by:
--   * `ADDR_FLAGS`
--   * `ADDR_FAMILY`
--   * `ADDR_TYPE`
--   * `ADDR_PROTOCOL`
--   * `ADDR_ADDRESS` (IPv4 or IPv6 string)
--
--   On error, a negative **integer** error code.
--
-- Example 1:
-- <eucode>
-- include std/net/dns.e
-- object res = dns:getaddrinfo("localhost", 80)
-- if sequence(res) then
--     for i = 1 to length(res) do
--         printf(1, "family=%d addr=%s\n", { res[i][ADDR_FAMILY], res[i][ADDR_ADDRESS] })
--     end for
-- end if
-- </eucode>

public function getaddrinfo(object node, object service = 0, integer family = 0, integer socktype = 0)
	return machine_func(M_SOCK_GETADDRINFO, { node, service, family, socktype })
end function

--**
-- Convenience wrapper around [[:getaddrinfo]] returning only the unique IP
-- address strings resolved for `hostname`.
--
-- Parameters:
--   # ##hostname## : hostname or IP literal to resolve
--   # ##family## : optional OS address family (`0` for IPv4+IPv6,
--     `socket:AF_INET` for IPv4 only, `socket:AF_INET6` for IPv6 only)
--
-- Returns:
--   A **sequence** of unique IP strings (e.g. `{"127.0.0.1", "::1"}`),
--   or a negative **integer** error code on failure.

public function resolve(sequence hostname, integer family = 0)
	object entries = getaddrinfo(hostname, 0, family, 0)
	if atom(entries) then
		return entries
	end if

	sequence ips = {}
	for i = 1 to length(entries) do
		sequence ip = entries[i][ADDR_ADDRESS]
		if length(ip) > 0 and find(ip, ips) = 0 then
			ips = append(ips, ip)
		end if
	end for
	return ips
end function

--****
-- === Legacy Host Lookup Routines (IPv4 only)
--

--**
-- Get host information by name using the legacy `gethostbyname()` API.
--
-- Comments:
--   Returns IPv4 addresses only. New code should prefer [[:getaddrinfo]] or
--   [[:resolve]].
--
-- Parameters:
--   # ##name## : host name
--
-- Returns:
--   A **sequence**, containing
--   `{ official_name, { alias1, ... }, { ip1, ... }, address_type }`,
--   or an **atom** on failure.

public function host_by_name(sequence name)
	return machine_func(M_SOCK_GETHOSTBYNAME, { name })
end function

--**
-- Get host information by address using the legacy `gethostbyaddr()` API.
--
-- Parameters:
--   # ##address## : IPv4 host address string
--
-- Returns:
--   A **sequence**, containing
--   `{ official_name, { alias1, ... }, { ip1, ... }, address_type }`,
--   or an **atom** on failure.

public function host_by_addr(sequence address)
	return machine_func(M_SOCK_GETHOSTBYADDR, { address })
end function
