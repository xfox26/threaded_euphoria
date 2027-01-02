--****
-- # Modern Sockets
--
-- Cross-platform TCP and UDP socket library with IPv4 multicast helpers and
-- local endpoint inspection (`local_address()`).
--
-- - **Namespace:** `socket`
-- - **Include:** `include std/net/socket.e`
-- - **Thread-Safety:** Thread-safe (intentionally thread-agnostic; independent sockets may be used concurrently across OS threads)
-- - **Platforms:** Linux, Windows, macOS, BSD, ARM
--
-- > [!IMPORTANT]
-- > This module is intentionally **thread-agnostic**: it never spawns hidden
-- > threads internally, leaving concurrency (`std/thread.e`, `std/task.e`, or
-- > `select()`) to the caller.
-- >
-- > Socket handles are `{ fd, 0 }` with **no** heap-allocated `sockaddr_in` and
-- > **no** `delete_routine()`: `connect()` and `bind()` use stack-local
-- > addresses, eliminating the cross-thread `sockaddr_in` use-after-free /
-- > double-free risk of deprecated `std/socket.e`. **Callers must explicitly
-- > call `close(sock)`** when finished to avoid leaking OS descriptors.
--
-- Key improvements over deprecated `std/socket.e` (`namespace sockets`):
-- - `namespace socket` (singular) avoids collisions with legacy code.
-- - `set_option()` consistently returns `OK` (`0`) or a negative `ERR_*` code.
-- - `receive_from()` returns the peer port in **host byte order**.
-- - Adds IPv4 multicast helpers (`join_multicast_group()`,
--   `leave_multicast_group()`, `set_multicast_ttl()`, `set_multicast_loop()`)
--   and `local_address()`.
-- - Adds stream framing helpers `send_all()`, `recv_exact()`, and `recv_until()`.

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
-- ## Error Information

--**
-- Return the last socket error code on the calling thread.
--
-- **Returns:**
-- `integer` — `OK` (`0`) or one of the negative `ERR_*` constants.
--
-- **See Also:**
-- `OK`, `ERR_AGAIN`, `ERR_WOULDBLOCK`, `ERR_CONNRESET`
public function error_code()
	return machine_func(M_SOCK_ERROR_CODE, {})
end function

--**
-- Socket status and negative error code constants.
public constant
	--** No error occurred.
	OK = 0,
	--** Permission denied (e.g. broadcast without `SO_BROADCAST`).
	ERR_ACCESS = -1,
	--** Address is already in use.
	ERR_ADDRINUSE = -2,
	--** Requested address is not available locally.
	ERR_ADDRNOTAVAIL = -3,
	--** Address family not supported by protocol.
	ERR_AFNOSUPPORT = -4,
	--** Resource temporarily unavailable; try again.
	ERR_AGAIN = -5,
	--** Operation already in progress.
	ERR_ALREADY = -6,
	--** Connection aborted by local software.
	ERR_CONNABORTED = -7,
	--** Connection refused by remote peer.
	ERR_CONNREFUSED = -8,
	--** Connection reset by remote peer.
	ERR_CONNRESET = -9,
	--** Destination address required.
	ERR_DESTADDRREQ = -10,
	--** Invalid address or internal fault.
	ERR_FAULT = -11,
	--** No route to host.
	ERR_HOSTUNREACH = -12,
	--** Non-blocking operation is in progress.
	ERR_INPROGRESS = -13,
	--** Blocking call was interrupted.
	ERR_INTR = -14,
	--** Invalid argument or call sequence.
	ERR_INVAL = -15,
	--** Input/output error (also returned by `send_all()` on unexpected zero write).
	ERR_IO = -16,
	--** Socket is already connected.
	ERR_ISCONN = -17,
	--** Empty pathname for Unix domain socket.
	ERR_ISDIR = -18,
	--** Too many symbolic links encountered.
	ERR_LOOP = -19,
	--** Too many open files / process limit reached.
	ERR_MFILE = -20,
	--** Message too long for socket buffer.
	ERR_MSGSIZE = -21,
	--** Pathname exceeds OS maximum length.
	ERR_NAMETOOLONG = -22,
	--** Network subsystem is down.
	ERR_NETDOWN = -23,
	--** Network dropped connection on reset.
	ERR_NETRESET = -24,
	--** Network is unreachable.
	ERR_NETUNREACH = -25,
	--** System file table overflow.
	ERR_NFILE = -26,
	--** No buffer space available.
	ERR_NOBUFS = -27,
	--** Named Unix domain socket does not exist.
	ERR_NOENT = -28,
	--** Socket is not connected.
	ERR_NOTCONN = -29,
	--** Path prefix component is not a directory.
	ERR_NOTDIR = -30,
	--** Windows Sockets subsystem not initialized.
	ERR_NOTINITIALISED = -31,
	--** Descriptor is not a socket.
	ERR_NOTSOCK = -32,
	--** Operation not supported on this socket type.
	ERR_OPNOTSUPP = -33,
	--** Protocol not supported.
	ERR_PROTONOSUPPORT = -34,
	--** Protocol is wrong type for socket.
	ERR_PROTOTYPE = -35,
	--** Read-only file system.
	ERR_ROFS = -36,
	--** Socket has already been shut down.
	ERR_SHUTDOWN = -37,
	--** Socket type not supported.
	ERR_SOCKTNOSUPPORT = -38,
	--** Connection or operation timed out.
	ERR_TIMEDOUT = -39,
	--** Operation would block on a non-blocking socket.
	ERR_WOULDBLOCK = -40

