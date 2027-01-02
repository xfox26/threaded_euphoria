# Runtime Internals

Euphoria MT consists of four binary components:

- **Interpreter (`eui`):** Parses source into Intermediate Language (IL) and executes it immediately via the C backend.
- **Translator (`euc`):** Converts IL into C source and compiles it with GCC / MinGW-w64.
- **Backend (`eub`):** Executes pre-parsed `.il` files produced by `eushroud` or embedded by `eubind`.
- **Runtime Library (`eu.a` / `euso.a`):** Provides builtins, allocator, threading, and cooperative task support for translated programs.

## Euphoria MT Multithreaded Runtime Architecture

Classic OpenEuphoria stored VM registers, allocator free-lists, I/O state, and task scheduler globals in process-wide C static variables. **Euphoria MT** refactors this runtime around true 1:1 OS threading with zero lock contention on normal Euphoria execution:

- **Consolidated Per-Thread TLS (`eu_rt_tls_t`):** Defined in `source/be_tls.h`. Every thread owns an isolated `eu_rt_tls_t` block containing:
  - Public ABI prefix (`eu_rt_tls_public_t`) for slice targets, file caches, and user globals pointer.
  - Allocator free-lists and double caches (`f_d_list`, `f_double_blocks`, `f_pb_free`).
  - Interpreter VM state (`f_tpc`, `f_expr_stack`, `f_expr_top`, `f_fe`).
  - Cooperative task scheduler state (`f_eu_sched`, `f_tcb`, `f_current_task`).
  - Thread identity, error-capture `jmp_buf`, symtab state, PRNG seed, and runtime I/O buffers.
- **Low-Overhead TLS Access:** On **Linux/POSIX**, `eu_rt_tls_t` uses a native `_Thread_local` struct (zero indirection). On **Windows x64/x86**, it uses a single `TlsAlloc()` slot with inline TEB `TlsSlots` access (`%gs:0x1480` on x64, `%fs:0xE10` on x86, falling back to `TlsGetValue` for slot indices `>= 64`).
- **Isolated Heaps & Module Globals:** Each spawned worker thread receives its own isolated heap and a deep-copied snapshot of initialized module globals, so reference counting and copy-on-write (COW) sequence mutations never race across threads.
- **POSIX `<ucontext.h>` Cooperative Task Fibers:** On Linux, `source/be_task.c` runs each cooperative `task_*` fiber on its own `ucontext_t` stack (`getcontext` / `makecontext` / `swapcontext`), allowing cooperative multitasking inside any OS thread (hybrid M:N-style concurrency).
- **Native ARM64 & ARMv7 `CallBack()` Trampolines:** `source/be_machine.c` emits native machine-code trampolines for both **AArch64 (`EARM64`)** and **ARMv7 / `armhf` (`EARM`)** in addition to x86 and x86-64, so C callbacks work natively across all 6 official platforms.

See the [Native Multithreading Guide](../guides/threading.md) for the user-facing concurrency API (`std/thread.e`, `std/parallel.e`, `std/syncmap.e`, `std/try.e`).

## C Representation of a Euphoria Object

Every runtime `object` is stored in a pointer-sized signed integer (`intptr_t`): either an immediate unboxed integer or a tagged pointer to a heap-allocated `struct s1` (sequence) or `struct d` (double).

On **32-bit platforms**, immediate integers span **`-2^30` to `2^30 - 1`** (`0xC0000000` to `0x3FFFFFFF`):

```text
32-bit object value range:
   -4*2^29  -3*2^29  -2*2^29-1  -2^29    0     1*2^29  2*2^29  3*2^29  4*2^29
      *--------*--------*--------*-------*-------*-------*-------*-------o
                        o NOVALUE = -2*2^29 - 1 (0xBFFFFFFF)
                        o<--------- ATOM_INT ---------[ -2^30 .. 2^30 )-->o
               |<------------------ ATOM_DBL ----------------------------->o
  --->|        |<-- IS_SEQUENCE [ 0x80000000 .. 0x9FFFFFFF ]
      | DBL    |<-- [ 0xA0000000 .. 0xBFFFFFFE ]
```

On **64-bit platforms**, the same tagging scheme uses 64-bit words (`source/execute.h`):

- `MININT`: `-2^62` (`0xC000000000000000`)
- `MAXINT`: `2^62 - 1` (`0x3FFFFFFFFFFFFFFF`)

