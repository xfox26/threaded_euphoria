--****
-- == Modern Sockets
--
-- Thread-safe, cross-platform (Linux/Windows) TCP and UDP socket library
-- including IPv4 multicast and local endpoint inspection (`local_address()`).
--
-- This module is intentionally **thread-agnostic**: it does not spawn hidden
-- threads internally, leaving the concurrency model (`std/thread.e`,
-- `std/task.e`, or `select()`) to the caller. All backend helpers used by
-- this module are thread-safe so independent sockets may be used concurrently
-- across OS threads.
--
-- Compared to the deprecated legacy `std/socket.e` (`namespace sockets`):
-- * `namespace socket` (singular) avoids collisions with legacy code.
-- * `set_option()` consistently returns `OK` (`0`) on success or a negative
--   `ERR_*` code on failure.
-- * `receive_from()` returns the peer port in **host byte order**.
-- * Adds IPv4 multicast constants, `join_multicast_group()`,
--   `leave_multicast_group()`, `set_multicast_ttl()`, `set_multicast_loop()`,
--   and `local_address()`.
-- * Socket handles are `{ fd, 0 }` with no heap-allocated `sockaddr_in` and
--   no `delete_routine`: `connect()` and `bind()` use stack-local addresses,
--   eliminating cross-thread `sockaddr_in` use-after-free/double-free risks
--   (`[RISK-064]`). Callers remain responsible for calling `close(sock)`.
--
-- <<LEVELTOC level=2 depth=4>>
--

namespace socket

include std/machine.e
include std/sequence.e
include std/net/common.e

enum
	M_SOCK_GETSERVBYNAME = 77,
	M_SOCK_GETSERVBYPORT,
	M_SOCK_SOCKET = 81,
	M_SOCK_CLOSE,
	M_SOCK_SHUTDOWN,
	M_SOCK_CONNECT,
	M_SOCK_SEND,
	M_SOCK_RECV,
	M_SOCK_BIND,
	M_SOCK_LISTEN,
	M_SOCK_ACCEPT,
	M_SOCK_SETSOCKOPT,
	M_SOCK_GETSOCKOPT,
	M_SOCK_SELECT,
	M_SOCK_SENDTO,
	M_SOCK_RECVFROM_HBO = 350,
	M_SOCK_ERROR_CODE = 96,
	M_SOCK_GETSOCKNAME = 348,
	M_SOCK_MULTICAST_GROUP = 349,
	M_SOCK_SOCKET_NOSTRUCT = 351,
	M_SOCK_CONNECT_STACK = 352,
	M_SOCK_BIND_STACK = 353

constant M_SOCK_INFO = 4

--****
-- === Error Information
--

--**
-- Returns the last socket error code as `OK` (`0`) or one of the `ERR_*`
-- constants.

public function error_code()
	return machine_func(M_SOCK_ERROR_CODE, {})
end function

public constant
	OK = 0,
	ERR_ACCESS = -1,
	ERR_ADDRINUSE = -2,
	ERR_ADDRNOTAVAIL = -3,
	ERR_AFNOSUPPORT = -4,
	ERR_AGAIN = -5,
	ERR_ALREADY = -6,
	ERR_CONNABORTED = -7,
	ERR_CONNREFUSED = -8,
	ERR_CONNRESET = -9,
	ERR_DESTADDRREQ = -10,
	ERR_FAULT = -11,
	ERR_HOSTUNREACH = -12,
	ERR_INPROGRESS = -13,
	ERR_INTR = -14,
	ERR_INVAL = -15,
	ERR_IO = -16,
	ERR_ISCONN = -17,
	ERR_ISDIR = -18,
	ERR_LOOP = -19,
	ERR_MFILE = -20,
	ERR_MSGSIZE = -21,
	ERR_NAMETOOLONG = -22,
	ERR_NETDOWN = -23,
	ERR_NETRESET = -24,
	ERR_NETUNREACH = -25,
	ERR_NFILE = -26,
	ERR_NOBUFS = -27,
	ERR_NOENT = -28,
	ERR_NOTCONN = -29,
	ERR_NOTDIR = -30,
	ERR_NOTINITIALISED = -31,
	ERR_NOTSOCK = -32,
	ERR_OPNOTSUPP = -33,
	ERR_PROTONOSUPPORT = -34,
	ERR_PROTOTYPE = -35,
	ERR_ROFS = -36,
	ERR_SHUTDOWN = -37,
	ERR_SOCKTNOSUPPORT = -38,
	ERR_TIMEDOUT = -39,
	ERR_WOULDBLOCK = -40