--****
-- ## Socket Backend Constants

--**
-- Backend sentinel and table-selector constants passed to `info()`.
public constant
	--** Returned by `info()` when an OS constant is undefined on the host platform.
	ESOCK_UNDEFINED_VALUE = -9999,
	--** Returned by `info()` when a flag index is unrecognized.
	ESOCK_UNKNOWN_FLAG    = -9998,
	--** Query address family table in `info()`.
	ESOCK_TYPE_AF         = 1,
	--** Query socket type table in `info()`.
	ESOCK_TYPE_TYPE       = 2,
	--** Query socket option table in `info()`.
	ESOCK_TYPE_OPTION     = 3,
	--** Query IPv4 protocol/multicast option table in `info()`.
	ESOCK_TYPE_IP_OPTION  = 4

--****
-- ## Socket Type Euphoria Constants

--**
-- Platform-independent table indices for `info(ESOCK_TYPE_AF)` and `info(ESOCK_TYPE_TYPE)`.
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
-- ## Address Family and Socket Type Constants

--**
-- Return OS-specific constant tables from the socket backend.
--
-- **Parameters:**
-- - `Type` (`integer`): One of `ESOCK_TYPE_AF`, `ESOCK_TYPE_TYPE`,
--   `ESOCK_TYPE_OPTION`, or `ESOCK_TYPE_IP_OPTION`.
--
-- **Returns:**
-- `object` — A `sequence` of OS constant values, or a negative error code.
--
-- **See Also:**
-- `ESOCK_TYPE_AF`, `ESOCK_TYPE_TYPE`, `ESOCK_TYPE_OPTION`, `ESOCK_TYPE_IP_OPTION`
public function info(integer Type)
	return machine_func(M_SOCK_INFO, Type)
end function

sequence sockinfo = info(ESOCK_TYPE_AF)
--**
-- OS-specific address family constants passed to `create()`.
public constant
	--** Unspecified address family (dual-stack queries).
	AF_UNSPEC    = sockinfo[EAF_UNSPEC],
	--** Unix domain local socket.
	AF_UNIX      = sockinfo[EAF_UNIX],
	--** IPv4 Internet protocols.
	AF_INET      = sockinfo[EAF_INET],
	--** IPv6 Internet protocols.
	AF_INET6     = sockinfo[EAF_INET6],
	--** AppleTalk protocol family.
	AF_APPLETALK = sockinfo[EAF_APPLETALK],
	--** Bluetooth protocol family (Windows).
	AF_BTH       = sockinfo[EAF_BTH]

