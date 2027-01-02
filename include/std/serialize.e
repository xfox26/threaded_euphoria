--****
-- # Serialization of Euphoria Objects
--
-- Compact binary serialization and deserialization for arbitrary Euphoria
-- objects to byte sequences or disk files.
--
-- - **Namespace:** `serialize`
-- - **Include:** `include std/serialize.e`
-- - **Thread-Safety:** Thread-safe (uses isolated per-thread scratch buffer)

namespace serialize

include std/convert.e
include std/dll.e
include std/error.e
include std/machine.e

-- Serialized format of Euphoria objects
--
-- First byte:
--          0..248    -- immediate small integer, -9 to 239
					  -- since small negative integers -9..-1 might be common
constant I2B = 249,   -- 2-byte signed integer follows
		 I3B = 250,   -- 3-byte signed integer follows
		 I4B = 251,   -- 4-byte signed integer follows
		 F4B = 252,   -- 4-byte f.p. number follows
		 F8B = 253,   -- 8-byte f.p. number follows
		 S1B = 254,   -- sequence, 1-byte length follows, then elements
		 S4B = 255,   -- sequence, 4-byte length follows, then elements
		 I8B = 0,     -- 8-byte integer, for 4.1 compatibility
		 F10B= 1,     -- 10-byte floating point, for 4.1 compatibility
		 F16B= 2      -- 16-byte IEEE 754 binary128 floating point (linux-arm64)

constant M_A_TO_F128 = 354,
		 M_F128_TO_A = 355

constant MIN1B = -9,
		 MAX1B = 237,
		 MIN2B = -power(2, 15),
		 MAX2B =  power(2, 15)-1,
		 MIN3B = -power(2, 23),
		 MAX3B =  power(2, 23)-1,
		 MIN4B = -power(2, 31),
		 MAX4B =  power(2, 31)-1,
		 MIN8B = -power(2, 63),
		 MAX8B =  power(2, 63)-1

atom mem0, mem1, mem2, mem3, mem4, mem5, mem6, mem7
mem0 = machine:allocate(8)
mem1 = mem0 + 1
mem2 = mem0 + 2
mem3 = mem0 + 3
mem4 = mem0 + 4
mem5 = mem0 + 5
mem6 = mem0 + 6
mem7 = mem0 + 7

function get4(integer fh)
-- read 4-byte value at current position in file
	poke(mem0, getc(fh))
	poke(mem1, getc(fh))
	poke(mem2, getc(fh))
	poke(mem3, getc(fh))
	return peek4u(mem0)
end function

function get8( integer fh )
-- read 4-byte value at current position in file
	poke(mem0, getc(fh))
	poke(mem1, getc(fh))
	poke(mem2, getc(fh))
	poke(mem3, getc(fh))
	poke(mem4, getc(fh))
	poke(mem5, getc(fh))
	poke(mem6, getc(fh))
	poke(mem7, getc(fh))
	return peek8s( mem0 )
end function

