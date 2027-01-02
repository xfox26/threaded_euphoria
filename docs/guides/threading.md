# Native Multithreading in Euphoria MT

**Euphoria MT** brings true **1:1 OS-level native multithreading** to both the
interpreter (`eui`) and the Euphoria-to-C translator (`euc`) — using POSIX
`pthreads` on Linux and native Win32 threads (`_beginthreadex`, `SRWLOCK`, and
`CONDITION_VARIABLE`) on Windows with zero external DLL dependencies.

> [!NOTE]
> Compiler requirement for `euc`: **GCC** (Linux) or **MinGW-w64 GCC `msvcrt`**
> (Windows). Open Watcom, DOS32, and Windows 95/98/ME are not supported — see
> [Installing Euphoria MT](../intro/installing.md) and
> [Euphoria to C Translator](translator.md).

---

## 1. Execution & Memory Model

Traditional multithreaded runtimes share mutable global variables and heap
objects implicitly across threads, inviting subtle data races and memory
corruption. Euphoria MT eliminates that class of bugs by combining value
semantics with **per-thread isolation**:

- **No GIL (True Parallelism):** Every thread created with `thread_create()`
  maps to a real operating system thread scheduled preemptively across all CPU
  cores.
- **Isolated Per-Thread Heaps & Globals (`_Thread_local`):** Every worker owns
  its own allocator free-lists, double cache, VM scratch state, and module/global
  variable storage. Reference counting stays non-atomic and fast on the hot path.
- **Parent Snapshot at Spawn:** When `thread_create()` runs, the worker receives
  a deep-copied snapshot of the parent thread's initialized module and global
  variables, so standard library modules (`std/math.e`, `std/regex.e`,
  `std/text.e`, `std/filesys.e`, etc.) work out of the box inside workers.
- **Hybrid M:N Concurrency:** Every OS thread owns its own independent
  cooperative `task_*` scheduler (POSIX `<ucontext.h>` fibers on Linux, Win32
  Fibers on Windows).
- **Explicit Race-Free Communication:** Threads exchange data exclusively
  through synchronized primitives:
  - **Channels** (`chan_*`, `chan_select()`) — Go-style buffered/unbuffered
    queues backed by neutral wire transport.
  - **Direct mailboxes** (`thread_send()`, `thread_recv()`, `thread_try_recv()`).
  - **Synchronized shared slots** (`shared_*`, atomic `shared_add()`).
  - **Zero-copy immutable snapshots** (`shared_freeze()`, `frozen_*`).
  - **Mutexes & condition variables** (`mutex_*`, `cond_*`).

---

## 2. Concurrency Decision Matrix

Choose the highest-level primitive that fits your task:

| Module / Mechanism | Best For | Scheduling | Shared Mutable State |
| :--- | :--- | :--- | :--- |
| **`std/thread.e`** | Worker pipelines, channels, `chan_select()`, custom pools, locks, mailboxes | Preemptive 1:1 OS threads | Explicit (`chan_*`, `shared_*`, `mutex_*`, `frozen_*`) |
| **`std/parallel.e`** | Declarative CPU-bound data parallelism (`par_map`, `par_filter`, `par_reduce`, `par_sort`, `par_walk_dir`) | Managed worker pool | None (pure inputs/outputs) |
| **`std/try.e`** | Structured error isolation & automatic global rollback (`try_call`, `try_proc`, `try_or`) | One-shot isolated OS thread | None (isolated snapshot) |
| **`std/process.e`** | Running external commands with timeouts and deadlock-free stdout/stderr streaming | 2 reader threads + `cancel_token` | None (channel-collected) |
| **`std/syncmap.e`** | Shared concurrent key-value map across multiple OS threads (sharded locking) | Any OS threads | Synchronized internally (`mutex_*` + `shared_*`) |
| **`std/task.e`** | Lightweight cooperative state machines, games, timers on a single OS thread | Cooperative (`task_yield()`) | Shared globals within the owning OS thread |

