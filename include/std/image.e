--****
-- # Graphics - Image Routines (BMP)
--
-- Simple reader and writer for uncompressed paletted Windows Bitmap (`.bmp`)
-- files (2, 4, 16, or 256 colors). Re-exports `std/graphcst.e`.
--
-- - **Namespace:** `image`
-- - **Include:** `include std/image.e`
-- - **Thread-Safety:** Single-thread (uses module-level mutable file handle
--   and parser state variables `fn`, `error_code`, and row/header globals)
-- - **Platforms:** Linux, Windows, macOS, BSD
--
-- > [!WARNING]
-- > Because this module stores its active file handle and decoder state in
-- > module-level variables, do not call `read_bitmap()` or `save_bitmap()`
-- > concurrently from the same state. In multithreaded code, serialize calls or
-- > note that each Euphoria MT worker thread gets its own isolated copy of
-- > module globals at spawn time.
--
-- > [!NOTE]
-- > Only **uncompressed** paletted `.bmp` files (1, 2, 4, or 8 bits per pixel)
-- > are supported. Compressed (RLE) and 24-bit/32-bit truecolor BMPs return
-- > `BMP_UNSUPPORTED_FORMAT`.
--
-- > [!TIP]
-- > For modern image formats (PNG, JPEG, WebP, truecolor, resizing, filtering),
-- > use the **`eu-image`** Bundle extension. For modern GUI rendering, use
-- > **`eu-lvgl`**.

namespace image

include std/convert.e

public include std/graphcst.e

constant BMPFILEHDRSIZE = 14
constant OLDHDRSIZE = 12, NEWHDRSIZE = 40
constant EOF = -1

integer fn, error_code

--**
-- Type matching a non-negative 2D pixel coordinate `{x, y}`.
--
-- **Parameters:**
-- - `p` (`object`): Value to test.
--
-- **Returns:**
-- `integer` — `1` if `p` is a 2-element sequence of non-negative integers,
-- otherwise `0`.
--
-- **See Also:**
-- `std/graphcst.e`
public type graphics_point(object p)
	if atom(p) then
		return 0
	end if
	if length(p) != 2 then
		return 0
	end if
	
	if not integer(p[1]) or p[1] < 0 then
		return 0
	end if
	
	if not integer(p[2]) or p[2] < 0 then
		return 0
	end if
	
	return 1
end type

function get_word()
-- read 2 bytes
	integer lower, upper
	
	lower = getc(fn)
	upper = getc(fn)
	if upper = EOF then
		error_code = BMP_UNEXPECTED_EOF
	end if
	return upper * 256 + lower
end function

function get_dword()
-- read 4 bytes
	integer lower, upper
	
	lower = get_word()
	upper = get_word()
	return upper * 65536 + lower
end function

function get_c_block(integer num_bytes)
-- read num_bytes bytes
	sequence s
	
	s = repeat(0, num_bytes)
	for i = 1 to num_bytes do
		s[i] = getc(fn)
	end for
	if s[$] = EOF then
		error_code = BMP_UNEXPECTED_EOF
	end if
	return s
end function

function get_rgb(integer set_size)
-- get red, green, blue palette values
	integer red, green, blue
	
	blue = getc(fn)
	green = getc(fn)
	red = getc(fn)
	if set_size = 4 then
		if getc(fn) then
		end if
	end if
	return {red, green, blue}
end function

function get_rgb_block(integer num_dwords, integer set_size)
-- reads palette 
	sequence s

	s = {}
	for i = 1 to num_dwords do
		s = append(s, get_rgb(set_size))
	end for
	if s[$][3] = EOF then
		error_code = BMP_UNEXPECTED_EOF
	end if
	return s
end function

function row_bytes(atom BitCount, atom Width)
-- number of bytes per row of pixel data
	return floor(((BitCount * Width) + 31) / 32) * 4
end function