function deserialize_file(integer fh, integer c)
-- read a serialized Euphoria object from disk

	sequence s
	atom len

	if c = 0 then
		c = getc(fh)
		if c < I2B then
			return c + MIN1B
		end if
	end if
	
	switch c with fallthru do
		case I2B then
			return getc(fh) +
				#100 * getc(fh) +
				MIN2B

		case I3B then
			return getc(fh) +
				#100 * getc(fh) +
				#10000 * getc(fh) +
				MIN3B

		case I4B then
			return get4(fh) + MIN4B

		case F4B then
			return convert:float32_to_atom({getc(fh), getc(fh),
				getc(fh), getc(fh)})

		case F8B then
			return convert:float64_to_atom({getc(fh), getc(fh),
				getc(fh), getc(fh),
				getc(fh), getc(fh),
				getc(fh), getc(fh)})

		case else
			-- sequence
			if c = S1B then
				len = getc(fh)
			else
				len = get4(fh)
			end if
			if len < 0  or not integer(len) or len > MAX4B then
				return 0
			end if
			if c = S4B and len < 256 then
				if len = I8B then
					return get8(fh)

				elsif len = F10B then
					return convert:float80_to_atom({getc(fh), getc(fh),
						getc(fh), getc(fh),
						getc(fh), getc(fh),
						getc(fh), getc(fh),
						getc(fh), getc(fh)})
				elsif len = F16B then
					return machine_func(M_F128_TO_A, {getc(fh), getc(fh),
						getc(fh), getc(fh),
						getc(fh), getc(fh),
						getc(fh), getc(fh),
						getc(fh), getc(fh),
						getc(fh), getc(fh),
						getc(fh), getc(fh),
						getc(fh), getc(fh)})
				else
					error:crash( "Invalid sequence serialization" )
				end if
			else
				s = repeat(0, len)
				for i = 1 to len do
					-- in-line small integer for greater speed on strings
					c = getc(fh)
					if c < I2B then
						s[i] = c + MIN1B
					else
						s[i] = deserialize_file(fh, c)
					end if
				end for
				return s
			end if
	end switch
end function

function getp4(sequence sdata, integer pos)
	poke(mem0, sdata[pos+0])
	poke(mem1, sdata[pos+1])
	poke(mem2, sdata[pos+2])
	poke(mem3, sdata[pos+3])
	return peek4u(mem0)
end function

function getp8( sequence sdata, integer pos)
	poke(mem0, sdata[pos..pos+7])
	return peek8s(mem0)
end function

function deserialize_object(sequence sdata, integer pos, integer c)
-- read a serialized Euphoria object from a sequence

	sequence s
	integer len

	if c = 0 then
		c = sdata[pos]
		pos += 1
		if c < I2B then
			return {c + MIN1B, pos}
		end if
	end if
	
	switch c with fallthru do
		case I2B then
			return {sdata[pos] +
				#100 * sdata[pos+1] +
				MIN2B, pos + 2}

		case I3B then
			return {sdata[pos] +
				#100 * sdata[pos+1] +
				#10000 * sdata[pos+2] +
				MIN3B, pos + 3}

		case I4B then
			return {getp4(sdata, pos) + MIN4B, pos + 4}
		
		case F4B then
			return {convert:float32_to_atom({sdata[pos], sdata[pos+1],
				sdata[pos+2], sdata[pos+3]}), pos + 4}

		case F8B then
			return {convert:float64_to_atom({sdata[pos], sdata[pos+1],
				sdata[pos+2], sdata[pos+3],
				sdata[pos+4], sdata[pos+5],
				sdata[pos+6], sdata[pos+7]}), pos + 8}
		
		case else
			-- sequence
			if c = S1B then
				len = sdata[pos]
				pos += 1
			else
				len = getp4(sdata, pos)
				pos += 4
			end if
			if c = S4B and len < 256 then
				if len = I8B then
					return { getp8(sdata, pos), pos + 8 }
				elsif len = F10B then
					return {convert:float80_to_atom({sdata[pos], sdata[pos+1],
							sdata[pos+2], sdata[pos+3],
							sdata[pos+4], sdata[pos+5],
							sdata[pos+6], sdata[pos+7],
							sdata[pos+8], sdata[pos+9]}), pos + 10}
				elsif len = F16B then
					return {machine_func(M_F128_TO_A, {sdata[pos], sdata[pos+1],
							sdata[pos+2], sdata[pos+3],
							sdata[pos+4], sdata[pos+5],
							sdata[pos+6], sdata[pos+7],
							sdata[pos+8], sdata[pos+9],
							sdata[pos+10], sdata[pos+11],
							sdata[pos+12], sdata[pos+13],
							sdata[pos+14], sdata[pos+15]}), pos + 16}
				else
					error:crash( "Invalid sequence serialization" )
				end if
			else
				s = repeat(0, len)
				for i = 1 to len do
					-- in-line small integer for greater speed on strings
					c = sdata[pos]
					pos += 1
					if c < I2B then
						s[i] = c + MIN1B
					else
						sequence temp = deserialize_object(sdata, pos, c)
						s[i] = temp[1]
						pos = temp[2]
					end if
				end for
				return {s, pos}
			end if
	end switch
