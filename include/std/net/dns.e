--****
-- # DNS & Name Resolution
--
-- Cross-platform hostname and address resolution backed by the OS
-- `getaddrinfo()` API (supporting dual-stack IPv4 and IPv6), plus the legacy
-- IPv4-only `host_by_name()` and `host_by_addr()` routines.
--
-- - **Namespace:** `dns`
-- - **Include:** `include std/net/dns.e`
-- - **Thread-Safety:** Thread-safe (`getaddrinfo()` / `resolve()` are reentrant; legacy `host_by_name()` / `host_by_addr()` are serialized via an internal resolver mutex)
-- - **Platforms:** Linux, Windows, macOS, BSD, ARM
--
-- > [!TIP]
-- > Prefer `getaddrinfo()` or `resolve()` for all new code: they support both
-- > IPv4 and IPv6, honor `/etc/hosts` and OS resolver policies, and scale
-- > concurrently across OS threads without contending on a global resolver mutex.

namespace dns

enum
	M_SOCK_GETHOSTBYNAME = 79,
	M_SOCK_GETHOSTBYADDR = 80,
	M_SOCK_GETADDRINFO   = 358

--****
-- ## Constants

--**
-- Result record field indices returned in each entry of `getaddrinfo()`.
public enum
	--** Address flags (`ai_flags`).
	ADDR_FLAGS,
	--** Address family (e.g. `AF_INET`, `AF_INET6`).
	ADDR_FAMILY,
	--** Socket type (e.g. `SOCK_STREAM`, `SOCK_DGRAM`).
	ADDR_TYPE,
	--** Protocol identifier (`ai_protocol`).
	ADDR_PROTOCOL,
	--** Numeric IPv4 or IPv6 address string.
	ADDR_ADDRESS

--**
-- Result record field indices returned by legacy `host_by_name()` and `host_by_addr()`.
public enum
	--** Official canonical hostname.
	HOST_OFFICIAL_NAME,
	--** Sequence of alias name strings.
	HOST_ALIASES,
	--** Sequence of IPv4 address strings.
	HOST_IPS,
	--** OS address family type.
	HOST_TYPE

--**
-- DNS query flags and DNS record class/type constants.
public constant
	--** Standard recursive DNS query.
	DNS_QUERY_STANDARD = 0,
	--** Accept truncated UDP responses without retrying over TCP.
	DNS_QUERY_ACCEPT_TRUNCATED_RESPONSE = 1,
	--** Use TCP only for the DNS query.
	DNS_QUERY_USE_TCP_ONLY = 2,
	--** Request a non-recursive query.
	DNS_QUERY_NO_RECURSION = 4,
	--** Bypass the local resolver cache.
	DNS_QUERY_BYPASS_CACHE = 8,
	--** Query local cache/hosts only; do not send packets on the wire.
	DNS_QUERY_NO_WIRE_QUERY = 16,
	--** Ignore local machine name during resolution.
	DNS_QUERY_NO_LOCAL_NAME = 32,
	--** Do not consult the local hosts file.
	DNS_QUERY_NO_HOSTS_FILE = 64,
	--** Do not use NetBT resolution (Windows).
	DNS_QUERY_NO_NETBT = 128,
	--** Query the network directly, bypassing cache and hosts file.
	DNS_QUERY_WIRE_ONLY = 256,
	--** Return the full raw DNS response message.
	DNS_QUERY_RETURN_MESSAGE = 512,
	--** Treat the queried name as a fully qualified domain name.
	DNS_QUERY_TREAT_AS_FQDN = #1000,
	--** Do not reset TTL values when reading cached records.
	DNS_QUERY_DONT_RESET_TTL_VALUES = #100000,
	--** Reserved bitmask for DNS query flags.
	DNS_QUERY_RESERVED = #FF000000,

	--** Internet DNS record class (`IN`).
	NS_C_IN = 1,
	--** Wildcard DNS record class (`ANY`).
	NS_C_ANY = 255,
	--** RSA key type.
	NS_KT_RSA = 1,
	--** Diffie-Hellman key type.
	NS_KT_DH = 2,
	--** DSA key type.
	NS_KT_DSA = 3,
	--** Private key type.
	NS_KT_PRIVATE = 254,
	--** IPv4 address record (`A`).
	NS_T_A = 1,
	--** Name server record (`NS`).
	NS_T_NS = 2,
	--** Pointer / reverse lookup record (`PTR`).
	NS_T_PTR = 12,
	--** Mail exchange record (`MX`).
	NS_T_MX = 15,
	--** IPv6 address record (`AAAA`).
	NS_T_AAAA = 28,
	--** Legacy IPv6 `A6` address record.
	NS_T_A6 = 38,
	--** Wildcard DNS record type (`ANY`).
	NS_T_ANY = 255

--****
-- ## Modern Resolution Routines (IPv4 / IPv6)