> [!TIP]
> Start with `std/parallel.e` for batch CPU workloads, `std/process.e` for
> subprocesses, `std/syncmap.e` for shared dictionaries, and `std/try.e` for
> isolated error traps. Drop down to `std/thread.e` when building custom
> pipelines, services, or cancellation trees.

---

## 3. Standard Library Thread-Safety Matrix

Matches the verified module badges in `docs/docs.json`:

| Badge | Meaning | Modules |
| :--- | :--- | :--- |
| **`thread-safe`** | Safe to use concurrently across OS threads (synchronized internally or pure/stateless) | `std/thread.e`, `std/parallel.e`, `std/try.e`, `std/syncmap.e`, `std/process.e`, `std/datetime.e`, `std/filesys.e`, `std/os.e`, `std/pretty.e`, `std/types.e`, `std/utils.e`, `std/sequence.e`, `std/search.e`, `std/sort.e`, `std/convert.e`, `std/get.e`, `std/serialize.e`, `std/text.e`, `std/wildcard.e`, `std/base64.e`, `std/math.e`, `std/mathcons.e`, `std/stats.e`, `std/scinot.e`, `std/hash.e`, `std/flags.e`, `std/net/socket.e`, `std/net/http.e`, `std/net/dns.e`, `std/net/url.e`, `std/net/common.e`, `std/memconst.e`, `std/error.e`, `std/graphcst.e`, `euphoria/info.e`, `euphoria/keywords.e` |
| **`isolated-per-thread`** | Safe in workers when each thread uses its own handles/state; do **not** transfer handles across threads | `std/task.e`, `std/cmdline.e`, `std/pipeio.e`, `std/regex.e`, `std/locale.e`, `std/localeconv.e`, `std/fenv.e`, `std/rand.e`, `std/primes.e`, `std/map.e`, `std/stack.e`, `std/eumem.e`, `euphoria/syncolor.e`, `euphoria/tokenize.e` |
| **`serialized`** | Requires external synchronization (mutex or dedicated owner thread) when sharing the same resource | `std/console.e`, `std/io.e`, `std/eds.e`, `std/dll.e`, `std/machine.e` |
| **`deprecated`** | Legacy API kept for transition; migrate to its thread-safe replacement | `std/socket.e` (use `std/net/socket.e`) |
| **`single-thread`** | Process-global, UI, testing, or debugger facility intended for a single thread | `std/graphics.e`, `std/image.e`, `std/unittest.e`, `euphoria/debug/debug.e`, `std/win32/msgbox.e`, `std/win32/sounds.e` |

> [!WARNING]
> Never pass `isolated-per-thread` handles (such as `std/map.e`, `std/stack.e`,
> `std/regex.e`, or `std/eumem.e` handles) through channels, mailboxes, or
> `shared_*` slots. Pass plain Euphoria sequences/atoms or use `std/syncmap.e`.

---

## 4. Quick Start & Thread Lifecycle

Include `std/thread.e`. Like `task_create()`, `thread_create()` defaults to
creating a thread in `THREAD_SUSPENDED` until `thread_start()` is called. Pass
`auto_start = 1` as the third argument to start immediately.

Both **functions** (returning any Euphoria object) and **procedures** (returning
`0`) are supported:

```euphoria
include std/thread.e

function compute_square(integer n)
    return n * n
end function

constant WORKER_RID = routine_id("compute_square")

-- Option 1: create suspended, then start explicitly (familiar task_create style)
atom t1 = thread_create(WORKER_RID, {7})
thread_start(t1)

-- Option 2: create and start immediately (auto_start = 1)
atom t2 = thread_create(WORKER_RID, {12}, 1)

-- thread_join() returns {JOIN_OK, value} or {JOIN_ERROR, message}
sequence r1 = thread_join(t1)
sequence r2 = thread_join(t2)

printf(1, "7^2 = %d, 12^2 = %d (host CPUs: %d)\n",
       {r1[2], r2[2], thread_cpu_count()})
```

### Status & Control Constants