function unpack(sequence image, integer BitCount, integer Width, integer Height)
-- unpack the 1-d byte sequence into a 2-d sequence of pixels
	sequence pic_2d, row, bits
	integer bytes, next_byte, byte
	
	pic_2d = {}
	bytes = row_bytes(BitCount, Width)
	next_byte = 1
	for i = 1 to Height do
		row = {}
		if BitCount = 1 then
			for j = 1 to bytes do
				byte = image[next_byte]
				next_byte += 1
				bits = repeat(0, 8)
				for k = 8 to 1 by -1 do
					bits[k] = and_bits(byte, 1)
					byte = floor(byte/2)
				end for
				row &= bits
			end for
		elsif BitCount = 2 then
			for j = 1 to bytes do
				byte = image[next_byte]
				next_byte += 1
				bits = repeat(0, 4)
				for k = 4 to 1 by -1 do
					bits[k] = and_bits(byte, 3)
					byte = floor(byte/4)
				end for
				row &= bits
			end for
		elsif BitCount = 4 then
			for j = 1 to bytes do
				byte = image[next_byte]
				row = append(row, floor(byte/16))
				row = append(row, and_bits(byte, 15))
				next_byte += 1
			end for
		elsif BitCount = 8 then
			row = image[next_byte..next_byte+bytes-1]
			next_byte += bytes
		else
			error_code = BMP_UNSUPPORTED_FORMAT
			exit
		end if
		pic_2d = prepend(pic_2d, row[1..Width])
	end for
	return pic_2d
end function

--****
-- ## Bitmap Handling

--**
-- Read an uncompressed paletted bitmap (`.bmp`) file into `{palette, image}`.
--
-- Supports 2-, 4-, 16-, and 256-color `.bmp` files (both legacy OS/2 12-byte
-- and Windows 40-byte info headers). Palette entries are `{red, green, blue}`
-- triples with 8-bit intensities in `0..255`.
--
-- **Parameters:**
-- - `file_name` (`sequence`): Path to the `.bmp` file (extension is not
--   appended automatically).
--
-- **Returns:**
-- `object` — On success, `{palette, two_d_pixels}` where `palette` is a
-- sequence of `{r, g, b}` triples (`0..255`) and `two_d_pixels` is a 2D
-- sequence of top-to-bottom pixel rows of palette indices. On failure, returns
-- one of the `BMP_*` error codes from `std/graphcst.e`:
-- - `BMP_OPEN_FAILED` (`1`)
-- - `BMP_UNEXPECTED_EOF` (`2`)
-- - `BMP_UNSUPPORTED_FORMAT` (`3`)
--
-- > [!TIP]
-- > Need PNG, JPEG, WebP, or 24/32-bit truecolor images? Use the **`eu-image`**
-- > Bundle extension instead.
--
-- **Example:**
-- ```euphoria
-- include std/image.e
--
-- object bmp = read_bitmap("sprite.bmp")
-- if atom(bmp) then
--     printf(2, "Failed to read BMP: error code %d\n", {bmp})
-- else
--     sequence palette = bmp[1]
--     sequence pixels  = bmp[2]
-- end if
-- ```
--
-- **See Also:**
-- `save_bitmap()`, `BMP_OPEN_FAILED`, `BMP_UNEXPECTED_EOF`, `BMP_UNSUPPORTED_FORMAT`, `std/graphcst.e`
public function read_bitmap(sequence file_name)
	integer Planes, BitCount
	atom Width, Height, Compression, OffBits, SizeHeader, 
		 NumColors
	sequence Palette, Bits, two_d_bits

	error_code = 0
	fn = open(file_name, "rb")
	if fn = -1 then
		return BMP_OPEN_FAILED
	end if
	
	get_word() -- Size
	get_dword() -- Type
	get_word() -- X Hotspot
	get_word() -- Y Hotspot
	OffBits = get_dword()
	SizeHeader = get_dword()

	if SizeHeader = NEWHDRSIZE then
		Width = get_dword()
		Height = get_dword()
		Planes = get_word()
		BitCount = get_word()
		Compression = get_dword()
		if Compression != 0 then
			close(fn)
			return BMP_UNSUPPORTED_FORMAT
		end if
		get_dword() -- Size of Image
		get_dword() -- X Pels/Meter
		get_dword() -- Y Pels/Meter
		get_dword() -- Color Used
		get_dword() -- Color Important
		NumColors = (OffBits - SizeHeader - BMPFILEHDRSIZE) / 4
		if NumColors < 2 or NumColors > 256 then
			close(fn)
			return BMP_UNSUPPORTED_FORMAT
		end if
		Palette = get_rgb_block(NumColors, 4) 
	
	elsif SizeHeader = OLDHDRSIZE then 
		Width = get_word()
		Height = get_word()
		Planes = get_word()
		BitCount = get_word()
		NumColors = (OffBits - SizeHeader - BMPFILEHDRSIZE) / 3
		Palette = get_rgb_block(NumColors, 3) 
	else
		close(fn)
		return BMP_UNSUPPORTED_FORMAT
	end if
	if Planes != 1 or Height <= 0 or Width <= 0 then
		close(fn)
		return BMP_UNSUPPORTED_FORMAT
	end if
	Bits = get_c_block(row_bytes(BitCount, Width) * Height)
	close(fn)
	two_d_bits = unpack(Bits, BitCount, Width, Height)
	if error_code then
		return error_code 
	end if
	return {Palette, two_d_bits}