sockinfo = info(ESOCK_TYPE_TYPE)
--**
-- OS-specific socket type constants passed to `create()`.
public constant
	--** Reliable, ordered, connection-based byte stream (TCP).
	SOCK_STREAM    = sockinfo[ESOCK_STREAM],
	--** Connectionless datagrams (UDP).
	SOCK_DGRAM     = sockinfo[ESOCK_DGRAM],
	--** Raw network protocol access.
	SOCK_RAW       = sockinfo[ESOCK_RAW],
	--** Reliable datagram message layer.
	SOCK_RDM       = sockinfo[ESOCK_RDM],
	--** Sequenced packet stream.
	SOCK_SEQPACKET = sockinfo[ESOCK_SEQPACKET]

--****
-- ## Select Accessor Constants

--**
-- Field indices into each entry returned by `select()`.
public enum
	--** The socket handle.
	SELECT_SOCKET,
	--** `1` if readable, `0` otherwise.
	SELECT_IS_READABLE,
	--** `1` if writable, `0` otherwise.
	SELECT_IS_WRITABLE,
	--** `1` if in an error state, `0` otherwise.
	SELECT_IS_ERROR

--****
-- ## Shutdown Options

--**
-- Shutdown mode constants passed to `shutdown()`.
public constant
	--** Stop sending data.
	SD_SEND    = 0,
	--** Stop receiving data.
	SD_RECEIVE = 1,
	--** Stop both sending and receiving data.
	SD_BOTH    = 2

--****
-- ### Socket Options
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
--**
-- OS-specific socket option level and option name constants for `get_option()` / `set_option()`.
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
-- ## IPv4 Protocol & Multicast Options

constant
	EIPPROTO_IP        = 1,
	EIP_ADD_MEMBERSHIP = 2,
	EIP_DROP_MEMBERSHIP = 3,
	EIP_MULTICAST_TTL  = 4,
	EIP_MULTICAST_LOOP = 5,
	EIP_MULTICAST_IF   = 6

sockinfo = info(ESOCK_TYPE_IP_OPTION)
--**
-- IPv4 protocol level and multicast option constants (`IPPROTO_IP`, `IP_ADD_MEMBERSHIP`, etc.).
public constant
	IPPROTO_IP         = sockinfo[EIPPROTO_IP],
	IP_ADD_MEMBERSHIP  = sockinfo[EIP_ADD_MEMBERSHIP],
	IP_DROP_MEMBERSHIP = sockinfo[EIP_DROP_MEMBERSHIP],
	IP_MULTICAST_TTL   = sockinfo[EIP_MULTICAST_TTL],
	IP_MULTICAST_LOOP  = sockinfo[EIP_MULTICAST_LOOP],
	IP_MULTICAST_IF    = sockinfo[EIP_MULTICAST_IF]

--****
-- ## Send Flags

--**
-- Bitmask flags passed to `send()`, `receive()`, `send_to()`, and `receive_from()`.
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
-- ## Socket Type & Lifecycle

--**
-- Internal indices for the 2-element `socket` handle `{ fd, 0 }`.
export enum
	SOCKET_SOCKET,
	SOCKET_SOCKADDR_IN

--**
-- Type guard matching a 2-element socket handle `{ fd, 0 }`.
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
-- Create a new socket handle `{ fd, 0 }` with no heap-allocated `sockaddr_in`.
--
-- **Parameters:**
-- - `family` (`integer`): Address family (`AF_INET`, `AF_INET6`, `AF_UNIX`, etc.).
-- - `sock_type` (`integer`): Socket type (`SOCK_STREAM`, `SOCK_DGRAM`, etc.).
-- - `protocol` (`integer`, default `0`): Protocol identifier (`0` picks the default).
--
-- **Returns:**
-- `object` — A valid `socket` handle on success, or a negative `ERR_*` integer on failure.
--
-- > [!IMPORTANT]
-- > Handles have **no** `delete_routine()`: always call `close(sock)` explicitly
-- > when finished to avoid leaking OS file descriptors / Winsock handles.
--
-- **See Also:**
-- `close()`, `connect()`, `bind()`, `listen()`, `accept()`, `AF_INET`, `SOCK_STREAM`, `SOCK_DGRAM`
public function create(integer family, integer sock_type, integer protocol = 0)
	return machine_func(M_SOCK_SOCKET_NOSTRUCT, { family, sock_type, protocol })