| Group | Constants |
| :--- | :--- |
| Thread status | `THREAD_NOT_FOUND = -1`, `THREAD_SUSPENDED = 0`, `THREAD_RUNNING = 1`, `THREAD_FINISHED = 2`, `THREAD_ERROR = 3` |
| Crash policy | `THREAD_CRASH_ISOLATE = 0` (default), `THREAD_CRASH_ABORT = 1` |
| Channel / Mailbox | `CHAN_CLOSED = -1`, `CHAN_EMPTY = 0`, `CHAN_FULL = 0`, `CHAN_OK = 1` |
| `chan_select()` | `SELECT_CLOSED = -1`, `SELECT_TIMEOUT = 0`, `SELECT_RECV = 1`, `SELECT_SEND = 2` |
| Join / Await | `JOIN_ERROR = 0` (`{JOIN_ERROR, msg}`), `JOIN_OK = 1` (`{JOIN_OK, value}`) |

### Lifecycle & Introspection Routines

- `thread_create(rid, args = {}, auto_start = 0)` — create a worker thread.
- `thread_start(tid)` — start a suspended thread.
- `thread_join(tid)` — wait for completion and return `{JOIN_OK, value}` or `{JOIN_ERROR, message}`.
- `thread_join_all()` — wait for all remaining spawned worker threads.
- `thread_self()` — return `0` on the main thread, or the worker's positive thread ID.
- `thread_status(tid)`, `thread_error(tid)`, `thread_list()` — inspect thread state.
- `thread_yield()`, `thread_sleep(seconds)` — yield or sleep only the calling OS thread.
- `thread_cpu_count()` — detect available logical CPU cores.
- `thread_set_crash_policy(policy)`, `thread_get_crash_policy()` — configure worker failure handling.
- `thread_dump()` — return a formatted diagnostic snapshot listing all known threads, status labels, self marker, and captured error messages.

---

## 5. Per-Thread Direct Mailboxes

Every thread — including the main thread (`tid = 0`) — has a built-in FIFO
mailbox. You can send any Euphoria value (atoms, strings, nested sequences)
directly by thread ID without allocating a separate channel:

```euphoria
include std/thread.e

procedure echo_worker(atom parent_tid)
    while 1 do
        object msg = thread_recv()
        if equal(msg, "QUIT") then
            exit
        end if
        thread_send(parent_tid, {"ECHO", thread_self(), msg})
    end while
end procedure

atom w = thread_create(routine_id("echo_worker"), {thread_self()}, 1)
thread_send(w, "Hello from main!")
sequence reply = thread_recv()
thread_send(w, "QUIT")
thread_join(w)
```

Use `thread_try_recv()` for non-blocking polling; it returns `{CHAN_OK, msg}`
when a message is ready or `{CHAN_EMPTY, 0}` otherwise.

---

## 6. Go-Style Channels and `chan_select()`

Channels decouple producers and consumers with built-in backpressure:

- **Unbuffered channel** (`chan_create(0)` or `chan_create()`): synchronous
  rendezvous — sender blocks until a receiver accepts the value.
- **Buffered channel** (`chan_create(N)`): FIFO queue of capacity `N`.
- **Graceful shutdown:** `chan_close(ch)` wakes all waiters; receivers drain
  remaining buffered items and then receive `{CHAN_CLOSED, 0}`.

Available routines: `chan_create()`, `chan_send()`, `chan_try_send()`,
`chan_recv()`, `chan_try_recv()`, `chan_close()`, `chan_is_closed()`,
`chan_len()`, `chan_cap()`, `chan_destroy()`, and `chan_select()`.

```euphoria
include std/thread.e

procedure producer(atom ch, integer count)
    for i = 1 to count do
        chan_send(ch, i * 10)
    end for
    chan_close(ch)
end procedure

atom ch = chan_create(4)
atom t  = thread_create(routine_id("producer"), {ch, 5}, 1)

integer total = 0
while 1 do
    sequence item = chan_recv(ch)
    if item[1] = CHAN_CLOSED then
        exit
    end if
    total += item[2]
end while

thread_join(t)
chan_destroy(ch)
```