--****
-- === Socket Backend Constants
--

public constant
	ESOCK_UNDEFINED_VALUE = -9999,
	ESOCK_UNKNOWN_FLAG    = -9998,
	ESOCK_TYPE_AF         = 1,
	ESOCK_TYPE_TYPE       = 2,
	ESOCK_TYPE_OPTION     = 3,
	ESOCK_TYPE_IP_OPTION  = 4

--****
-- === Socket Type Euphoria Constants
--

public constant
	EAF_UNIX      = 1,
	EAF_INET      = 2,
	EAF_INET6     = 3,
	EAF_APPLETALK = 4,
	EAF_BTH       = 5,
	EAF_UNSPEC    = 6,

	ESOCK_STREAM    = 1,
	ESOCK_DGRAM     = 2,
	ESOCK_RAW       = 3,
	ESOCK_RDM       = 4,
	ESOCK_SEQPACKET = 5

--****
-- === Address Family and Socket Type Constants
--

--**
-- Returns OS-specific constant tables from the backend.

public function info(integer Type)
	return machine_func(M_SOCK_INFO, Type)
end function

sequence sockinfo = info(ESOCK_TYPE_AF)
public constant
	AF_UNSPEC    = sockinfo[EAF_UNSPEC],
	AF_UNIX      = sockinfo[EAF_UNIX],
	AF_INET      = sockinfo[EAF_INET],
	AF_INET6     = sockinfo[EAF_INET6],
	AF_APPLETALK = sockinfo[EAF_APPLETALK],
	AF_BTH       = sockinfo[EAF_BTH]

sockinfo = info(ESOCK_TYPE_TYPE)
public constant
	SOCK_STREAM    = sockinfo[ESOCK_STREAM],
	SOCK_DGRAM     = sockinfo[ESOCK_DGRAM],
	SOCK_RAW       = sockinfo[ESOCK_RAW],
	SOCK_RDM       = sockinfo[ESOCK_RDM],
	SOCK_SEQPACKET = sockinfo[ESOCK_SEQPACKET]

--****
-- === Select Accessor Constants
--

public enum
	SELECT_SOCKET,
	SELECT_IS_READABLE,
	SELECT_IS_WRITABLE,
	SELECT_IS_ERROR

--****
-- === Shutdown Options
--

public constant
	SD_SEND    = 0,
	SD_RECEIVE = 1,
	SD_BOTH    = 2

--****
-- === Socket Options
--

constant
	ESOL_SOCKET = 1,
	ESO_DEBUG = 2,
	ESO_ACCEPTCONN = 3,
	ESO_REUSEADDR = 4,
	ESO_KEEPALIVE = 5,
	ESO_DONTROUTE = 6,
	ESO_BROADCAST = 7,
	ESO_LINGER = 8,
	ESO_SNDBUF = 9,
	ESO_RCVBUF = 10,
	ESO_SNDLOWAT = 11,
	ESO_RCVLOWAT = 12,
	ESO_SNDTIMEO = 13,
	ESO_RCVTIMEO = 14,
	ESO_ERROR = 15,
	ESO_TYPE = 16,
	ESO_OOBINLINE = 17,
	ESO_USELOOPBACK = 18,
	ESO_DONTLINGER = 19,
	ESO_REUSEPORT = 20,
	ESO_CONNDATA = 21,
	ESO_CONNOPT = 22,
	ESO_DISCDATA = 23,
	ESO_DISCOPT = 24,
	ESO_CONNDATALEN = 25,
	ESO_CONNOPTLEN = 26,
	ESO_DISCDATALEN = 27,
	ESO_DISCOPTLEN = 28,
	ESO_OPENTYPE = 29,
	ESO_MAXDG = 30,
	ESO_MAXPATHDG = 31,
	ESO_SYNCHRONOUS_ALTERT = 32,
	ESO_SYNCHRONOUS_NONALERT = 33,
	ESO_SNDBUFFORCE = 34,
	ESO_RCVBUFFORCE = 35,
	ESO_NO_CHECK = 36,
	ESO_PRIORITY = 37,
	ESO_BSDCOMPAT = 38,
	ESO_PASSCRED = 39,
	ESO_PEERCRED = 40,
	ESO_SECURITY_AUTHENTICATION = 41,
	ESO_SECURITY_ENCRYPTION_TRANSPORT = 42,
	ESO_SECURITY_ENCRYPTION_NETWORK = 43,
	ESO_BINDTODEVICE = 44,
	ESO_ATTACH_FILTER = 45,
	ESO_DETACH_FILTER = 46,
	ESO_PEERNAME = 47,
	ESO_TIMESTAMP = 48,
	ESCM_TIMESTAMP = 49,
	ESO_PEERSEC = 50,
	ESO_PASSSEC = 51,
	ESO_TIMESTAMPNS = 52,
	ESCM_TIMESTAMPNS = 53,
	ESO_MARK = 54,
	ESO_TIMESTAMPING = 55,
	ESCM_TIMESTAMPING = 56,
	ESO_PROTOCOL = 57,
	ESO_DOMAIN = 58,
	ESO_RXQ_OVFL = 59

