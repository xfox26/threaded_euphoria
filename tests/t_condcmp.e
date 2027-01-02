include std/unittest.e
include std/os.e

-- The following files all must be
-- changed when changing the patch version,
-- minor version or major version:
-- * 1. /source/version.h
-- * 2. /source/version_info.rc
-- * 3. /tests/t_condcmp.e
-- * 4. /tests/t_euphoria_info.e
-- * 5. /docs/language/branching.md (Euphoria MT Version Definitions)
-- * 6. /docs/release/ (Release notes)
-- * 7. /docs/docs.json (version + release notes)


ifdef hello then
    test_fail("not defined #1")
end ifdef

with define hello_
ifdef hello_ then
    test_pass("defined #1")
elsedef
    test_fail("defined #1")
end ifdef

without define hello_
ifdef hello then
    test_fail("undefine #1")
end ifdef

ifdef UNIX then
    if platform() >= 3 then
		test_pass("UNIX test")
	else
		test_fail("UNIX test")
	end if
end ifdef

ifdef OSX then
    test_equal("OSX test", 4, platform())
end ifdef

ifdef FREEBSD then
	test_equal("FREEBSD test", 8, platform())
end ifdef

ifdef LINUX then
	test_equal("LINUX test", 3, platform())
end ifdef

ifdef WINDOWS then
	test_equal("WINDOWS test", 2, platform())
end ifdef

ifdef EUMT_1_0_0 then
    test_pass("EUMT_1_0_0")
elsedef
    test_fail("EUMT_1_0_0")
end ifdef

ifdef EUMT_1_0 then
	test_pass("EUMT_1_0")
elsedef
	test_fail("EUMT_1_0")
end ifdef

ifdef EUMT_1 then
	test_pass("EUMT_1")
elsedef
	test_fail("EUMT_1")
end ifdef

ifdef EUMT then
	test_pass("EUMT")
elsedef
	test_fail("EUMT")
end ifdef

ifdef EU4_2 then
	test_fail("EU4_2 should not be defined in Euphoria MT 1.0.0")
elsedef
	test_pass("EU4_2 removed")
end ifdef

test_report()
