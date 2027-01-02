--****
-- # Graphics Constants
--
-- Shared color constants, bitmap status codes, `video_config()` sequence
-- indices, color/mixture validation types, and console video configuration
-- queries.
--
-- - **Namespace:** `graphcst`
-- - **Include:** `include std/graphcst.e`
-- - **Thread-Safety:** Thread-safe (constants, pure types, and read-only
--   `video_config()`; note that `true_fgcolor` / `true_bgcolor` are isolated
--   per-thread snapshots if mutated via `graphics:console_colors()`)
-- - **Platforms:** Linux, Windows, macOS, BSD
--
-- > [!TIP]
-- > For modern GUI widgets and 2D/truecolor graphics, use the **`eu-lvgl`** and
-- > **`eu-image`** Bundle extensions.

--****
-- ## Error Code Constants

namespace graphcst

--**
-- Status codes returned by `image:read_bitmap()` and `image:save_bitmap()`.
--
-- **See Also:**
-- `read_bitmap()`, `save_bitmap()`, `std/image.e`
public enum
	--** Bitmap operation succeeded (`0`).
	BMP_SUCCESS,
	--** Failed to open the bitmap file (`1`).
	BMP_OPEN_FAILED,
	--** Reached end of file unexpectedly while reading BMP data (`2`).
	BMP_UNEXPECTED_EOF,
	--** Unsupported BMP header, compression, or bit depth (`3`).
	BMP_UNSUPPORTED_FORMAT,
	--** Invalid palette size, row shape, or legacy graphics mode (`4`).
	BMP_INVALID_MODE

--****
-- ## `video_config()` Sequence Accessors

--**
-- 1-based index constants for the 10-element sequence returned by
-- `video_config()`.
--
-- **See Also:**
-- `video_config()`
public enum
	--** Color monitor flag (`1` for color, `0` for monochrome).
	VC_COLOR,
	--** Current video mode number.
	VC_MODE,
	--** Number of text rows in the console buffer.
	VC_LINES,
	--** Number of text columns in the console buffer.
	VC_COLUMNS,
	--** Screen width in pixels (`0` in text-only consoles).
	VC_XPIXELS,
	--** Screen height in pixels (`0` in text-only consoles).
	VC_YPIXELS,
	--** Number of available colors.
	VC_NCOLORS,
	--** Number of display pages.
	VC_PAGES,
	--** Visible number of text rows in the current screen/window.
	VC_SCRNLINES,
	--** Visible number of text columns in the current screen/window.
	VC_SCRNCOLS

--****
-- ## Colors

--**
-- Standard 16-color console palette constants (`0` to `15`).
--
-- Use with `text_color()`, `bk_color()`, and `console_colors()`.
--
-- **See Also:**
-- `BLINKING`, `color`, `text_color()`, `bk_color()`, `console_colors()`
public constant
	BLACK          =  0,
	BLUE           =  1,
	GREEN          =  2,
	CYAN           =  3,
	RED            =  4,
	MAGENTA        =  5,
	BROWN          =  6,
	WHITE          =  7,
	GRAY           =  8,
	BRIGHT_BLUE    =  9,
	BRIGHT_GREEN   = 10,
	BRIGHT_CYAN    = 11,
	BRIGHT_RED     = 12,
	BRIGHT_MAGENTA = 13,
	YELLOW         = 14,
	BRIGHT_WHITE   = 15,
	$

ifdef WINDOWS then
--**
-- Platform-specific foreground color mapping table (32 entries: normal +
-- blinking). Modified by `graphics:console_colors()` inside the calling thread.
export sequence true_fgcolor = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9,10,11,12,13,14,15,
                                16,17,18,19,20,21,22,23,24,25,26,27,28,29,30,31}
--**
-- Platform-specific background color mapping table (32 entries: normal +
-- blinking). Modified by `graphics:console_colors()` inside the calling thread.
export sequence true_bgcolor = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9,10,11,12,13,14,15,
                                16,17,18,19,20,21,22,23,24,25,26,27,28,29,30,31}
-- 	BLACK          =  0,
-- 	BLUE           =  1,
-- 	GREEN          =  2,
-- 	CYAN           =  3,
-- 	RED            =  4,
-- 	MAGENTA        =  5,
-- 	BROWN          =  6,
-- 	WHITE          =  7,
-- 	GRAY           =  8,
-- 	BRIGHT_BLUE    =  9,
-- 	BRIGHT_GREEN   = 10,
-- 	BRIGHT_CYAN    = 11,
-- 	BRIGHT_RED     = 12,
-- 	BRIGHT_MAGENTA = 13,
-- 	YELLOW         = 14,
-- 	BRIGHT_WHITE   = 15,
elsifdef OSX then
--**
-- Platform-specific foreground color mapping table (32 entries: normal +
-- blinking). Modified by `graphics:console_colors()` inside the calling thread.
export sequence true_fgcolor = { 0, 4, 2, 6, 1, 5, 3, 7, 8,12,10,14, 9,13,11,15,
                                16,20,18,22,17,21,19,23,24,28,26,28,25,29,17,31}
--**
-- Platform-specific background color mapping table (32 entries: normal +
-- blinking). Modified by `graphics:console_colors()` inside the calling thread.
export sequence true_bgcolor = { 0, 4, 2, 6, 1, 5, 3, 7, 8,12,10,14, 9,13,11,15,
                                16,20,18,22,17,21,19,23,24,28,26,28,25,29,17,31}