end function

-- type graphics_point(sequence p)
-- 	return length(p) = 2 and p[1] >= 0 and p[2] >= 0
-- end type
-- 
type text_point(sequence p)
	return length(p) = 2 and p[1] >= 1 and p[2] >= 1 
		   and p[1] <= 200 and p[2] <= 500 -- rough sanity check
end type

type positive_atom(atom x)
	return x >= 1
end type

integer numXPixels, numYPixels, bitCount, numRowBytes

type region(object r)
	-- a region on the screen
	if atom(r) then
		return r = 0
	else
		return length(r) = 2 and graphics_point(r[1]) and
								 graphics_point(r[2])
	end if
end type

type two_seq(sequence s)
	-- a two element sequence, both elements are sequences
	return length(s) = 2 and sequence(s[1]) and sequence(s[2])
end type

procedure putBmpFileHeader(integer numColors)
	integer offBytes
	
	-- calculate bitCount, ie, color bits per pixel, (1, 2, 4, 8, or error) 
	if numColors = 256 then
		bitCount = 8            -- 8 bits per pixel
	elsif numColors = 16 then
		bitCount = 4            -- 4 bits per pixel
	elsif numColors = 4 then
		bitCount = 2            -- 2 bits per pixel 
	elsif numColors = 2 then
		bitCount = 1            -- 1 bit per pixel
	else 
		error_code = BMP_INVALID_MODE
		return
	end if

	puts(fn, "BM")  -- file-type field in the file header
	offBytes = 4 * numColors + BMPFILEHDRSIZE + NEWHDRSIZE
	numRowBytes = row_bytes(bitCount, numXPixels)
	-- put total size of the file
	puts(fn, int_to_bytes(offBytes + numRowBytes * numYPixels))
 
	puts(fn, {0, 0, 0, 0})              -- reserved fields, must be 0
	puts(fn, int_to_bytes(offBytes))    -- offBytes is the offset to the start
										--   of the bitmap information
	puts(fn, int_to_bytes(NEWHDRSIZE))  -- size of the secondary header
	puts(fn, int_to_bytes(numXPixels))  -- width of the bitmap in pixels
	puts(fn, int_to_bytes(numYPixels))  -- height of the bitmap in pixels
	
	puts(fn, {1, 0})                    -- planes, must be a word of value 1
	
	puts(fn, {bitCount, 0})     -- bitCount
	
	puts(fn, {0, 0, 0, 0})      -- compression scheme
	puts(fn, {0, 0, 0, 0})      -- size image, not required
	puts(fn, {0, 0, 0, 0})      -- XPelsPerMeter, not required 
	puts(fn, {0, 0, 0, 0})      -- YPelsPerMeter, not required
	puts(fn, int_to_bytes(numColors))   -- num colors used in the image
	puts(fn, int_to_bytes(numColors))   -- num important colors in the image
end procedure

