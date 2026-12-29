include std/unittest.e
include std/net/common.e
include std/net/dns.e as dns

ifdef not NO_INET then
	object _
	object check_ip = 0
	sequence check_ip_name

	_ = host_by_name("localhost")
	if sequence(_) then
		test_equal("host_by_name #1", 4, length(_))
		test_true("host_by_name #2", sequence(_[HOST_OFFICIAL_NAME]))
		test_true("host_by_name #3", sequence(_[HOST_ALIASES]))
		test_true("host_by_name #4", sequence(_[HOST_IPS]))
		test_true("host_by_name #5", length(_[HOST_IPS]) > 0)
		test_true("host_by_name #6", atom(_[HOST_TYPE]))

		check_ip_name = _[HOST_OFFICIAL_NAME]
		for i = 1 to length(_[HOST_IPS]) do
			test_true("host_by_name ipcheck", is_inetaddr(_[HOST_IPS][i]))

			-- get a valid ip for a later test on host_by_addr
			check_ip = _[HOST_IPS][i]
		end for
	else
		test_fail("host_by_name #1")
	end if

	if sequence(check_ip) then
		_ = host_by_addr(check_ip)
		if atom(_) then
			test_fail(sprintf("host_by_addr failed for '%s' - '%s'", {check_ip, check_ip_name}))
		else
			test_equal("host_by_addr #1", 4, length(_))
			test_true("host_by_addr #2", sequence(_[HOST_OFFICIAL_NAME]))
			test_true("host_by_addr #3", sequence(_[HOST_ALIASES]))
			test_true("host_by_addr #4", sequence(_[HOST_IPS]))
			test_true("host_by_addr #5", length(_[HOST_IPS]) > 0)
			test_true("host_by_addr #6", atom(_[HOST_TYPE]))
	
			for i = 1 to length(_[HOST_IPS]) do
				test_true("host_by_addr ipcheck", is_inetaddr(_[HOST_IPS][i]))
			end for
		end if
	else
		test_fail("host_by_addr not run due to failing host_by_name")
	end if

	-- Modern thread-safe getaddrinfo / resolve (IPv4 + IPv6)
	object gai = dns:getaddrinfo("localhost", 80)
	test_true("getaddrinfo returns sequence", sequence(gai))
	if sequence(gai) then
		test_true("getaddrinfo non-empty", length(gai) > 0)
		for i = 1 to length(gai) do
			test_equal("getaddrinfo entry len", 5, length(gai[i]))
			test_true("getaddrinfo valid ip", is_inetaddr(gai[i][ADDR_ADDRESS]))
		end for
	end if

	object ips = dns:resolve("localhost")
	test_true("resolve returns sequence", sequence(ips))
	if sequence(ips) then
		test_true("resolve non-empty", length(ips) > 0)
		for i = 1 to length(ips) do
			test_true("resolve valid ip", is_inetaddr(ips[i]))
		end for
	end if

elsedef
    puts(2, " WARNING: DNS tests were not run\n")
end ifdef

test_report()
