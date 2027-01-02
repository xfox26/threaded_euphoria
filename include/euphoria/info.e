--****
-- # Euphoria Information
--
-- Runtime version, platform, architecture, copyright, startup-time, and
-- include-path metadata for the executing Euphoria MT binary.
--
-- - **Namespace:** `info`
-- - **Include:** `include euphoria/info.e`
-- - **Thread-Safety:** Thread-safe (reads immutable build metadata captured at
--   process startup)
-- - **Platforms:** Linux, Windows, macOS, BSD
--
-- > [!NOTE]
-- > For compile-time version checks, use `ifdef EUMT`, `EUMT_1`, `EUMT_1_0`,
-- > or `EUMT_1_0_0`. Release builds of Euphoria MT 1.0.0 report
-- > `version_major() = 1`, `version_minor() = 0`, `version_patch() = 0`, and
-- > `version_tag() = "v1.0.0"`.

namespace info

constant M_EU_INFO=75

enum MAJ_VER, MIN_VER, PAT_VER, VER_TYPE, NODE, REVISION, REVISION_DATE, START_TIME, TAG

include std/dll.e
include std/machine.e

constant version_info = machine_func(M_EU_INFO, {})

--****
-- ## Build Type Constants

--**
-- `1` if this build is a development build (`version_type()` equals
-- `"development"`), otherwise `0`.
--
-- **See Also:**
-- `is_release`, `version_type()`
public constant is_developmental = equal(version_info[VER_TYPE], "development")

--**
-- `1` if this build is a release/non-development build, otherwise `0`.
--
-- **See Also:**
-- `is_developmental`, `version_type()`
public constant is_release = (is_developmental = 0)

--****
-- ## Compiled Platform Information

--**
-- Return the name of the target platform this Euphoria MT binary was built for.
--
-- Possible values: `"Windows"`, `"Linux"`, `"OS X"`, `"FreeBSD"`, `"OpenBSD"`,
-- `"NetBSD"`, or `"Unknown"`.
--
-- **Returns:**
-- `sequence` — Platform name string.
--
-- **See Also:**
-- `arch_bits()`, `platform()`
public function platform_name()
	ifdef WINDOWS then
		return "Windows"
	elsifdef LINUX then
		return "Linux"
	elsifdef OSX then
		return "OS X"
	elsifdef FREEBSD then
		return "FreeBSD"
	elsifdef OPENBSD then
		return "OpenBSD"
	elsifdef NETBSD then
		return "NetBSD"
	elsedef
		return "Unknown"
	end ifdef
end function

--**
-- Return the native pointer word size as a formatted string.
--
-- **Returns:**
-- `sequence` — `"64-bit"` or `"32-bit"` (computed as `8 * sizeof(C_POINTER)`).
--
-- **See Also:**
-- `platform_name()`, `sizeof()`
public function arch_bits()
	return sprintf( "%d-bit", 8 * sizeof( C_POINTER ) )
end function

--****
-- ## Numeric Version Information

--**
-- Return the packed integer version of the host Euphoria MT runtime.
--
-- Encoded as `(major * 10000) + (minor * 100) + patch`. For example,
-- Euphoria MT `1.0.0` returns `10000`, and `1.2.3` returns `10203`.
--
-- **Returns:**
-- `integer` — Packed version number.
--
-- **See Also:**
-- `version_major()`, `version_minor()`, `version_patch()`, `version_string()`
public function version()
	return (version_info[MAJ_VER] * 10000) +
		(version_info[MIN_VER] * 100) + 
		version_info[PAT_VER]
end function

--**
-- Return the major version number of the host Euphoria MT runtime.
--
-- **Returns:**
-- `integer` — Major version (e.g. `1` for Euphoria MT `1.0.0`).
--
-- **See Also:**
-- `version()`, `version_minor()`, `version_patch()`
public function version_major()
	return version_info[MAJ_VER]
end function

--**
-- Return the minor version number of the host Euphoria MT runtime.
--
-- **Returns:**
-- `integer` — Minor version (e.g. `0` for Euphoria MT `1.0.0`).
--
-- **See Also:**
-- `version()`, `version_major()`, `version_patch()`
public function version_minor()
	return version_info[MIN_VER]
end function

--**
-- Return the patch version number of the host Euphoria MT runtime.
--
-- **Returns:**
-- `integer` — Patch version (e.g. `0` for Euphoria MT `1.0.0`).
--
-- **See Also:**
-- `version()`, `version_major()`, `version_minor()`
public function version_patch()
	return version_info[PAT_VER]
end function