procedure putOneRowImage(sequence x, integer numPixelsPerByte, integer shift)
-- write out one row of image data
	integer  j, byte, numBytesFilled
		
	x &= repeat(0, 7)   -- 7 zeros is safe enough
		
	numBytesFilled = 0
	j = 1
	while j <= numXPixels do
		byte = x[j]
		for k = 1 to numPixelsPerByte - 1 do
			byte = byte * shift + x[j + k]
		end for
	
		puts(fn, byte)
		numBytesFilled += 1
		j += numPixelsPerByte
	end while
	
	for m = 1 to numRowBytes - numBytesFilled do
		puts(fn, 0)
	end for
end procedure

procedure putColorTable(integer numColors, sequence pal)
-- Write color table information to the .BMP file. 
-- palette data is given as a sequence {{r,g,b},..,{r,g,b}}, where each
-- r, g, or b value is 0 to 255. 

	for i = 1 to numColors do
		puts(fn, pal[i][3])     -- blue first in .BMP file
		puts(fn, pal[i][2])     -- green second
		puts(fn, pal[i][1])     -- red third
		puts(fn, 0)             -- reserved, must be 0
	end for
end procedure

procedure putImage1(sequence image)
-- Write image data packed according to the bitCount information, in the order
-- last row ... first row. Data for each row is padded to a 4-byte boundary.
-- Image data is given as a 2-d sequence in the order first row... last row.
	object   x
	integer  numPixelsPerByte, shift

	numPixelsPerByte = 8 / bitCount
	shift = power(2, bitCount)
	for i = numYPixels to 1 by -1 do
		x = image[i]
		if atom(x) then
			error_code = BMP_INVALID_MODE
			return
		elsif length(x) != numXPixels then
			error_code = BMP_INVALID_MODE
			return
		end if
		putOneRowImage(x, numPixelsPerByte, shift) 
	end for
end procedure

--**
-- Write an uncompressed paletted `.bmp` file from a `{palette, image}` pair.
--
-- Produces bitmaps of 2, 4, 16, or 256 colors compatible with `read_bitmap()`.
-- Each palette entry is a `{red, green, blue}` triple with 8-bit values in
-- `0..255`. Every row in `image` must have the same length and hold palette
-- color indices.
--
-- **Parameters:**
-- - `palette_n_image` (`sequence`): Two-element `{palette, image}` sequence in
--   the same format returned by `read_bitmap()`.
-- - `file_name` (`sequence`): Destination file path.
--
-- **Returns:**
-- `integer` — One of the `BMP_*` status codes from `std/graphcst.e`:
-- - `BMP_SUCCESS` (`0`) on success
-- - `BMP_OPEN_FAILED` (`1`) if `file_name` could not be opened for writing
-- - `BMP_INVALID_MODE` (`4`) if the palette length is not 2/4/16/256 or a row
--   in `image` is malformed
--
-- > [!WARNING]
-- > `image` must contain at least one row; passing an empty `image` (`{}`)
-- > causes a subscript out-of-bounds crash when reading `length(image[1])`.
--
-- > [!NOTE]
-- > Some external image viewers do not support 4-color (2-bit-per-pixel) BMP
-- > files. Prefer 16 or 256 colors for maximum compatibility, or use the
-- > **`eu-image`** Bundle extension for PNG/JPEG output.
--
-- **Example:**
-- ```euphoria
-- include std/image.e
--
-- sequence pal = {{0, 0, 0}, {255, 255, 255}}
-- sequence img = {{0, 1}, {1, 0}}
-- integer code = save_bitmap({pal, img}, "checker.bmp")
-- ```
--
-- **See Also:**
-- `read_bitmap()`, `BMP_SUCCESS`, `BMP_OPEN_FAILED`, `BMP_INVALID_MODE`, `std/graphcst.e`
public function save_bitmap(two_seq palette_n_image, sequence file_name)
	sequence color, image
	integer numColors

	error_code = BMP_SUCCESS
	fn = open(file_name, "wb")
	if fn = -1 then
		return BMP_OPEN_FAILED
	end if

	color = palette_n_image[1]
	image = palette_n_image[2]
	numYPixels = length(image)
	numXPixels = length(image[1])   -- assume the same length with each row
	numColors = length(color)

	putBmpFileHeader(numColors)

	if error_code = BMP_SUCCESS then
		putColorTable(numColors, color)
		putImage1(image)
	end if
	close(fn)
	return error_code
end function