end function

--**
-- Close a socket descriptor.
--
-- **Parameters:**
-- - `sock` (`socket`): Socket handle to close.
--
-- **Returns:**
-- `integer` — `OK` (`0`) on success, or a negative `ERR_*` code on failure.
--
-- **See Also:**
-- `create()`, `shutdown()`
public function close(socket sock)
	return machine_func(M_SOCK_CLOSE, { sock })
end function

--**
-- Shut down part or all of a full-duplex socket connection.
--
-- **Parameters:**
-- - `sock` (`socket`): Socket handle to shut down.
-- - `method` (`atom`, default `SD_BOTH`): One of `SD_SEND`, `SD_RECEIVE`, or `SD_BOTH`.
--
-- **Returns:**
-- `integer` — `OK` (`0`) on success, or a negative `ERR_*` code on failure.
--
-- **See Also:**
-- `close()`, `SD_SEND`, `SD_RECEIVE`, `SD_BOTH`
public function shutdown(socket sock, atom method = SD_BOTH)
	return machine_func(M_SOCK_SHUTDOWN, { sock, method })
end function

--**
-- Query readability, writability, and error status of one or more sockets.
--
-- **Parameters:**
-- - `sockets_read` (`object`): Single `socket`, sequence of sockets, or `{}`.
-- - `sockets_write` (`object`): Single `socket`, sequence of sockets, or `{}`.
-- - `sockets_err` (`object`): Single `socket`, sequence of sockets, or `{}`.
-- - `timeout` (`integer`, default `0`): Timeout seconds.
-- - `timeout_micro` (`integer`, default `0`): Timeout microseconds.
--
-- **Returns:**
-- `object` — A `sequence` of `{ sock, is_readable, is_writable, is_error }`
-- entries indexed by `SELECT_SOCKET`, `SELECT_IS_READABLE`, `SELECT_IS_WRITABLE`,
-- and `SELECT_IS_ERROR`, or a negative `ERR_*` code on error.
--
-- **See Also:**
-- `SELECT_SOCKET`, `SELECT_IS_READABLE`, `SELECT_IS_WRITABLE`, `SELECT_IS_ERROR`, `receive()`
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
-- ## Data Transfer

--**
-- Send bytes on a connected socket.
--
-- **Parameters:**
-- - `sock` (`socket`): Connected socket handle.
-- - `data` (`sequence`): Byte sequence to transmit.
-- - `flags` (`atom`, default `0`): Optional `MSG_*` bitmask.
--
-- **Returns:**
-- `integer` — Number of bytes sent (`>= 0`), or a negative `ERR_*` code.
--
-- **See Also:**
-- `send_all()`, `receive()`, `MSG_NOSIGNAL`
public function send(socket sock, sequence data, atom flags = 0)
	return machine_func(M_SOCK_SEND, { sock, data, flags })
end function

--**
-- Receive bytes from a connected socket.
--
-- **Parameters:**
-- - `sock` (`socket`): Connected socket handle.
-- - `flags` (`atom`, default `0`): Optional `MSG_*` bitmask.
--
-- **Returns:**
-- `object` — A byte `sequence` on success, `0` on graceful EOF, or a negative
-- `ERR_*` code on error.
--
-- **See Also:**
-- `recv_exact()`, `recv_until()`, `send()`, `select()`
public function receive(socket sock, atom flags = 0)
	return machine_func(M_SOCK_RECV, { sock, flags })
end function