-- 	BLACK          =  0,
-- 	RED            =  1,
-- 	GREEN          =  2,
-- 	BROWN          =  3,
-- 	BLUE           =  4,
-- 	MAGENTA        =  5,
-- 	CYAN           =  6,
-- 	WHITE          =  7,
-- 	GRAY           =  8,
-- 	BRIGHT_RED     =  9,
-- 	BRIGHT_GREEN   = 10,
-- 	YELLOW         = 11,
-- 	BRIGHT_BLUE    = 12,
-- 	BRIGHT_MAGENTA = 13,
-- 	BRIGHT_CYAN    = 14,
-- 	BRIGHT_WHITE   = 15,
elsifdef UNIX then
--**
-- Platform-specific foreground color mapping table (32 entries: normal +
-- blinking). Modified by `graphics:console_colors()` inside the calling thread.
export sequence true_fgcolor = { 0, 4, 2, 6, 1, 5, 3, 7, 8,12,10,14, 9,13,11,15,
                                16,20,18,22,17,21,19,23,24,28,26,28,25,29,17,31}
--**
-- Platform-specific background color mapping table (32 entries: normal +
-- blinking). Modified by `graphics:console_colors()` inside the calling thread.
export sequence true_bgcolor = { 0, 4, 2, 6, 1, 5, 3, 7, 8,12,10,14, 9,13,11,15,
                                16,20,18,22,17,21,19,23,24,28,26,28,25,29,17,31}
-- 	BLACK          =  0,
-- 	RED            =  1,
-- 	GREEN          =  2,
-- 	BROWN          =  3,
-- 	BLUE           =  4,
-- 	MAGENTA        =  5,
-- 	CYAN           =  6,
-- 	WHITE          =  7,
-- 	GRAY           =  8,
-- 	BRIGHT_RED     =  9,
-- 	BRIGHT_GREEN   = 10,
-- 	YELLOW         = 11,
-- 	BRIGHT_BLUE    = 12,
-- 	BRIGHT_MAGENTA = 13,
-- 	BRIGHT_CYAN    = 14,
-- 	BRIGHT_WHITE   = 15,
end ifdef

--**
-- Bit offset (`16`) added to a color constant to request blinking text where
-- supported by the terminal.
public constant BLINKING = 16

--**
-- Number of bytes per character cell (character + attribute) in legacy
-- text-mode screen buffers (`2`).
public constant BYTES_PER_CHAR = 2

--**
-- Type matching a valid color index integer in the range `0..255`.
--
-- **Parameters:**
-- - `x` (`object`): Value to test.
--
-- **Returns:**
-- `integer` — `1` if `x` is an integer in `0..255`, otherwise `0`.
--
-- **See Also:**
-- `mixture`, `text_color()`, `bk_color()`
public type color(object x)
	if integer(x) and x >= 0 and x <= 255 then
		return 1
	else
		return 0
	end if
end type

--****
-- ## Routines

--**
-- Type matching a legacy RGB color intensity triple `{red, green, blue}` where
-- each component is an integer in `0..63`.
--
-- > [!NOTE]
-- > The `0..63` range comes from legacy 6-bit-per-channel VGA DAC palettes
-- > (where `{63, 63, 63}` is brightest white). BMP palettes in `std/image.e` use
-- > 8-bit `0..255` intensities instead.
--
-- **Parameters:**
-- - `s` (`object`): Value to test.
--
-- **Returns:**
-- `integer` — `1` if `s` is a 3-element sequence of integers in `0..63`,
-- otherwise `0`.
--
-- **See Also:**
-- `color`, `std/image.e`
public type mixture(object s)
	if atom(s) then
		return 0
	end if
	
	if length(s) != 3 then
		return 0
	end if
	
	for i=1 to 3 do
		if not integer(s[i]) then
			return 0
		end if
  		if and_bits(s[i],#FFFFFFC0) then
  			return 0
  		end if
	end for
	return 1
end type

constant
	M_VIDEO_CONFIG   = 13

--**
-- Return a 10-element description of the current console/video configuration.
--
-- Index the returned sequence using the `VC_*` enum constants:
-- `VC_COLOR`, `VC_MODE`, `VC_LINES`, `VC_COLUMNS`, `VC_XPIXELS`, `VC_YPIXELS`,
-- `VC_NCOLORS`, `VC_PAGES`, `VC_SCRNLINES`, `VC_SCRNCOLS`.
--
-- **Returns:**
-- `sequence` — 10 non-negative integers describing the current console state.
--
-- **Example:**
-- ```euphoria
-- include std/graphcst.e
--
-- sequence vc = video_config()
-- printf(1, "Visible console: %d rows x %d cols\n", {
--     vc[VC_SCRNLINES], vc[VC_SCRNCOLS]
-- })
-- ```
--
-- **See Also:**
-- `graphics_mode()`, `VC_COLOR`, `VC_SCRNLINES`, `VC_SCRNCOLS`, `std/graphics.e`
public function video_config()
	return machine_func(M_VIDEO_CONFIG, 0)
end function

--****
-- ## Color Set Selection

--**
-- Indices selecting the foreground or background color table returned by
-- `graphics:console_colors()`.
--
-- **See Also:**
-- `console_colors()`, `std/graphics.e`
public enum
	--** Foreground (text) set of 16 colors.
	FGSET,
	--** Background set of 16 colors.
	BGSET,
	$