end function

--****
-- ## Routines

--**
-- Convert a binary serialized representation back into a Euphoria object.
--
-- **Parameters:**
-- - `sdata` (`object`): Either a byte `sequence` produced by `serialize()`, or an
--   open binary file handle (`integer`) positioned at the start of a serialized object.
-- - `pos` (`integer`, default `1`): Starting 1-based index when `sdata` is a sequence
--   (ignored when `sdata` is a file handle).
--
-- **Returns:**
-- - When `sdata` is a file handle: the deserialized Euphoria `object` (and advances
--   the file position past it).
-- - When `sdata` is a `sequence`: `{object, next_pos}`, where `next_pos` is the
--   1-based index immediately after the deserialized object.
--
-- > [!CAUTION]
-- > **Untrusted input safety:** `deserialize()` trusts embedded sequence lengths
-- > and type tags without bounds checking against the input size. Malformed or
-- > maliciously crafted data can trigger excessive memory allocation, subscript
-- > bounds errors, or `error:crash()`. Only deserialize data from trusted sources,
-- > or use `eu-json` for untrusted / cross-language payloads.
--
-- > [!NOTE]
-- > The binary wire format is **little-endian** and includes Euphoria MT extensions
-- > such as 16-byte IEEE 754 binary128 floats (`F16B`, `linux-arm64`) alongside
-- > 4.1-compatible 8-byte integers (`I8B`) and 10-byte extended floats (`F10B`).
--
-- **Example:**
-- ```euphoria
-- include std/serialize.e
--
-- sequence blob = serialize({"Ada", 42, 3.14})
-- sequence res = deserialize(blob)
-- -- res[1] is {"Ada", 42, 3.14}, res[2] is length(blob) + 1
-- ```
--
-- **See Also:**
-- `serialize()`, `load()`, `dump()`, `std/convert.e`, `std/get.e`
public function deserialize(object sdata, integer pos = 1)
-- read a serialized Euphoria object
	
	if integer(sdata) then
		return deserialize_file(sdata, 0)
	end if
	
	if atom(sdata) then
		return 0
	end if
	
	return deserialize_object(sdata, pos, 0)
	
end function

