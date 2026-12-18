--****
-- Shared Pure-Euphoria Computational Kernels
--
-- Used identically by both `single/` (pure single-threaded) and `parallel/`
-- (multi-threaded) benchmarks so comparisons are strictly apples-to-apples
-- and produce bit-identical deterministic checksums.
--
-- IMPORTANT: Does NOT include `std/thread.e`.
--

namespace workloads

-- Deterministic local Park-Miller LCG (exact in 53-bit IEEE double and fits 32-bit Euphoria integer <= 2^30-1)
public function lcg_next(integer state)
	atom v = state * 48271 + 12345
	return remainder(v, 1073741823)
end function

-- ---------------------------------------------------------------------------
-- Kernel 1: Mandelbrot Set (Floating-point + NewDouble/FreeD + uneven rows)
-- Returns total iteration count across rows [y_start..y_end] (1-based).
-- ---------------------------------------------------------------------------
public function mandelbrot_rows(integer y_start, integer y_end, integer width,
	integer height, integer max_iter)
	atom total_iters = 0
	atom inv_w = 3.5 / width
	atom inv_h = 2.4 / height
	for py = y_start to y_end do
		atom y0 = -1.2 + (py - 1) * inv_h
		for px = 1 to width do
			atom x0 = -2.5 + (px - 1) * inv_w
			atom x = 0.0
			atom y = 0.0
			integer iter = 0
			while iter < max_iter do
				atom xx = x * x
				atom yy = y * y
				if xx + yy > 4.0 then
					exit
				end if
				y = 2.0 * x * y + y0
				x = xx - yy + x0
				iter += 1
			end while
			total_iters += iter
		end for
	end for
	return total_iters
end function

-- ---------------------------------------------------------------------------
-- Kernel 2: Prime Counting via Trial Division over [lo..hi]
-- Returns {count, prime_sum_mod} for exact checksum verification.
-- ---------------------------------------------------------------------------
public function count_primes_range(integer lo, integer hi)
	integer count = 0
	atom chk = 0
	integer n = lo
	if n < 2 then n = 2 end if
	if n = 2 and hi >= 2 then
		count += 1
		chk += 2
		n = 3
	end if
	if remainder(n, 2) = 0 then
		n += 1
	end if
	while n <= hi do
		integer is_p = 1
		integer d = 3
		while d * d <= n do
			if remainder(n, d) = 0 then
				is_p = 0
				exit
			end if
			d += 2
		end while
		if is_p then
			count += 1
			chk = remainder(chk + n, 1000000007)
		end if
		n += 2
	end while
	return {count, chk}
end function

-- ---------------------------------------------------------------------------
-- Kernel 3: Dense Matrix Construction & Row-Block Multiplication
-- ---------------------------------------------------------------------------
public function make_matrix(integer n, integer seed)
	sequence mat = repeat(0, n)
	integer s = seed
	for r = 1 to n do
		sequence row = repeat(0.0, n)
		for c = 1 to n do
			s = lcg_next(s)
			row[c] = (remainder(s, 200) - 100) * 0.01
		end for
		mat[r] = row
	end for
	return mat
end function

-- Transpose B so inner dot product reads contiguous rows (cache-friendly)
public function transpose_matrix(sequence mat)
	integer n = length(mat)
	sequence t = repeat(0, n)
	for c = 1 to n do
		sequence row = repeat(0.0, n)
		for r = 1 to n do
			row[r] = mat[r][c]
		end for
		t[c] = row
	end for
	return t
end function

-- Compute exact integer-rounded checksum for rows [row_start..row_end] of A * B^T
public function matmul_rows_checksum(sequence a, sequence bt, integer row_start, integer row_end)
	integer n = length(bt)
	atom chunk_chk = 0
	for r = row_start to row_end do
		sequence a_row = a[r]
		atom row_acc = 0.0
		for c = 1 to n do
			sequence b_col = bt[c]
			atom dot = 0.0
			for k = 1 to n do
				dot += a_row[k] * b_col[k]
			end for
			row_acc += dot
		end for
		-- Deterministic per-row quantization avoids FP summation-order drift
		chunk_chk += floor(row_acc * 1000.0 + 0.5)
	end for
	return chunk_chk
end function

-- ---------------------------------------------------------------------------
-- Kernel 4: Allocation, Slicing (COW) & String Formatting Churn
-- Stresses per-thread allocator, refcounting, RHS_Slice, and sprintf buffers.
-- ---------------------------------------------------------------------------
public function alloc_transform_chunk(integer start_id, integer count)
	atom checksum = 0
	sequence base_str = "INFO 2026-12-15 worker=00 req_id=000000 latency_ms=12.34 status=200 path=/api/v2/items"
	for i = 0 to count - 1 do
		integer id = start_id + i
		-- Build dynamic sequence of integers
		sequence nums = repeat(0, 32)
		for k = 1 to 32 do
			nums[k] = remainder(id * 31 + k * 17, 1024)
		end for
		-- Alias sequence (ref > 1) and take multiple slices (exercises RHS_Slice)
		sequence alias_nums = nums
		sequence s1 = alias_nums[5..20]
		sequence s2 = alias_nums[12..28]
		sequence merged = s1 & s2

		-- Format string via sprintf (exercises TLS collect buffer)
		sequence line = sprintf("id=%d head=%d tail=%d tag=%s",
			{id, merged[1], merged[$], base_str[6..15]})
		-- Simple polynomial checksum over string bytes & merged sequence
		atom h = length(line) + length(merged)
		for j = 1 to length(merged) do
			h += merged[j]
		end for
		h += line[1] + line[$]
		checksum = remainder(checksum + h, 1000000007)
	end for
	return checksum
end function

-- ---------------------------------------------------------------------------
-- Kernel 5: Pure CPU Fixed-Work Unit (for Oversubscription / Scheduler tests)
-- Deterministic integer + FP mix with zero heap allocation inside inner loop.
-- ---------------------------------------------------------------------------
public function cpu_work_unit(integer unit_id, integer inner_iters)
	integer s = remainder(unit_id * 265443 + 17, 1073741823)
	atom x = (remainder(unit_id, 97) + 1) * 0.0137
	atom acc = 0.0
	for i = 1 to inner_iters do
		s = remainder(s * 48271 + 12345, 1073741823)
		x = x * 0.999991 + (remainder(s, 1000) * 0.00001)
		acc += x
	end for
	return floor(acc) + remainder(s, 997)
end function