--**
-- Sends all bytes in `data` over a connected stream socket, looping over
-- partial writes until the entire sequence is sent or an error occurs.
--
-- **Parameters:**
-- - `sock`: connected stream socket
-- - `data`: byte sequence to send
-- - `flags`: optional send flags (default `0`)
--
-- **Returns:**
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
-- **Parameters:**
-- - `sock`: connected stream socket
-- - `count`: exact number of bytes to read (`>= 0`)
-- - `flags`: optional receive flags (default `0`)
--
-- **Returns:**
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
-- **Parameters:**
-- - `sock`: connected stream socket
-- - `delimiter`: byte sequence marker to stop at (e.g. `"\r\n\r\n"`)
-- - `max_bytes`: safety limit (`0` = unlimited, default `65536`)
-- - `flags`: optional receive flags (default `0`)
--
-- **Returns:**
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
-- ## Options & Local Endpoint

--**
-- Get an integer socket option value (`getsockopt()`).
--
-- **Parameters:**
-- - `sock` (`socket`): Socket handle.
-- - `level` (`integer`): Option level (e.g. `SOL_SOCKET`, `IPPROTO_IP`).
-- - `optname` (`integer`): Option identifier (e.g. `SO_REUSEADDR`).
--
-- **Returns:**
-- `object` — Option value on success, or a negative `ERR_*` code on failure.
--
-- **See Also:**
-- `set_option()`, `SOL_SOCKET`, `local_address()`
public function get_option(socket sock, integer level, integer optname)
	return machine_func(M_SOCK_GETSOCKOPT, { sock, level, optname })
end function

--**
-- Set an integer socket option value (`setsockopt()`).
--
-- **Parameters:**
-- - `sock` (`socket`): Socket handle.
-- - `level` (`integer`): Option level (e.g. `SOL_SOCKET`, `IPPROTO_IP`).
-- - `optname` (`integer`): Option identifier (e.g. `SO_REUSEADDR`).
-- - `val` (`integer`): New integer value for the option.
--
-- **Returns:**
-- `integer` — `OK` (`0`) on success, or a negative `ERR_*` code on failure
-- (unlike deprecated `std/socket.e`, which returned `val`).
--
-- **See Also:**
-- `get_option()`, `SOL_SOCKET`, `set_multicast_ttl()`, `set_multicast_loop()`
public function set_option(socket sock, integer level, integer optname, integer val)
	object r = machine_func(M_SOCK_SETSOCKOPT, { sock, level, optname, val })
	if atom(r) and r < 0 then
		return r
	end if
	return OK
end function

--**
-- Return the local IP address and port bound to `sock` (`getsockname()`).
--
-- **Parameters:**
-- - `sock` (`socket`): Bound or connected socket handle.
--
-- **Returns:**
-- `object` — `{ ip_string, port }` (with `port` in **host byte order**) on
-- success, or a negative `ERR_*` error code on failure.
--
-- **See Also:**
-- `bind()`, `connect()`, `accept()`
public function local_address(socket sock)
	return machine_func(M_SOCK_GETSOCKNAME, { sock })
end function

--****
-- ## Connection & Server Operations

--**
-- Connect `sock` to a remote endpoint using a stack-local address structure.
--
-- **Parameters:**
-- - `sock` (`socket`): Socket handle created by `create()`.
-- - `address` (`sequence`): Remote IP address (optionally with `:PORT`, e.g.
--   `"127.0.0.1:8080"` or `"[::1]:8080"`).
-- - `port` (`integer`, default `-1`): Override port (`0..65535`). If omitted,
--   parsed from `address` (defaults to `80`).
--
-- **Returns:**
-- `integer` — `OK` (`0`) on success, or a negative `ERR_*` code on failure.
--
-- **See Also:**
-- `create()`, `close()`, `send_all()`, `recv_until()`, `std/net/common.e`
public function connect(socket sock, sequence address, integer port = -1)
	object sock_data = common:parse_ip_address(address, port)
	return machine_func(M_SOCK_CONNECT_STACK, { sock, sock_data[1], sock_data[2] })
end function