sockinfo = info(ESOCK_TYPE_OPTION)

public constant
	SOL_SOCKET   = sockinfo[ESOL_SOCKET],
	SO_DEBUG     = sockinfo[ESO_DEBUG],
	SO_ACCEPTCONN = sockinfo[ESO_ACCEPTCONN],
	SO_REUSEADDR = sockinfo[ESO_REUSEADDR],
	SO_KEEPALIVE = sockinfo[ESO_KEEPALIVE],
	SO_DONTROUTE = sockinfo[ESO_DONTROUTE],
	SO_BROADCAST = sockinfo[ESO_BROADCAST],
	SO_LINGER    = sockinfo[ESO_LINGER],
	SO_SNDBUF    = sockinfo[ESO_SNDBUF],
	SO_RCVBUF    = sockinfo[ESO_RCVBUF],
	SO_SNDLOWAT  = sockinfo[ESO_SNDLOWAT],
	SO_RCVLOWAT  = sockinfo[ESO_RCVLOWAT],
	SO_SNDTIMEO  = sockinfo[ESO_SNDTIMEO],
	SO_RCVTIMEO  = sockinfo[ESO_RCVTIMEO],
	SO_ERROR     = sockinfo[ESO_ERROR],
	SO_TYPE      = sockinfo[ESO_TYPE],
	SO_OOBINLINE = sockinfo[ESO_OOBINLINE],

	SO_USELOOPBACK = sockinfo[ESO_USELOOPBACK],
	SO_DONTLINGER  = sockinfo[ESO_DONTLINGER],
	SO_REUSEPORT   = sockinfo[ESO_REUSEPORT],
	SO_CONNDATA    = sockinfo[ESO_CONNDATA],
	SO_CONNOPT     = sockinfo[ESO_CONNOPT],
	SO_DISCDATA    = sockinfo[ESO_DISCDATA],
	SO_DISCOPT     = sockinfo[ESO_DISCOPT],
	SO_CONNDATALEN = sockinfo[ESO_CONNDATALEN],
	SO_CONNOPTLEN  = sockinfo[ESO_CONNOPTLEN],
	SO_DISCDATALEN = sockinfo[ESO_DISCDATALEN],
	SO_DISCOPTLEN  = sockinfo[ESO_DISCOPTLEN],
	SO_OPENTYPE    = sockinfo[ESO_OPENTYPE],
	SO_MAXDG       = sockinfo[ESO_MAXDG],
	SO_MAXPATHDG   = sockinfo[ESO_MAXPATHDG],
	SO_SYNCHRONOUS_ALTERT   = sockinfo[ESO_SYNCHRONOUS_ALTERT],
	SO_SYNCHRONOUS_NONALERT = sockinfo[ESO_SYNCHRONOUS_NONALERT],

	SO_SNDBUFFORCE = sockinfo[ESO_SNDBUFFORCE],
	SO_RCVBUFFORCE = sockinfo[ESO_RCVBUFFORCE],
	SO_NO_CHECK    = sockinfo[ESO_NO_CHECK],
	SO_PRIORITY    = sockinfo[ESO_PRIORITY],
	SO_BSDCOMPAT   = sockinfo[ESO_BSDCOMPAT],
	SO_PASSCRED    = sockinfo[ESO_PASSCRED],
	SO_PEERCRED    = sockinfo[ESO_PEERCRED],

	SO_SECURITY_AUTHENTICATION       = sockinfo[ESO_SECURITY_AUTHENTICATION],
	SO_SECURITY_ENCRYPTION_TRANSPORT = sockinfo[ESO_SECURITY_ENCRYPTION_TRANSPORT],
	SO_SECURITY_ENCRYPTION_NETWORK   = sockinfo[ESO_SECURITY_ENCRYPTION_NETWORK],
	SO_BINDTODEVICE                  = sockinfo[ESO_BINDTODEVICE],

	SO_ATTACH_FILTER = sockinfo[ESO_ATTACH_FILTER],
	SO_DETACH_FILTER = sockinfo[ESO_DETACH_FILTER],
	SO_PEERNAME      = sockinfo[ESO_PEERNAME],
	SO_TIMESTAMP     = sockinfo[ESO_TIMESTAMP],
	SCM_TIMESTAMP    = sockinfo[ESCM_TIMESTAMP],
	SO_PEERSEC       = sockinfo[ESO_PEERSEC],
	SO_PASSSEC       = sockinfo[ESO_PASSSEC],
	SO_TIMESTAMPNS   = sockinfo[ESO_TIMESTAMPNS],
	SCM_TIMESTAMPNS  = sockinfo[ESCM_TIMESTAMPNS],
	SO_MARK          = sockinfo[ESO_MARK],
	SO_TIMESTAMPING  = sockinfo[ESO_TIMESTAMPING],
	SCM_TIMESTAMPING = sockinfo[ESCM_TIMESTAMPING],
	SO_PROTOCOL      = sockinfo[ESO_PROTOCOL],
	SO_DOMAIN        = sockinfo[ESO_DOMAIN],
	SO_RXQ_OVFL      = sockinfo[ESO_RXQ_OVFL]

