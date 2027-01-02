# Performance Guide

## General Tips

- If your program is already fast enough, prioritize clarity and simplicity.
- If your program is orders of magnitude too slow, choose a better algorithm
  before micro-optimizing.
- Disable runtime type-checking at the top of your main file (before `include`
  statements) to gain up to 20% in interpreter speed once thoroughly tested:

```euphoria
without type_check
```

- Remove `with trace`, `with profile`, and `with profile_time` from production
  runs (`with trace` and `with profile` add 10%+ overhead even when inactive).
- Use `integer` instead of `atom`, and `sequence` instead of `object`, wherever
  possible.
- Write floating-point constants in floating-point form inside floating-point
  expressions (for example, `x = x * 5.0` instead of `x = x * 5`) to avoid
  repeated integer-to-double conversions.
- Order short-circuit conditions (`if A and B`) so the condition most likely to
  be false runs first (and for `A or B`, put the most likely true test first).
  In tight integer loops, nested `if` statements can be slightly faster.
- Private, local, and global variables have identical access cost.
- Constants (`constant MAX = 1000`) and comments carry zero runtime cost.

---

## Measuring Performance

Always measure before optimizing. Use `time()` for quick micro-benchmarks,
`with profile` for hot-spot discovery, and `eucoverage` for coverage:

```euphoria
atom t = time()
for i = 1 to 10000 do
    -- code under test
end for
? time() - t
```

---

## Loops, Subscripts & Sequence Operations

### Replace Multiplies with Additions in Hot Loops

```euphoria
-- Instead of:
for i = 0 to 199 do
    poke(buf + i * 320, 0)
end for

-- Prefer:
atom p = buf
for i = 0 to 199 do
    poke(p, 0)
    p += 320
end for
```

### Hoist Repeated Subscripts

```euphoria
-- Instead of four subscript operations per iteration:
for i = 1 to 1000 do
    y[a][i] = y[a][i] + 1
end for

-- Hoist the inner sequence reference (copies only a pointer, COW-safe):
sequence ya = y[a]
for i = 1 to 1000 do
    ya[i] += 1
end for
y[a] = ya
```

### Special-Case Optimizations

Euphoria optimizes these forms directly:

```euphoria
x + 1        -- faster than general x + y
1 + x        -- faster than general y + x
x * 2        -- faster than general x * y
2 * x        -- faster than general y * x
x / 2        -- faster than general x / y
floor(x / y) -- integer division is faster than floating-point x / y
floor(x / 2) -- faster than floor(x / y)

x = append(x, y)   -- amortized O(N) growth when assigned back to x
x = prepend(x, y)  -- faster than z = prepend(x, y)
x = x & y          -- faster than z = x & y when x is much larger than y
```

### Compound Assignment Operators

Use `op=` instead of repeating multi-subscripted expressions:

```euphoria
-- Instead of:
left_hand_side = left_hand_side * 3

-- Prefer:
left_hand_side *= 3
```

### Pre-Allocate with `repeat()`

When the final length is known ahead of time, allocate once with `repeat()`
instead of growing from `{}` with `append()`:

```euphoria
sequence x = repeat(0, 100)
for i = 1 to 100 do
    x[i] = i
end for
```

---

## Fast Built-Ins, Searching & Sorting

- **Memory:** `mem_copy()`, `mem_set()`
- **Sequences:** `append()`, `head()`, `insert()`, `remove()`, `repeat()`,
  `replace()`, `splice()`, `tail()`
- **Bitwise:** When `p` is a positive power of 2 and `x` is a non-negative
  32-bit integer, `and_bits(x, p - 1)` is faster than `remainder(x, p)`.
- **Trigonometry:** `arctan()` is faster than `arccos()` or `arcsin()`.
- **Searching:** `find()` is fastest for sequences up to ~50 elements. For
  larger lookups, use `std/map.e` (single thread) or `std/syncmap.e`
  (multi-threaded).
- **Sorting:** Use `std/sort.e` for general sorting, or `par_sort()` in
  `std/parallel.e` for large CPU-bound datasets across multiple cores.

---

## Parallelism & Zero-Copy Sharing

> [!TIP]
> On multi-core CPUs, **Euphoria MT** unlocks genuine linear speedups with no
> GIL:
> - Use **`par_map()` / `par_filter()` / `par_reduce()` / `par_sort()`** from
>   `std/parallel.e` for CPU-bound batch workloads.
> - Use **`shared_freeze()`** to share large read-only tables across worker
>   threads with zero per-thread full copies.
> - Batch work per channel message rather than sending one tiny integer at a
>   time.

---

## Cache Locality, C FFI & Translation (`euc`)

- Process large sequences in a single cache-friendly pass when performing
  multiple transformations rather than sweeping the whole sequence repeatedly.
- Offload tight inner kernels to C shared libraries via `open_dll()` /
  `define_c_func()` when each call performs substantial work (avoid FFI call
  overhead inside tiny per-element loops).
- Compile hot applications with the **[Euphoria to C Translator (`euc`)](translator.md)**
  — GCC/MinGW-w64 `-O2` or `-O3` typically yields 2x–5x+ speedups over `eui`
  on integer- and sequence-heavy workloads.

## See Also

- [Native Multithreading](threading.md)
- [Euphoria to C Translator (`euc`)](translator.md)
- [Debugging and Profiling](debugging.md)