--**
-- Bind `sock` to a local IP address and port using a stack-local address structure.
--
-- **Parameters:**
-- - `sock` (`socket`): Socket handle created by `create()`.
-- - `address` (`sequence`): Local IP address (optionally with `:PORT`). Use
--   `"0.0.0.0"` to bind all IPv4 interfaces or `"::"` for IPv6.
-- - `port` (`integer`, default `-1`): Override port (`0` requests an ephemeral
--   OS-assigned port, inspectable via `local_address()`).
--
-- **Returns:**
-- `integer` — `OK` (`0`) on success, or a negative `ERR_*` code on failure.
--
-- **See Also:**
-- `listen()`, `accept()`, `local_address()`, `SO_REUSEADDR`
public function bind(socket sock, sequence address, integer port = -1)
	object sock_data = common:parse_ip_address(address, port)
	return machine_func(M_SOCK_BIND_STACK, { sock, sock_data[1], sock_data[2] })
end function

--**
-- Mark a bound stream socket as passive to accept incoming connections.
--
-- **Parameters:**
-- - `sock` (`socket`): Bound `SOCK_STREAM` socket handle.
-- - `backlog` (`integer`, default `128`): Maximum pending connection queue length.
--
-- **Returns:**
-- `integer` — `OK` (`0`) on success, or a negative `ERR_*` code on failure.
--
-- **See Also:**
-- `bind()`, `accept()`, `close()`
public function listen(socket sock, integer backlog = 128)
	return machine_func(M_SOCK_LISTEN, { sock, backlog })
end function

--**
-- Accept an incoming connection on a listening stream socket.
--
-- **Parameters:**
-- - `sock` (`socket`): Listening `SOCK_STREAM` socket handle.
--
-- **Returns:**
-- `object` — `{ client_socket, client_ip_address }` on success, or a negative
-- `ERR_*` code on failure.
--
-- > [!IMPORTANT]
-- > Remember to call `close(client_socket)` when done with each accepted client.
--
-- **See Also:**
-- `listen()`, `bind()`, `close()`, `local_address()`
public function accept(socket sock)
	return machine_func(M_SOCK_ACCEPT, { sock })
end function

--****
-- ## UDP & IPv4 Multicast

--**
-- Send a UDP datagram to `address` (optionally with `:PORT` or separate `port`).
--
-- **Parameters:**
-- - `sock` (`socket`): `SOCK_DGRAM` socket handle.
-- - `data` (`sequence`): Datagram payload bytes.
-- - `address` (`sequence`): Destination IP address (optionally with `:PORT`).
-- - `port` (`integer`, default `-1`): Optional override port (`0..65535`).
-- - `flags` (`atom`, default `0`): Optional `MSG_*` bitmask.
--
-- **Returns:**
-- `integer` — Bytes sent (`>= 0`), or a negative `ERR_*` code on failure.
--
-- **See Also:**
-- `receive_from()`, `join_multicast_group()`, `set_multicast_ttl()`
public function send_to(socket sock, sequence data, sequence address,
		integer port = -1, atom flags = 0)
	object sock_data = common:parse_ip_address(address, port)
	return machine_func(M_SOCK_SENDTO, { sock, data, flags, sock_data[1], sock_data[2] })
end function

--**
-- Receive a UDP datagram with peer port in **host byte order**.
--
-- **Parameters:**
-- - `sock` (`socket`): Bound `SOCK_DGRAM` socket handle.
-- - `flags` (`atom`, default `0`): Optional `MSG_*` bitmask.
--
-- **Returns:**
-- `object` — `{ client_ip, client_port, data }` (with `client_port` in **host
-- byte order**) on success, `0` if empty, or a negative `ERR_*` code on failure.
--
-- **See Also:**
-- `send_to()`, `join_multicast_group()`
public function receive_from(socket sock, atom flags = 0)
	return machine_func(M_SOCK_RECVFROM_HBO, { sock, flags })
end function

--**
-- Join an IPv4 multicast group (`IP_ADD_MEMBERSHIP`).
--
-- **Parameters:**
-- - `sock` (`socket`): `SOCK_DGRAM` socket handle.
-- - `group_ip` (`sequence`): Multicast group IPv4 address (e.g. `"224.0.0.251"`).
-- - `iface_ip` (`sequence`, default `"0.0.0.0"`): Local interface IPv4 address.
--
-- **Returns:**
-- `integer` — `OK` (`0`) on success, or a negative `ERR_*` code on failure.
--
-- **See Also:**
-- `leave_multicast_group()`, `set_multicast_ttl()`, `set_multicast_loop()`, `IP_ADD_MEMBERSHIP`
public function join_multicast_group(socket sock, sequence group_ip,
		sequence iface_ip = "0.0.0.0")
	return machine_func(M_SOCK_MULTICAST_GROUP, {
		sock, IP_ADD_MEMBERSHIP, group_ip, iface_ip
	})