### Multiplexing with `chan_select()`

`chan_select(cases, timeout_sec = -1)` waits across multiple receive and/or
send cases simultaneously (`-1` blocks indefinitely, `0` polls immediately,
`> 0` waits up to `timeout_sec` seconds):

```euphoria
sequence res = chan_select({
    {SELECT_RECV, ch_fast},
    {SELECT_RECV, ch_slow},
    {SELECT_SEND, ch_out, 42}
}, 0.5)

switch res[1] do
    case SELECT_RECV then
        -- res[2] is 1-based case index, res[3] is the received value
    case SELECT_SEND then
        -- res[2] is 1-based case index that completed sending
    case SELECT_CLOSED then
        -- channel at res[2] was closed
    case SELECT_TIMEOUT then
        -- no channel became ready within 0.5 seconds
end switch
```

---

## 7. Synchronized Shared Values & Zero-Copy Frozen Data

### Mutable Synchronized Slots (`shared_*`)

Use `shared_create(initial_val = 0)`, `shared_get(sv)`, `shared_set(sv, val)`,
atomic `shared_add(sv, delta)`, and `shared_destroy(sv)` for shared counters,
flags, or structured state:

```euphoria
include std/thread.e

atom counter = shared_create(0)

procedure bump(atom sv, integer n)
    for i = 1 to n do
        shared_add(sv, 1)
    end for
end procedure

atom t1 = thread_create(routine_id("bump"), {counter, 5000}, 1)
atom t2 = thread_create(routine_id("bump"), {counter, 5000}, 1)
thread_join(t1)
thread_join(t2)

-- shared_get(counter) is guaranteed to equal 10000
shared_destroy(counter)
```

### Zero-Copy Immutable Snapshots (`shared_freeze()`)

For large read-only datasets (lookup tables, matrices, configuration trees)
read by many workers, `shared_freeze(val)` stores an immutable snapshot once and
allows concurrent readers to query elements, nested paths, and slices without
copying the entire sequence:

```euphoria
include std/thread.e

atom fz = shared_freeze({100, 200, {301, 302, 303}, 400})

integer n    = frozen_len(fz)          -- 4 (O(1), zero copy)
object elem  = frozen_at(fz, {3, 2})   -- 302 (nested path lookup)
sequence sub = frozen_slice(fz, 1, 2)  -- {100, 200}
-- frozen_get(fz) materializes a full copy if needed

frozen_destroy(fz)
```

---

## 8. Mutexes & Condition Variables

For external resources (files, console sections, C libraries) or multi-step
invariants spanning multiple shared variables, use `mutex_*` (`mutex_create`,
`mutex_lock`, `mutex_trylock`, `mutex_unlock`, `mutex_destroy`) and `cond_*`
(`cond_create`, `cond_wait`, `cond_timedwait`, `cond_signal`, `cond_broadcast`,
`cond_destroy`):

```euphoria
include std/thread.e

atom mtx   = mutex_create()
atom cv    = cond_create()
atom ready = shared_create(0)

-- Waiter pattern (always re-check the predicate inside a while loop):
mutex_lock(mtx)
while shared_get(ready) = 0 do
    cond_wait(cv, mtx) -- or cond_timedwait(cv, mtx, 1.0)
end while
mutex_unlock(mtx)

-- Signaler pattern:
mutex_lock(mtx)
shared_set(ready, 1)
cond_broadcast(cv) -- or cond_signal(cv) to wake a single waiter
mutex_unlock(mtx)
```

---

## 9. Reusable Worker Pools (`pool_*`)

Spawning a new OS thread for every tiny unit of work adds overhead. Worker pools
keep a fixed team of threads alive over a buffered job queue:

- `pool_create(num_workers = 0, queue_cap = 0)` — `0` defaults to `thread_cpu_count()`.
- `pool_size(pool)` — return worker count.
- `pool_submit(pool, rid, args = {})` — submit a function and return a future handle.
- `pool_submit_proc(pool, rid, args = {}, want_future = 0)` — submit a procedure.
- `pool_await(fut)` — wait for a future (`{JOIN_OK, val}` or `{JOIN_ERROR, msg}`).
- `pool_map(pool, rid, items)` — parallel map preserving input order.
- `pool_shutdown(pool)` — drain queued jobs and join all pool workers.