--**
-- Return the SCM commit hash (node ID) from which this binary was built.
--
-- **Parameters:**
-- - `full` (`integer`, default `0`): Nonzero to return the full node ID; `0` to
--   truncate to at most `n` characters.
-- - `n` (`integer`, default `12`): Maximum prefix length when `full` is `0`.
--
-- **Returns:**
-- `sequence` — SCM node identifier string.
--
-- **See Also:**
-- `version_revision()`, `version_date()`, `version_string()`
public function version_node(integer full = 0, integer n = 12)
	if full or length(version_info[NODE]) < n then
		return version_info[NODE]
	end if

	return version_info[NODE][1..n]
end function

--**
-- Return the SCM revision number recorded when this binary was built.
--
-- **Returns:**
-- `integer` — Revision counter from build metadata.
--
-- **See Also:**
-- `version_node()`, `version_date()`, `version_string()`
public function version_revision()
	return version_info[REVISION]
end function

--**
-- Return the UTC commit/build date string for this binary.
--
-- Returns `YYYY-MM-DD` for release builds when `full` is `0`, or
-- `YYYY-MM-DD HH:MM:SS` for development builds or when `full` is nonzero
-- (falling back to the raw string such as `"unknown"` if shorter than 10
-- characters).
--
-- **Parameters:**
-- - `full` (`integer`, default `0`): Nonzero to include the time component.
--
-- **Returns:**
-- `sequence` — UTC date (or timestamp) string.
--
-- **See Also:**
-- `version_node()`, `version_revision()`, `version_string()`
public function version_date(integer full = 0)
	--
	-- Date could be "unknown" if the version could not be determined in a very
	-- rare case. Thus, we also check for length here.
	--

	if full or is_developmental or length(version_info[REVISION_DATE]) < 10 then
		return version_info[REVISION_DATE]
	end if

	return version_info[REVISION_DATE][1..10]
end function

--****
-- ## String Version Information

--**
-- Return the build type string of the host Euphoria MT runtime.
--
-- Per `source/version.h`, development builds return `"development"`, standard
-- release builds (`EREL_TYPE == 1`) return `""`, and custom prerelease builds
-- return the stringified `EREL_TYPE` value (e.g. `"alpha 1"`, `"beta 2"`).
--
-- **Returns:**
-- `sequence` — Build type string.
--
-- **See Also:**
-- `is_developmental`, `is_release`, `version_string()`, `version_tag()`
public function version_type()
	return version_info[VER_TYPE]
end function

--**
-- Return a formatted human-readable version string.
--
-- Includes the revision number and full timestamp when `full` is nonzero or
-- when running a development build.
--
-- Example return values:
-- - `"1.0.0  (abcdef123456, 2027-01-01)"` (release build, `EREL_TYPE == 1`)
-- - `"1.0.0 development (1234:abcdef123456, 2027-01-01 12:00:00)"`
--
-- **Parameters:**
-- - `full` (`integer`, default `0`): Nonzero to force full revision/timestamp
--   output even on release builds.
--
-- **Returns:**
-- `sequence` — Formatted version string.
--
-- **See Also:**
-- `version_string_short()`, `version_string_long()`, `version_tag()`, `version_type()`
public function version_string(integer full = 0)
	if full or is_developmental then
		return sprintf("%d.%d.%d %s (%d:%s, %s)", {
			version_info[MAJ_VER],
			version_info[MIN_VER],
			version_info[PAT_VER],
			version_info[VER_TYPE],
			version_revision(),
			version_node(),
			version_date(full)
		})
	else
		return sprintf("%d.%d.%d %s (%s, %s)", {
			version_info[MAJ_VER],
			version_info[MIN_VER],
			version_info[PAT_VER],
			version_info[VER_TYPE],
			version_node(),
			version_date(full)
		})
	end if
end function

--**
-- Return the short `major.minor.patch` version string.
--
-- Example: `"1.0.0"`.
--
-- **Returns:**
-- `sequence` — Version string formatted as `"%d.%d.%d"`.
--
-- **See Also:**
-- `version_string()`, `version_string_long()`, `version_tag()`
public function version_string_short()
	return sprintf("%d.%d.%d", version_info[MAJ_VER..PAT_VER])
end function

--**
-- Return the release tag string of the host Euphoria MT build.
--
-- Normalizes the embedded git tag to begin with `'v'` (e.g. `"v1.0.0"`),
-- falling back to `"v" & version_string_short()` when no tag metadata is
-- present.
--
-- **Returns:**
-- `sequence` — Tag string such as `"v1.0.0"`.
--
-- **See Also:**
-- `version_string()`, `version_string_short()`, `euphoria_copyright()`
public function version_tag()
	if length(version_info) >= TAG and sequence(version_info[TAG]) and length(version_info[TAG]) > 0 then
		sequence t = version_info[TAG]
		if t[1] = 'v' or t[1] = 'V' then
			return t
		end if
		return "v" & t
	end if
	return "v" & version_string_short()