--****
-- === IPv4 Protocol & Multicast Options
--

constant
	EIPPROTO_IP        = 1,
	EIP_ADD_MEMBERSHIP = 2,
	EIP_DROP_MEMBERSHIP = 3,
	EIP_MULTICAST_TTL  = 4,
	EIP_MULTICAST_LOOP = 5,
	EIP_MULTICAST_IF   = 6

sockinfo = info(ESOCK_TYPE_IP_OPTION)

public constant
	IPPROTO_IP         = sockinfo[EIPPROTO_IP],
	IP_ADD_MEMBERSHIP  = sockinfo[EIP_ADD_MEMBERSHIP],
	IP_DROP_MEMBERSHIP = sockinfo[EIP_DROP_MEMBERSHIP],
	IP_MULTICAST_TTL   = sockinfo[EIP_MULTICAST_TTL],
	IP_MULTICAST_LOOP  = sockinfo[EIP_MULTICAST_LOOP],
	IP_MULTICAST_IF    = sockinfo[EIP_MULTICAST_IF]

--****
-- === Send Flags
--

public constant
	MSG_OOB       = #1,
	MSG_PEEK      = #2,
	MSG_DONTROUTE = #4,
	MSG_TRYHARD   = #4,
	MSG_CTRUNC    = #8,
	MSG_PROXY     = #10,
	MSG_TRUNC     = #20,
	MSG_DONTWAIT  = #40,
	MSG_EOR       = #80,
	MSG_WAITALL   = #100,
	MSG_FIN       = #200,
	MSG_SYN       = #400,
	MSG_CONFIRM   = #800,
	MSG_RST       = #1000,
	MSG_ERRQUEUE  = #2000,
	MSG_NOSIGNAL  = #4000,
	MSG_MORE      = #8000

--****
-- === Socket Type & Lifecycle
--

export enum
	SOCKET_SOCKET,
	SOCKET_SOCKADDR_IN

public type socket(object o)
	if not sequence(o) then
		return 0
	end if
	if length(o) != 2 then
		return 0
	end if
	if not atom(o[1]) or not atom(o[2]) then
		return 0
	end if
	return 1
end type

--**
-- Creates a new socket handle `{ fd, 0 }` with no heap-allocated
-- `sockaddr_in` or `delete_routine`. Always call `close(sock)` when done.
--
-- Returns:
--   A valid `socket` sequence on success, or a negative `ERR_*` integer on failure.

public function create(integer family, integer sock_type, integer protocol = 0)
	return machine_func(M_SOCK_SOCKET_NOSTRUCT, { family, sock_type, protocol })
end function

--**
-- Closes a socket. Returns `OK` (`0`) on success or a negative `ERR_*` code.

public function close(socket sock)
	return machine_func(M_SOCK_CLOSE, { sock })
end function

--**
-- Shuts down part or all of a connection. Returns `OK` (`0`) on success or a negative `ERR_*` code.

public function shutdown(socket sock, atom method = SD_BOTH)
	return machine_func(M_SOCK_SHUTDOWN, { sock, method })
end function

--**
-- Queries readability, writability, and error status of one or more sockets.

