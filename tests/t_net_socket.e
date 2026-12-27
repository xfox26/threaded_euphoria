include std/unittest.e
include std/net/socket.e as ns

-- 1. Verify IPv4 multicast constants are exposed from backend
test_true("IPPROTO_IP defined", ns:IPPROTO_IP != ns:ESOCK_UNDEFINED_VALUE and ns:IPPROTO_IP != ns:ESOCK_UNKNOWN_FLAG)
test_true("IP_ADD_MEMBERSHIP defined", ns:IP_ADD_MEMBERSHIP != ns:ESOCK_UNDEFINED_VALUE and ns:IP_ADD_MEMBERSHIP != ns:ESOCK_UNKNOWN_FLAG)
test_true("IP_DROP_MEMBERSHIP defined", ns:IP_DROP_MEMBERSHIP != ns:ESOCK_UNDEFINED_VALUE and ns:IP_DROP_MEMBERSHIP != ns:ESOCK_UNKNOWN_FLAG)
test_true("IP_MULTICAST_TTL defined", ns:IP_MULTICAST_TTL != ns:ESOCK_UNDEFINED_VALUE and ns:IP_MULTICAST_TTL != ns:ESOCK_UNKNOWN_FLAG)
test_true("IP_MULTICAST_LOOP defined", ns:IP_MULTICAST_LOOP != ns:ESOCK_UNDEFINED_VALUE and ns:IP_MULTICAST_LOOP != ns:ESOCK_UNKNOWN_FLAG)
test_true("IP_MULTICAST_IF defined", ns:IP_MULTICAST_IF != ns:ESOCK_UNDEFINED_VALUE and ns:IP_MULTICAST_IF != ns:ESOCK_UNKNOWN_FLAG)

-- 2. UDP socket + SO_REUSEADDR (must return OK=0) + ephemeral bind
object s = ns:create(ns:AF_INET, ns:SOCK_DGRAM, 0)
test_true("create UDP socket", ns:socket(s))
test_equal("socket handle has no sockaddr_in ptr", 0, s[2])
test_equal("set_option SO_REUSEADDR returns OK", ns:OK, ns:set_option(s, ns:SOL_SOCKET, ns:SO_REUSEADDR, 1))
test_equal("bind invalid ip returns ERR_FAULT", ns:ERR_FAULT, ns:bind(s, "999.999.999.999", 0))
test_equal("connect invalid ip returns ERR_FAULT", ns:ERR_FAULT, ns:connect(s, "999.999.999.999", 53))
test_equal("bind ephemeral port", ns:OK, ns:bind(s, "0.0.0.0", 0))

-- 3. local_address() after bind
object la = ns:local_address(s)
test_true("local_address returns {ip, port}", sequence(la) and length(la) = 2)
if sequence(la) and length(la) = 2 then
	test_true("local_address ip is non-empty string", sequence(la[1]) and length(la[1]) >= 7)
	test_true("local_address port > 0", integer(la[2]) and la[2] > 0 and la[2] <= 65535)
end if

-- 4. Multicast group join, options, validation, leave
test_equal("join_multicast_group 224.0.0.251", ns:OK, ns:join_multicast_group(s, "224.0.0.251"))
test_equal("set_multicast_ttl 255", ns:OK, ns:set_multicast_ttl(s, 255))
test_equal("set_multicast_loop 1", ns:OK, ns:set_multicast_loop(s, 1))
test_equal("set_multicast_ttl out of range", ns:ERR_INVAL, ns:set_multicast_ttl(s, 256))
test_equal("leave_multicast_group 224.0.0.251", ns:OK, ns:leave_multicast_group(s, "224.0.0.251"))
test_true("join_multicast_group invalid ip fails", ns:join_multicast_group(s, "999.999.999.999") < 0)

test_equal("close multicast socket", ns:OK, ns:close(s))

-- 5. Loopback UDP send_to / receive_from verifies host byte order port
object recv_s = ns:create(ns:AF_INET, ns:SOCK_DGRAM, 0)
object send_s = ns:create(ns:AF_INET, ns:SOCK_DGRAM, 0)
test_equal("bind recv loopback", ns:OK, ns:bind(recv_s, "127.0.0.1", 0))
test_equal("bind send loopback", ns:OK, ns:bind(send_s, "127.0.0.1", 0))
object recv_addr = ns:local_address(recv_s)
object send_addr = ns:local_address(send_s)
test_true("send_to loopback", ns:send_to(send_s, "ping", "127.0.0.1", recv_addr[2]) = 4)
sequence sel = ns:select({ recv_s }, {}, {}, 2, 0)
test_true("select sees readable UDP socket", length(sel) = 1 and sel[1][ns:SELECT_IS_READABLE] = 1)
object pkt = ns:receive_from(recv_s, 0)
test_equal("receive_from returns host byte order port", { "127.0.0.1", send_addr[2], "ping" }, pkt)
test_equal("close recv_s", ns:OK, ns:close(recv_s))
test_equal("close send_s", ns:OK, ns:close(send_s))

-- 6. UDP connect("8.8.8.8", 53) + local_address() LAN IP detection
object probe = ns:create(ns:AF_INET, ns:SOCK_DGRAM, 0)
test_true("create probe UDP socket", ns:socket(probe))
integer rc = ns:connect(probe, "8.8.8.8", 53)
if rc = ns:OK then
	object pla = ns:local_address(probe)
	test_true("probe local_address valid", sequence(pla) and length(pla) = 2 and length(pla[1]) >= 7 and pla[2] > 0)
else
	-- Offline / no external route environments may legitimately return ERR_NETUNREACH
	test_true("probe connect offline error is negative", rc < 0)
end if
test_equal("close probe socket", ns:OK, ns:close(probe))

test_report()