```euphoria
include std/thread.e

function double_it(integer x)
    return x * 2
end function

sequence pool = pool_create()
sequence out  = pool_map(pool, routine_id("double_it"), {1, 2, 3, 4, 5})
-- out is {2, 4, 6, 8, 10}
pool_shutdown(pool)
```

---

## 10. Cooperative Cancellation (`cancel_token`)

Zero-busy-wait cancellation tokens integrate directly with `chan_select()`:

- `cancel_create(timeout_sec = -1)` — create a token with optional deadline (`-1` = none).
- `cancel_fire(tok)` — idempotently cancel and immediately wake all waiters via `chan_close()`.
- `cancel_is_set(tok)` — return `1` if canceled or deadline elapsed, `0` otherwise.
- `cancel_chan(tok)` — return the underlying channel handle for `chan_select({{SELECT_RECV, cancel_chan(tok)}, ...})`.
- `cancel_wait(tok, timeout_sec = -1)` — block until canceled (`1`) or timeout (`0`).
- `cancel_destroy(tok)` — release internal handles.

---

## 11. High-Level Concurrency Modules

### Data Parallelism (`std/parallel.e`)

Declarative helpers built atop `pool_*`:

- `par_map(items, rid, workers = 0)` — parallel map preserving input order.
- `par_filter(items, pred_rid, workers = 0)` — parallel filter preserving input order.
- `par_reduce(items, map_rid, combine_rid, init_val = 0, workers = 0)` — parallel map + deterministic left-to-right fold.
- `par_sort(items, workers = 0)` — parallel chunk sorting with deterministic k-way merge.
- `par_walk_dir(root_dir, match_rid = -1, workers = 0)` — recursive directory walk traversing top-level subdirectories in parallel.

### Async Subprocesses (`std/process.e`)

Deadlock-free subprocess runner using two concurrent reader threads (`stdout`
and `stderr`), a unified channel, and a `cancel_token`:

- `process_run(cmd, timeout_sec = -1, on_chunk_rid = -1)` — returns `{status, exit_code, stdout_data, stderr_data}` (`PROC_OK = 0`, `PROC_TIMEOUT = -1`, `PROC_SPAWN_ERR = -2`). Optional streaming callback: `procedure(integer stream_tag, sequence data)`.

### Concurrent Map (`std/syncmap.e`)

Sharded, thread-safe key-value map (`namespace syncmap`) aligned with
`std/map.e` naming for low-friction migration (`include std/map.e` →
`include std/syncmap.e as map`):

- `new(num_shards = 16)`, `put(m, key, val, op = PUT)`, `add(m, key, delta)`, `get(m, key, default_val = 0)`, `has(m, key)`, `remove(m, key)`, `clear(m)`, `size(m)`, `keys(m, sorted_result = 0)`, `values(m, key_list = 0, default_values = 0)`, `pairs(m, sorted_result = 0)`, `syncmap:delete(m)`.

---

## 12. Error Policies & Isolated Try/Catch (`std/try.e`)

By default, Euphoria MT runs with `THREAD_CRASH_ISOLATE`:

- Runtime errors inside a worker are caught via `setjmp`, stored as
  `THREAD_ERROR`, and returned by `thread_join()` / `pool_await()` as
  `{JOIN_ERROR, message}` without terminating the process.
- Call `thread_error(tid)` to inspect a worker's captured error string.
- If the main thread exits while workers are still active, Euphoria MT prints a
  diagnostic listing pending thread IDs.
- Call `thread_set_crash_policy(THREAD_CRASH_ABORT)` to terminate immediately
  on any worker failure (classic Euphoria behavior).

`std/try.e` builds ergonomic error isolation with automatic global-state
rollback directly on top of `std/thread.e`:

- `try_call(rid, args = {})` — returns `{TRY_OK, value}` or `{TRY_ERROR, message}`.
- `try_proc(rid, args = {})` — returns `{TRY_OK, 0}` or `{TRY_ERROR, message}`.
- `try_or(rid, args = {}, fallback = 0)` — returns the computed value, or `fallback` on failure.

```euphoria
include std/try.e
include std/error.e

function parse_positive(integer x)
    if x <= 0 then
        crash("value must be positive")
    end if
    return x * 10
end function

sequence res = try_call(routine_id("parse_positive"), {-5})
if res[1] = TRY_ERROR then
    -- res[2] contains "value must be positive"
end if

integer val = try_or(routine_id("parse_positive"), {-5}, 99) -- 99
```

> [!IMPORTANT]
> **Translated `euc` release builds:** `RTFatal` and `crash()` errors are
> always captured in both `eui` and `euc`. In `euc` release builds (without
> `-debug`), integer divide-by-zero and bounds checks compile into raw C
> operations (hardware `SIGFPE`/OOB).

---

## 13. Hybrid Concurrency: Native Threads + Cooperative Tasks

Cooperative multitasking (`task_create()`, `task_schedule()`, `task_yield()`)
is preserved and made **thread-local**. Each OS thread runs its own independent
cooperative scheduler (POSIX `<ucontext.h>` fibers on Linux, Win32 Fibers on
Windows), letting you combine multi-core OS threads with lightweight state
machines inside each thread.

See [Cooperative Multitasking](tasking.md) for details.

---

## 14. C FFI, Zero-Config Libraries & Foreign Thread Callbacks

- `open_dll()`, `define_c_func()`, `define_c_proc()`, `define_c_var()`,
  `c_func()`, `c_proc()`, and `call_back()` are thread-safe.
- **Zero-config library discovery:** for relative library names, `open_dll()`
  checks `<eu_root>/lib/<name>` relative to the running executable
  (`/proc/self/exe` on Linux, `GetModuleFileName` on Windows) before falling
  back to the OS loader — no `LD_LIBRARY_PATH` or `SetDllDirectoryW` required.
- **Foreign C threads** (threads spawned inside external C libraries such as
  Paho MQTT or audio engines) **auto-attach** an isolated Euphoria thread
  context on first callback entry and clean it up automatically when the OS
  thread exits.
- Inside foreign-thread callbacks, **never** mutate ordinary module globals;
  publish results through `chan_send()`, `thread_send()`, `shared_*`, or
  `mutex_*`.
- On **32-bit Windows (`windows-x86`)**, prefix `cdecl` names with `'+'` in both
  `define_c_*` and `call_back({'+', rid})`.

---

## 15. Best Practices & Demos

1. Prefer **channels (`chan_*`) and `std/parallel.e` / `pool_map()`** over manual mutexes.
2. Always **join threads / shut down pools** before exiting and destroy handles you allocate.
3. Use **`shared_freeze()`** for large read-only tables and configs accessed by many workers.
4. Batch work per message so hot loops stay free of cross-thread synchronization overhead.
5. On **Linux**, validate concurrent programs and C extensions with ThreadSanitizer (`TSan`) and AddressSanitizer (`ASan`).

Nine progressive, self-contained demonstrations live under `demo/threads/`
covering thread lifecycles, mailboxes, channels, `std/try.e`, `chan_select()` +
condvars, worker pools + `shared_freeze()`, hybrid `task_*` + foreign C-thread
callbacks, stress benchmarks, and a multithreaded Win32 GUI app.

## See Also

- [Migrating from OpenEuphoria 4.x](migration_from_oe4.md)
- [Cooperative Multitasking](tasking.md)
- [Euphoria to C Translator](translator.md)
- [API Reference: `std/thread.e`](../std_thread.html)
- [API Reference: `std/parallel.e`](../std_parallel.html)
- [API Reference: `std/try.e`](../std_try.html)
- [API Reference: `std/syncmap.e`](../std_syncmap.html)
- [API Reference: `std/process.e`](../std_process.html)