public function select(object sockets_read, object sockets_write,
		object sockets_err, integer timeout = 0, integer timeout_micro = 0)
	sequence sockets_all

	if length(sockets_read) and socket(sockets_read) then
		sockets_read = { sockets_read }
	end if
	if length(sockets_write) and socket(sockets_write) then
		sockets_write = { sockets_write }
	end if
	if length(sockets_err) and socket(sockets_err) then
		sockets_err = { sockets_err }
	end if

	if equal(sockets_err, sockets_read) and equal(sockets_write, sockets_read) then
		sockets_all = sockets_read
	else
		sockets_all = stdseq:remove_dups(sockets_read & sockets_write & sockets_err, stdseq:RD_SORT)
	end if

	return machine_func(M_SOCK_SELECT, {
		sockets_read, sockets_write, sockets_err, sockets_all,
		timeout_micro, timeout
	})
end function

--****
-- === Data Transfer
--

--**
-- Sends data on a connected socket. Returns bytes sent (`>= 0`) or negative `ERR_*`.

public function send(socket sock, sequence data, atom flags = 0)
	return machine_func(M_SOCK_SEND, { sock, data, flags })
end function

--**
-- Receives data from a connected socket. Returns a sequence of bytes, `0` on EOF,
-- or a negative `ERR_*` code.

public function receive(socket sock, atom flags = 0)
	return machine_func(M_SOCK_RECV, { sock, flags })
end function

--**
-- Sends all bytes in `data` over a connected stream socket, looping over
-- partial writes until the entire sequence is sent or an error occurs.
--
-- Parameters:
--   # ##sock## : connected stream socket
--   # ##data## : byte sequence to send
--   # ##flags## : optional send flags (default `0`)
--
-- Returns:
--   Total bytes sent (`length(data)`) on success, or a negative `ERR_*` code
--   on failure (or `ERR_IO` if `send()` returns `0` before completion).

public function send_all(socket sock, sequence data, atom flags = 0)
	integer total = length(data)
	integer sent = 0
	while sent < total do
		integer n = send(sock, data[sent + 1 .. $], flags)
		if n < 0 then
			return n
		elsif n = 0 then
			return ERR_IO
		end if
		sent += n
	end while
	return sent
end function

--**
-- Receives exactly `count` bytes from a connected stream socket.
--
-- Parameters:
--   # ##sock## : connected stream socket
--   # ##count## : exact number of bytes to read (`>= 0`)
--   # ##flags## : optional receive flags (default `0`)
--
-- Returns:
--   A byte **sequence** of length `count` on success, `0` on premature EOF
--   (connection closed before `count` bytes arrived), or a negative `ERR_*`
--   code on error.

public function recv_exact(socket sock, integer count, atom flags = 0)
	if count <= 0 then
		return ""
	end if
	sequence buf = ""
	while length(buf) < count do
		object chunk = receive(sock, flags)
		if atom(chunk) then
			return chunk
		end if
		buf &= chunk
	end while
	return buf
end function

--**
-- Receives data from a connected stream socket until `delimiter` appears in
-- the accumulated buffer, `max_bytes` is reached, EOF occurs, or an error
-- happens.
--
-- Parameters:
--   # ##sock## : connected stream socket
--   # ##delimiter## : byte sequence marker to stop at (e.g. `"\r\n\r\n"`)
--   # ##max_bytes## : safety limit (`0` = unlimited, default `65536`)
--   # ##flags## : optional receive flags (default `0`)
--
-- Returns:
--   The accumulated byte **sequence** (including `delimiter` and any trailing
--   bytes already read in the same chunk), `0` if EOF occurred with no bytes
--   read, or a negative `ERR_*` code on error.

public function recv_until(socket sock, sequence delimiter, integer max_bytes = 65536, atom flags = 0)
	sequence buf = ""
	while length(delimiter) = 0 or match(delimiter, buf) = 0 do
		if max_bytes > 0 and length(buf) >= max_bytes then
			exit
		end if
		object chunk = receive(sock, flags)
		if atom(chunk) then
			if chunk = 0 and length(buf) > 0 then
				return buf
			end if
			return chunk
		end if
		buf &= chunk
	end while
	return buf
end function

--****
-- === Options & Local Endpoint
--

--**
-- Gets an integer socket option value. Returns the value on success or a negative `ERR_*` code.

public function get_option(socket sock, integer level, integer optname)
	return machine_func(M_SOCK_GETSOCKOPT, { sock, level, optname })
end function