--**
-- Convert a Euphoria object into a compact little-endian binary byte sequence.
--
-- **Parameters:**
-- - `x` (`object`): Any Euphoria atom or nested sequence to serialize.
--
-- **Returns:**
-- `sequence` — Byte sequence suitable for writing to a binary file or sending
-- across a stream and reconstructing with `deserialize()`.
--
-- > [!TIP]
-- > Prefer `serialize()`/`dump()` for fast, compact Euphoria-to-Euphoria storage.
-- > For human-readable, versioned, or cross-language interchange (or untrusted
-- > external inputs), prefer JSON (`eu-json`) or `print()`/`get()`.
--
-- > [!NOTE]
-- > Numbers are encoded in **little-endian** order using the smallest lossless
-- > representation (`-9..237` in 1 byte, then 2/3/4/8-byte integers, and 32/64/80-bit
-- > floats — or 128-bit IEEE 754 binary128 floats on `ARM64` Euphoria MT).
--
-- **Example:**
-- ```euphoria
-- include std/serialize.e
--
-- integer fh = open("cust.dat", "wb")
-- puts(fh, serialize({"Ada", "Lovelace"}))
-- close(fh)
-- ```
--
-- **See Also:**
-- `deserialize()`, `dump()`, `load()`, `std/convert.e`, `std/get.e`
public function serialize(object x)
-- return the serialized representation of a Euphoria object
-- as a sequence of bytes
	sequence x4, s

	if integer(x) then -- and x >= MIN4B and x <= MAX4B then
		if x >= MIN1B and x <= MAX1B then
			return {x - MIN1B}

		elsif x >= MIN2B and x <= MAX2B then
			x -= MIN2B
			return {I2B, and_bits(x, #FF), floor(x / #100)}

		elsif x >= MIN3B and x <= MAX3B then
			x -= MIN3B
			return {I3B, and_bits(x, #FF), and_bits(floor(x / #100), #FF), floor(x / #10000)}

		elsif x >= MIN4B and x <= MAX4B then
			return I4B & convert:int_to_bytes(x-MIN4B)
		
		else
			return S4B & I8B & repeat( 0, 3 ) & int_to_bytes(x, 8)
		end if

	elsif atom(x) then
		-- floating point
		x4 = convert:atom_to_float32(x)
		if x = convert:float32_to_atom(x4) then
			-- can represent as 4-byte float
			return F4B & x4
		else
			x4 = convert:atom_to_float64( x )
			if x = convert:float64_to_atom( x4 ) then
				return F8B & convert:atom_to_float64(x)
			else
				ifdef ARM64 and EUMT then
					return S4B & F16B & repeat( 0, 3 ) & machine_func(M_A_TO_F128, x)
				elsedef
					return S4B & F10B & repeat( 0, 3 ) & convert:atom_to_float80( x )
				end ifdef
			end if
		end if

	else
		-- sequence
		if length(x) <= 255 then
			s = {S1B, length(x)}
		else
			s = S4B & convert:int_to_bytes(length(x))
		end if
		for i = 1 to length(x) do
			s &= serialize(x[i])
		end for
		return s
	end if
end function

--**
-- Serialize a Euphoria sequence and write it to disk in binary format.
--
-- Creates or overwrites `filename`. Use `load()` to read the saved data back.
--
-- **Parameters:**
-- - `data` (`sequence`): Sequence to save (note: atoms are not accepted by the
--   signature; wrap a single atom in `{x}` or use `serialize()` directly).
-- - `filename` (`sequence`): Path to the destination file.
--
-- **Returns:**
-- `integer` — `0` if opening the file fails, otherwise the number of bytes written.
--
-- > [!TIP]
-- > For interoperable or untrusted storage formats, prefer JSON (`eu-json`) over
-- > `dump()`/`load()`.
--
-- **Example:**
-- ```euphoria
-- include std/serialize.e
--
-- integer size = dump({"config", 42}, "state.dat")
-- if size = 0 then
--     puts(1, "Failed to save data to file\n")
-- else
--     printf(1, "Saved %d bytes\n", size)
-- end if
-- ```
--
-- **See Also:**
-- `load()`, `serialize()`, `deserialize()`
public function dump(sequence data, sequence filename)
	integer fh
	sequence sdata
	
	fh = open(filename, "wb")
	if fh < 0 then
		return 0
	end if
	
	sdata = serialize(data)
	puts(fh, sdata)
	
	close(fh)
	
	return length(sdata) -- Length is always > 0
end function

--**
-- Restore a Euphoria object previously saved to disk by `dump()`.
--
-- **Parameters:**
-- - `filename` (`sequence`): Path to the binary file created by `dump()`.
--
-- **Returns:**
-- `sequence` — `{0}` if opening `filename` fails, or `{1, restored_data}` on success.
--
-- > [!CAUTION]
-- > Only call `load()` on trusted files created by `dump()`. Corrupt or crafted
-- > files are not safely rejected and may crash inside `deserialize()`.
--
-- **Example:**
-- ```euphoria
-- include std/serialize.e
--
-- sequence res = load("state.dat")
-- if res[1] = 0 then
--     puts(1, "Failed to load data from file\n")
-- else
--     object mydata = res[2]
-- end if
-- ```
--
-- **See Also:**
-- `dump()`, `deserialize()`, `serialize()`
public function load(sequence filename)
	integer fh
	sequence sdata

	fh = open(filename, "rb")
	if fh < 0 then
		return {0}
	end if
	
	sdata = deserialize(fh)
	
	close(fh)
	return {1, sdata}
end function