`NOVALUE` is a sentinel meaning either an uninitialized variable or the terminator immediately after the last element of a sequence.

Pointers are 8-byte aligned so unused low bits allow encoding `struct s1` pointers and `struct d` pointers cleanly outside the immediate integer range.

## Sequence and Double Structures

```c
// Sequence header (struct s1)
struct s1 {
    object_ptr base;     // shifted so base[1] is the first element
    long length;         // current number of elements
    long ref;            // reference count (freed when ref reaches 0)
    long postfill;       // spare capacity at the end of the allocation
    cleanup_ptr cleanup; // optional destructor routine
};
```

In memory, a sequence allocation lays out:

```text
| header (base, length, ref, postfill, cleanup) | pre-fill | base[1..$] | NOVALUE | post-fill |
```

- **Pre-fill space** lets `prepend()` and slicing from the front run in `O(1)` by moving `base`.
- **Post-fill space** lets `append()` run in amortized `O(1)` by incrementing `length` and decrementing `postfill`.
- **Reference count (`ref`)** powers copy-on-write: mutations check `ref > 1` and clone only when shared.

```c
// Double header (struct d)
struct d {
    double dbl;          // IEEE 754 floating-point value
    long ref;            // offset matches struct s1.ref
    cleanup_ptr cleanup; // optional destructor routine
};
```

> [!NOTE]
> `struct d` and `struct s1` keep `ref` at the same offset (with adjusted field ordering on 64-bit builds) so generic reference-counting helpers can operate uniformly on both.

## Core Object Macros

Always guard checks against `NOVALUE` before calling `IS_SEQUENCE(o)`:

```c
if (IS_ATOM_INT(foo)) {
    // immediate integer
} else if (IS_ATOM_DBL(foo)) {
    // encoded pointer to struct d
} else {
    // encoded pointer to struct s1 (assuming foo != NOVALUE)
}
```

| Macro / Helper | Purpose |
| :--- | :--- |
| `IS_ATOM_INT(o)` | True if `o` is an immediate integer (not an encoded pointer). |
| `IS_ATOM_DBL(o)` | True if `o` is an encoded `struct d *` (requires `!IS_ATOM_INT(o)`). |
| `IS_ATOM(o)` | True if `o` is an integer or double. |
| `IS_SEQUENCE(o)` | True if `o` is an encoded `struct s1 *` (requires `o != NOVALUE`). |
| `IS_DBL_OR_SEQUENCE(o)` | True if `o` is an encoded pointer of either kind. |
| `MAKE_INT(x)` / `MAKE_UINT(x)` | Wrap C integers into a Euphoria `object` (promoting to double if needed). |
| `MAKE_SEQ(sptr)` / `MAKE_DBL(dptr)` | Encode a heap struct pointer into an `object`. |
| `SEQ_PTR(o)` / `DBL_PTR(o)` | Decode an `object` back to `struct s1 *` / `struct d *`. |
| `NewS1(len)` / `NewString(s)` / `NewDouble(d)` | Allocate new sequences, byte strings, and doubles in the current thread's heap. |

## Overflow Check and `HIGH_BITS`

`HIGH_BITS` equals `MININT` (`0xC0000000` on 32-bit, `0xC000000000000000` on 64-bit). Because adding `HIGH_BITS` maps all immediate integers into negative signed values and rotates out-of-range values into non-negative values, overflow can be checked in a single branch:

```c
(c + HIGH_BITS) >= 0   // equivalent to (c > MAXINT) || (c < MININT)
```

## Parser Tokens and Sample Backend Opcodes

The Euphoria front-end represents tokens as 2-element sequences `{<class>, <value>}` (token classes live in `source/reswords.e`). After parsing, it emits compact IL opcodes executed by the backend or translated to C:

| Opcode | Layout | Behavior |
| :--- | :--- | :--- |
| `IF` | `[IF] [test] [fail_addr]` | Jumps to `fail_addr` if `test` is `0`; otherwise falls through. |
| `INTEGER_CHECK` | `[INTEGER_CHECK] [ptr]` | Aborts with type-check error if `*ptr` is outside the `integer` range. |
| `ATOM_CHECK` | `[ATOM_CHECK] [ptr]` | Aborts with type-check error if `*ptr` is not an atom. |
| `IS_AN_INTEGER` | `[IS_AN_INTEGER] [ptr] [dst]` | Stores `1` in `*dst` if `*ptr` is an `integer`, else `0`. |