end function

--**
-- Leave an IPv4 multicast group (`IP_DROP_MEMBERSHIP`).
--
-- **Parameters:**
-- - `sock` (`socket`): `SOCK_DGRAM` socket handle.
-- - `group_ip` (`sequence`): Multicast group IPv4 address.
-- - `iface_ip` (`sequence`, default `"0.0.0.0"`): Local interface IPv4 address.
--
-- **Returns:**
-- `integer` — `OK` (`0`) on success, or a negative `ERR_*` code on failure.
--
-- **See Also:**
-- `join_multicast_group()`, `IP_DROP_MEMBERSHIP`
public function leave_multicast_group(socket sock, sequence group_ip,
		sequence iface_ip = "0.0.0.0")
	return machine_func(M_SOCK_MULTICAST_GROUP, {
		sock, IP_DROP_MEMBERSHIP, group_ip, iface_ip
	})
end function

--**
-- Set the IPv4 multicast hop limit (`IP_MULTICAST_TTL`, `0..255`).
--
-- **Parameters:**
-- - `sock` (`socket`): `SOCK_DGRAM` socket handle.
-- - `ttl` (`integer`): Time-to-live hop count (`0..255`).
--
-- **Returns:**
-- `integer` — `OK` (`0`) on success, `ERR_INVAL` if out of range, or a negative
-- `ERR_*` code on failure.
--
-- **See Also:**
-- `set_multicast_loop()`, `join_multicast_group()`, `IP_MULTICAST_TTL`
public function set_multicast_ttl(socket sock, integer ttl)
	if ttl < 0 or ttl > 255 then
		return ERR_INVAL
	end if
	return set_option(sock, IPPROTO_IP, IP_MULTICAST_TTL, ttl)
end function

--**
-- Enable (`1`) or disable (`0`) IPv4 multicast loopback (`IP_MULTICAST_LOOP`).
--
-- **Parameters:**
-- - `sock` (`socket`): `SOCK_DGRAM` socket handle.
-- - `enabled` (`integer`): Non-zero to receive locally sent multicast packets.
--
-- **Returns:**
-- `integer` — `OK` (`0`) on success, or a negative `ERR_*` code on failure.
--
-- **See Also:**
-- `set_multicast_ttl()`, `join_multicast_group()`, `IP_MULTICAST_LOOP`
public function set_multicast_loop(socket sock, integer enabled)
	return set_option(sock, IPPROTO_IP, IP_MULTICAST_LOOP, enabled != 0)
end function

--****
-- ## Service Information

--**
-- Look up network service information by service name (`getservbyname()`).
--
-- **Parameters:**
-- - `name` (`sequence`): Service name (e.g. `"http"`).
-- - `protocol` (`object`, default `0`): Optional protocol filter (e.g. `"tcp"`).
--
-- **Returns:**
-- `object` — `{ official_name, protocol, port }` on success, or an error atom.
--
-- **See Also:**
-- `service_by_port()`, `std/net/dns.e`
public function service_by_name(sequence name, object protocol = 0)
	return machine_func(M_SOCK_GETSERVBYNAME, { name, protocol })
end function

--**
-- Look up network service information by port number (`getservbyport()`).
--
-- **Parameters:**
-- - `port` (`integer`): Service port number (e.g. `80`).
-- - `protocol` (`object`, default `0`): Optional protocol filter (e.g. `"tcp"`).
--
-- **Returns:**
-- `object` — `{ official_name, protocol, port }` on success, or an error atom.
--
-- **See Also:**
-- `service_by_name()`, `std/net/dns.e`
public function service_by_port(integer port, object protocol = 0)
	return machine_func(M_SOCK_GETSERVBYPORT, { port, protocol })
end function
