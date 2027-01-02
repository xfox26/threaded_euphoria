--****
-- # Graphics - Cross Platform
--
-- Cross-platform console text-mode positioning, foreground/background colors,
-- color palette remapping, line wrapping, scrolling, and legacy graphics mode
-- control.
--
-- - **Namespace:** `graphics`
-- - **Include:** `include std/graphics.e`
-- - **Thread-Safety:** Single-thread (mutates process/console terminal state and
--   the thread's color translation tables; synchronize concurrent console output
--   across OS threads)
-- - **Platforms:** Linux, Windows, macOS, BSD (console text attributes and cursor
--   control; `graphics_mode()` only has an effect on Windows)
--
-- > [!WARNING]
-- > Console cursor position, colors, wrapping, and scrolling modify shared
-- > terminal state. In multithreaded programs, serialize terminal rendering
-- > through a dedicated UI thread or protect calls with a mutex from
-- > `std/thread.e`.
--
-- > [!NOTE]
-- > Pixel-graphics modes (such as legacy DOS VGA Mode 19) are **not** supported
-- > in modern Euphoria MT builds on Linux or Windows. This module provides
-- > text-mode console helpers and re-exports `std/console.e` and `std/graphcst.e`.
--
-- > [!TIP]
-- > For modern cross-platform GUIs, 2D drawing, widgets, and hardware-accelerated
-- > rendering, use the **`eu-lvgl`** Bundle extension. For modern image formats
-- > (PNG, JPEG, WebP, truecolor), use **`eu-image`**.

namespace graphics

include std/types.e

public include std/console.e
public include std/graphcst.e

constant
	M_GRAPHICS_MODE  = 5,
	M_WRAP           = 7,
	M_SCROLL         = 8,
	M_SET_T_COLOR    = 9,
	M_SET_B_COLOR    = 10,
	M_GET_POSITION   = 25

--****
-- ## Routines

--**
-- Set the text-mode cursor to `row`, `column` where the next character will be
-- printed.
--
-- The top-left corner of the console is row `1`, column `1`. Calling
-- `position()` with coordinates outside the screen bounds reports an error. On
-- Windows, the console buffer may be taller than the visible window, so row
-- bounds are checked against the logical buffer.
--
-- **Parameters:**
-- - `row` (`integer`): 1-based line (row) index.
-- - `column` (`integer`): 1-based column index.
--
-- **Example:**
-- ```euphoria
-- include std/graphics.e
--
-- position(2, 1)
-- -- Moves the cursor to the start of the second line from the top
-- ```
--
-- **See Also:**
-- `get_position()`, `scroll()`, `wrap()`, `std/console.e`
-- <built-in> procedure position(integer row, integer column)

--**
-- Return the current line and column position of the text-mode cursor.
--
-- Coordinates are 1-based `{line, column}`. This reflects the text cursor used
-- by `puts()`, `printf()`, and `position()`.
--
-- **Returns:**
-- `sequence` — `{line, column}`, the current text-mode cursor position.
--
-- **See Also:**
-- `position()`, `scroll()`, `video_config()`, `std/console.e`
public function get_position()
	return machine_func(M_GET_POSITION, 0)
end function

public include std/graphcst.e

--**
-- Set the foreground text color for subsequent console output.
--
-- Pass one of the 16 color constants from `std/graphcst.e` (optionally adding
-- `BLINKING` for blinking text on terminals that support it). Only the low 5 bits
-- of `c` are used after mapping through `true_fgcolor`.
--
-- **Parameters:**
-- - `c` (`color`): Foreground color index (add `BLINKING` if supported).
--
-- **Example:**
-- ```euphoria
-- include std/graphics.e
--
-- text_color(BRIGHT_BLUE)
-- puts(1, "Hello in bright blue!\n")
-- text_color(WHITE)
-- ```
--
-- **See Also:**
-- `bk_color()`, `console_colors()`, `clear_screen()`, `BLINKING`, `std/graphcst.e`
public procedure text_color(color c)
-- set the foreground text color to c - text or graphics modes
-- add 16 to get blinking
	c = and_bits(c, 0x1F)
	c = true_fgcolor[c+1]
	machine_proc(M_SET_T_COLOR, c)
end procedure

--**
-- Set the background text color for subsequent console output.
--
-- Pass one of the 16 color constants from `std/graphcst.e` (optionally adding
-- `BLINKING` where supported). To restore the default background color before
-- exiting (typically `BLACK`), call `bk_color(0)` and print a character (such as
-- `'\n'`) if the cursor is at the bottom line.
--
-- **Parameters:**
-- - `c` (`color`): Background color index (add `BLINKING` if supported).
--
-- **Example:**
-- ```euphoria
-- include std/graphics.e
--
-- bk_color(BLACK)
-- ```
--
-- **See Also:**
-- `text_color()`, `console_colors()`, `clear_screen()`, `std/graphcst.e`
public procedure bk_color(color c)
-- set the background color to c - text or graphics modes
	c = and_bits(c, 0x1F)
	c = true_bgcolor[c+1]
	machine_proc(M_SET_B_COLOR, c)
end procedure