--**
-- Resolve a hostname and/or service using the reentrant OS `getaddrinfo()` API.
--
-- Thread-safe on both Linux and Windows; supports dual-stack IPv4 and IPv6
-- address resolution.
--
-- **Parameters:**
-- - `node` (`object`): Hostname or IP literal string, or `0` for passive/wildcard bind.
-- - `service` (`object`, default `0`): Service name (e.g. `"http"`), port string
--   (`"8080"`), integer port (`1..65535`), or `0`.
-- - `family` (`integer`, default `0`): OS address family constant (`0` / `socket:AF_UNSPEC`,
--   `socket:AF_INET`, or `socket:AF_INET6`).
-- - `socktype` (`integer`, default `0`): OS socket type constant (`0`,
--   `socket:SOCK_STREAM`, or `socket:SOCK_DGRAM`).
--
-- **Returns:**
-- `object` — On success, a `sequence` of 5-element sequences indexed by
-- `ADDR_FLAGS`, `ADDR_FAMILY`, `ADDR_TYPE`, `ADDR_PROTOCOL`, and `ADDR_ADDRESS`
-- (IPv4 or IPv6 string). On error, a negative `integer` error code.
--
-- > [!NOTE]
-- > Multiple entries may share the same IP when `socktype` is `0` (for example,
-- > separate records for `SOCK_STREAM` and `SOCK_DGRAM`). Use `resolve()` if you
-- > only need unique IP address strings.
--
-- **Example:**
-- ```euphoria
-- include std/net/dns.e
-- object res = dns:getaddrinfo("localhost", 80)
-- if sequence(res) then
--     for i = 1 to length(res) do
--         printf(1, "family=%d addr=%s\n", { res[i][ADDR_FAMILY], res[i][ADDR_ADDRESS] })
--     end for
-- end if
-- ```
--
-- **See Also:**
-- `resolve()`, `ADDR_FAMILY`, `ADDR_ADDRESS`, `std/net/socket.e`, `std/net/common.e`
public function getaddrinfo(object node, object service = 0, integer family = 0, integer socktype = 0)
	return machine_func(M_SOCK_GETADDRINFO, { node, service, family, socktype })
end function

--**
-- Resolve `hostname` and return only its unique IP address strings.
--
-- Convenience wrapper around `getaddrinfo()`.
--
-- **Parameters:**
-- - `hostname` (`sequence`): Hostname or IP literal to resolve.
-- - `family` (`integer`, default `0`): Optional OS address family (`0` for
--   IPv4+IPv6, `socket:AF_INET` for IPv4 only, or `socket:AF_INET6` for IPv6 only).
--
-- **Returns:**
-- `object` — A `sequence` of unique IP strings (e.g. `{"127.0.0.1", "::1"}`),
-- or a negative `integer` error code on failure.
--
-- **Example:**
-- ```euphoria
-- include std/net/dns.e
-- object ips = dns:resolve("localhost")
-- ```
--
-- **See Also:**
-- `getaddrinfo()`, `std/net/socket.e`, `std/net/common.e`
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
-- ## Legacy Host Lookup Routines (IPv4 Only)

--**
-- Get host information by name using the legacy `gethostbyname()` API.
--
-- > [!NOTE]
-- > Returns IPv4 addresses only. Although Euphoria MT guards the underlying
-- > static `hostent` buffer with an internal resolver mutex so concurrent calls
-- > do not corrupt memory, new code should prefer `getaddrinfo()` or `resolve()`
-- > for IPv6 support and lock-free OS resolution.
--
-- **Parameters:**
-- - `name` (`sequence`): Hostname to resolve.
--
-- **Returns:**
-- `object` — A `sequence` `{ official_name, { alias1, ... }, { ip1, ... }, address_type }`
-- indexed by `HOST_OFFICIAL_NAME`..`HOST_TYPE`, or an `atom` error code on failure.
--
-- **See Also:**
-- `getaddrinfo()`, `resolve()`, `host_by_addr()`, `HOST_IPS`
public function host_by_name(sequence name)
	return machine_func(M_SOCK_GETHOSTBYNAME, { name })
end function

--**
-- Get host information by IPv4 address using the legacy `gethostbyaddr()` API.
--
-- > [!NOTE]
-- > IPv4 only; guarded by an internal resolver mutex in Euphoria MT.
--
-- **Parameters:**
-- - `address` (`sequence`): Dotted-quad IPv4 host address string.
--
-- **Returns:**
-- `object` — A `sequence` `{ official_name, { alias1, ... }, { ip1, ... }, address_type }`
-- indexed by `HOST_OFFICIAL_NAME`..`HOST_TYPE`, or an `atom` error code on failure
-- (for example, `ERR_FAULT` when `address` is not a valid IPv4 literal).
--
-- **See Also:**
-- `host_by_name()`, `getaddrinfo()`, `resolve()`
public function host_by_addr(sequence address)
	return machine_func(M_SOCK_GETHOSTBYADDR, { address })
end function