--**
-- Sets an integer socket option value.
--
-- Returns:
--   `OK` (`0`) on success, or a negative `ERR_*` code on failure.
--   (Unlike deprecated `std/socket.e`, which returned `optval`.)

public function set_option(socket sock, integer level, integer optname, integer val)
	object r = machine_func(M_SOCK_SETSOCKOPT, { sock, level, optname, val })
	if atom(r) and r < 0 then
		return r
	end if
	return OK
end function

--**
-- Returns the local address and port bound to `sock` (`getsockname()`).
--
-- Returns:
--   `{ ip_string, port }` (with `port` in host byte order) on success,
--   or a negative `ERR_*` error code on failure.

public function local_address(socket sock)
	return machine_func(M_SOCK_GETSOCKNAME, { sock })
end function

--****
-- === Connection & Server Operations
--

public function connect(socket sock, sequence address, integer port = -1)
	object sock_data = common:parse_ip_address(address, port)
	return machine_func(M_SOCK_CONNECT_STACK, { sock, sock_data[1], sock_data[2] })
end function

public function bind(socket sock, sequence address, integer port = -1)
	object sock_data = common:parse_ip_address(address, port)
	return machine_func(M_SOCK_BIND_STACK, { sock, sock_data[1], sock_data[2] })
end function

public function listen(socket sock, integer backlog = 128)
	return machine_func(M_SOCK_LISTEN, { sock, backlog })
end function

public function accept(socket sock)
	return machine_func(M_SOCK_ACCEPT, { sock })
end function

--****
-- === UDP & IPv4 Multicast
--

--**
-- Sends a UDP datagram to `address` (optionally with `:PORT` or separate `port`).
-- Returns bytes sent (`>= 0`) or negative `ERR_*`.

public function send_to(socket sock, sequence data, sequence address,
		integer port = -1, atom flags = 0)
	object sock_data = common:parse_ip_address(address, port)
	return machine_func(M_SOCK_SENDTO, { sock, data, flags, sock_data[1], sock_data[2] })
end function

--**
-- Receives a UDP datagram.
--
-- Returns:
--   `{ client_ip, client_port, data }` (with `client_port` in **host byte order**)
--   on success, `0` if empty, or a negative `ERR_*` error code on failure.

public function receive_from(socket sock, atom flags = 0)
	return machine_func(M_SOCK_RECVFROM_HBO, { sock, flags })
end function

--**
-- Joins an IPv4 multicast group (`IP_ADD_MEMBERSHIP`).
--
-- Returns:
--   `OK` (`0`) on success, or a negative `ERR_*` error code on failure.

public function join_multicast_group(socket sock, sequence group_ip,
		sequence iface_ip = "0.0.0.0")
	return machine_func(M_SOCK_MULTICAST_GROUP, {
		sock, IP_ADD_MEMBERSHIP, group_ip, iface_ip
	})
end function

--**
-- Leaves an IPv4 multicast group (`IP_DROP_MEMBERSHIP`).
--
-- Returns:
--   `OK` (`0`) on success, or a negative `ERR_*` error code on failure.

public function leave_multicast_group(socket sock, sequence group_ip,
		sequence iface_ip = "0.0.0.0")
	return machine_func(M_SOCK_MULTICAST_GROUP, {
		sock, IP_DROP_MEMBERSHIP, group_ip, iface_ip
	})
end function

--**
-- Sets the IPv4 multicast TTL (`IP_MULTICAST_TTL`, 0..255).
--
-- Returns:
--   `OK` (`0`) on success, or a negative `ERR_*` error code on failure.

public function set_multicast_ttl(socket sock, integer ttl)
	if ttl < 0 or ttl > 255 then
		return ERR_INVAL
	end if
	return set_option(sock, IPPROTO_IP, IP_MULTICAST_TTL, ttl)
end function

--**
-- Enables (`1`) or disables (`0`) IPv4 multicast loopback (`IP_MULTICAST_LOOP`).
--
-- Returns:
--   `OK` (`0`) on success, or a negative `ERR_*` error code on failure.

public function set_multicast_loop(socket sock, integer enabled)
	return set_option(sock, IPPROTO_IP, IP_MULTICAST_LOOP, enabled != 0)
end function

--****
-- === Service Information
--

public function service_by_name(sequence name, object protocol = 0)
	return machine_func(M_SOCK_GETSERVBYNAME, { name, protocol })
end function

public function service_by_port(integer port, object protocol = 0)
	return machine_func(M_SOCK_GETSERVBYPORT, { port, protocol })
end function