--**
-- Get or set the color code translation tables used by `text_color()` and
-- `bk_color()`.
--
-- If `colorset` is omitted (or invalid), the current tables are returned without
-- modification. Each color set contains 16 integers in `0..15`, indexed by
-- `[COLOR_CONST + 1]` (for example, `RED + 1` or `BLUE + 1`).
--
-- This is useful when a Unix/ANSI terminal swaps `RED` (`1`) and `BLUE` (`4`)
-- relative to the Windows/DOS palette order, or to remap bright background
-- colors to normal intensity.
--
-- **Parameters:**
-- - `colorset` (`sequence`, default `{}`): Optional color remapping in one of
--   two formats:
--   1. Two sets of 16 integers (`{fg_colors, bg_colors}`), indexed by `FGSET`
--      and `BGSET`.
--   2. A single set of 16 integers applied to both foreground and background.
--
-- **Returns:**
-- `sequence` — `{fg_colors, bg_colors}`, the previous pair of 16-element color
-- mapping tables.
--
-- > [!NOTE]
-- > Updates the calling thread's `true_fgcolor` and `true_bgcolor` tables
-- > (defined in `std/graphcst.e`). In Euphoria MT, worker threads receive an
-- > isolated snapshot of these tables when spawned.
--
-- **Example:**
-- ```euphoria
-- include std/graphics.e
--
-- -- Swap RED and BLUE on Unix terminals
-- sequence cs = console_colors()
-- cs[FGSET][RED + 1] = 4
-- cs[FGSET][BLUE + 1] = 1
-- cs[BGSET][RED + 1] = 4
-- cs[BGSET][BLUE + 1] = 1
-- console_colors(cs)
--
-- -- Suppress highlighted (bright) background colors
-- for i = GRAY + 1 to BRIGHT_WHITE + 1 do
--     cs[BGSET][i] = cs[BGSET][i - 8]
-- end for
-- console_colors(cs)
-- ```
--
-- **See Also:**
-- `text_color()`, `bk_color()`, `FGSET`, `BGSET`, `std/graphcst.e`
public function console_colors(sequence colorset = {})
	sequence currentset
	
	-- Save the current values 
	currentset = {true_fgcolor[1 .. 16], true_bgcolor[1 .. 16]}
	
	if length(colorset) = 16 then
		-- A single set to be used for both fg and bg.
		colorset = {colorset, colorset}
	end if
	
	-- Check the sanity of the input, do nothing if it's not valid.
	if length(colorset) != 2 then
		return currentset
	end if
	if length(colorset[FGSET]) != 16 then
	   	return currentset
	end if
	if not types:char_test( colorset[FGSET], {{0,15}} ) then
	   	return currentset
	end if
	if length(colorset[BGSET]) != 16 then
	   	return currentset
	end if
	if not types:char_test( colorset[BGSET], {{0,15}} ) then
	   	return currentset
	end if
		
	-- Set text colors
	true_fgcolor[1..16]  = colorset[FGSET]
	true_fgcolor[17..32] = colorset[FGSET] + BLINKING
	
	-- Set background colors.
	true_bgcolor[1..16]  = colorset[BGSET]
	true_bgcolor[17..32] = colorset[BGSET] + BLINKING

	return currentset
end function

--**
-- Control whether text wraps when printed past the rightmost console column.
--
-- By default, wrapping is enabled (`1`). Pass `0` to truncate text at the right
-- edge of the screen.
--
-- **Parameters:**
-- - `on` (`object`, default `1`): `0` to truncate text, any nonzero value to wrap.
--
-- **Example:**
-- ```euphoria
-- include std/graphics.e
--
-- puts(1, repeat('x', 100) & "\n\n") -- Wraps across lines
-- wrap(0)
-- puts(1, repeat('x', 100) & "\n\n") -- Truncates at screen width
-- wrap(1)
-- ```
--
-- **See Also:**
-- `puts()`, `position()`, `scroll()`, `std/console.e`
public procedure wrap(object on = 1)
	machine_proc(M_WRAP, not equal(on, 0))
end procedure

--**
-- Scroll a horizontal band of text lines on the console screen.
--
-- Vacated lines are filled with blank lines. The cursor position after
-- scrolling is undefined, so reposition it explicitly with `position()` if
-- needed.
--
-- **Parameters:**
-- - `amount` (`integer`): Number of lines to scroll (`> 0` scrolls up, `< 0`
--   scrolls down).
-- - `top_line` (`console:positive_int`): 1-based index of the topmost line.
-- - `bottom_line` (`console:positive_int`): 1-based index of the bottom-most line.
--
-- **See Also:**
-- `clear_screen()`, `text_rows()`, `position()`, `get_position()`, `std/console.e`
public procedure scroll(integer amount, 
						console:positive_int top_line, 
						console:positive_int bottom_line)
	machine_proc(M_SCROLL, {amount, top_line, bottom_line})
end procedure

--****
-- ## Graphics Modes

--**
-- Legacy graphics-mode hook; ensures a console window is allocated on Windows.
--
-- > [!NOTE]
-- > Legacy DOS/VGA pixel graphics modes are not supported. On Unix platforms
-- > this routine is a no-op; on Windows it ensures a console window exists if
-- > none has been created yet, and always returns `0`.
--
-- **Parameters:**
-- - `m` (`object`, default `-1`): Legacy mode parameter (ignored).
--
-- **Returns:**
-- `integer` — Always `0`.
--
-- **See Also:**
-- `video_config()`, `std/graphcst.e`, `std/image.e`
public function graphics_mode(object m = -1)
   return machine_func(M_GRAPHICS_MODE, m)
end function