end function

--**
-- Return the full version string including platform name and architecture width.
--
-- Example: `"1.0.0 development (1234:abcdef123456, 2027-01-01 12:00:00) for Linux 64-bit"`.
--
-- **Parameters:**
-- - `full` (`integer`, default `0`): Nonzero to force full revision/timestamp
--   output even on release builds.
--
-- **Returns:**
-- `sequence` — Long version string with platform and bitness.
--
-- **See Also:**
-- `version_string()`, `platform_name()`, `arch_bits()`
public function version_string_long(integer full = 0)
	return version_string(full) & " for " & platform_name() & " " & arch_bits()
end function

--****
-- ## Copyright Information

--**
-- Return the product title and copyright notice for Euphoria MT.
--
-- **Returns:**
-- `sequence` — Two-element `{product_name, copyright_text}` sequence, where
-- `product_name` begins with `"Euphoria MT v1.0.0 (...)"`.
--
-- **Example:**
-- ```euphoria
-- include euphoria/info.e
--
-- sequence cr = euphoria_copyright()
-- puts(1, cr[1] & "\n" & cr[2] & "\n")
-- ```
--
-- **See Also:**
-- `pcre_copyright()`, `all_copyrights()`, `version_tag()`
public function euphoria_copyright()
	return {
		"Euphoria MT " & version_tag() & " (" & version_string_long() & ")",
		`
________
		Copyright (c) 2026-2027 by Euphoria MT.
		Copyright (c) 2007-2024 by OpenEuphoria Group.
		Copyright (c) 1993-2006 by Rapid Deployment Software.
		All Rights Reserved.
		`
	}
end function

--**
-- Get the copyright statement for PCRE.
--
-- **Returns:**
--   A **sequence**, containing 2 sequences: product name and copyright message.
--
-- **See Also:**
--   `euphoria_copyright()`
--
public function pcre_copyright()
	return {
		"PCRE v8.10",
		`
________Copyright (c) 1997-2010 University of Cambridge
		All Rights Reserved
		`
	}
end function

--**
-- Get all copyrights associated with this version of Euphoria.
--
-- **Returns:**
--   A **sequence**, of product names and copyright messages.
-- ```euphoria
-- {
--     { ProductName, CopyrightMessage },
--     { ProductName, CopyrightMessage },
--     ...
-- }
-- ```
--
public function all_copyrights()
	return {
		euphoria_copyright(),
		pcre_copyright()
	}
end function

--****
-- ## Timing Information

--**
-- Return the timestamp recorded when the Euphoria MT runtime started.
--
-- Captured before the entry script is opened, parsed, or executed, making it
-- useful for measuring total startup-to-ready elapsed time.
--
-- **Returns:**
-- `atom` — Runtime start time (same epoch basis as `time()`).
--
-- **See Also:**
-- `time()`
public function start_time()
	return version_info[START_TIME]
end function

--****
-- ## Configuration Information

--**
-- Return the list of include search paths in the order they are searched.
--
-- The search order is:
-- 1. Current directory / directory of the including file (for relative includes)
-- 2. Paths configured in `eu.cfg`
-- 3. Paths supplied via `-i` command-line switches
-- 4. Directories listed in the `EUINC` environment variable
-- 5. Default installation include path (legacy `EUDIR` fallback when set)
--
-- On Windows, paths containing accented characters may not yet be validated
-- for OEM code-page conversion. Passing a nonzero `convert` appends those
-- converted entries at the end of the returned list.
--
-- **Parameters:**
-- - `convert` (`integer`): Nonzero to append unvalidated OEM-converted path
--   entries on Windows; ignored on Unix.
--
-- **Returns:**
-- `sequence` — Sequence of include directory path strings in search order.
--
-- > [!NOTE]
-- > Relative include paths are resolved relative to the file containing the
-- > `include` statement before falling back to `include_paths()`.
--
-- **Example:**
-- ```euphoria
-- sequence s = include_paths(0)
-- -- s might contain:
-- -- {
-- --     "/usr/local/share/euphoria/include",
-- --     "./include",
-- --     "../include"
-- -- }
-- ```
--
-- **See Also:**
-- `option_switches()`, `euphoria/keywords.e`
-- <built-in> function include_paths(integer convert)
