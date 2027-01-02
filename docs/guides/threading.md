# Native Multithreading in Euphoria

## Introduction

Euphoria MT extends Euphoria with **true OS-level native multithreading**
across both the interpreter (`eui`) and the Euphoria-to-C translator (`euc`),
on Linux (POSIX `pthreads`) and Windows (Win32 native threads, `SRWLOCK`, and
`CONDITION_VARIABLE` with zero external DLL dependencies).

Unlike cooperative multitasking (`Multitasking in Euphoria`), where tasks
share a single CPU core and switch only at `task_yield()` calls, native
threads created through `std/thread.e` are scheduled preemptively by the
operating system and execute in true parallel across multiple CPU cores.

## Architecture and Memory Safety

Traditional multithreaded languages share all global variables and heap objects
implicitly across threads, which leads to subtle data races and memory
corruption. Euphoria MT avoids this entire class of bugs by combining
Euphoria's value semantics with **per-thread isolated heaps and module globals**:

- **1:1 OS Threads:** Every thread created with `thread_create()` maps to a
  real operating system thread capable of saturating all CPU cores.
- **Isolated Per-Thread Heaps & Globals:** Each worker thread owns its own
  private allocator caches, VM state, and module-level variables. Mutating a
  local or global variable in one thread can never corrupt another thread's
  memory or trigger a reference-counting data race.
- **Parent Snapshot at Spawn:** When `thread_create()` is called, the worker
  receives an isolated snapshot of the spawning thread's initialized module
  globals. As a result, all standard library modules (`std/math.e`,
  `std/regex.e`, `std/filesys.e`, `std/text.e`, etc.) work out of the box
  inside worker threads.
- **Explicit Safe Communication:** To exchange data or coordinate work across
  threads, programs use explicit, race-free primitives:
  **direct mailboxes** (`thread_send` / `thread_recv`),
  **Go-style channels** (`chan_*` and `chan_select`),
  **synchronized shared variables** (`shared_*` and atomic `shared_add`),
  **zero-copy immutable sequences** (`shared_freeze` / `frozen_*`),
  **mutexes** (`mutex_*`), and **condition variables** (`cond_*`).

## Quick Start: Thread Lifecycle

To use native multithreading, include `std/thread.e`. Like `task_create()`,
`thread_create()` defaults to creating a thread in the `THREAD_SUSPENDED`
state until you call `thread_start()`. You may also pass `auto_start = 1` as
the third argument to start execution immediately.

Both **functions** (returning any Euphoria object) and **procedures** (returning
`0`) can be passed to `thread_create()`:

```euphoria
include std/thread.e
include std/io.e

function compute_square(integer n)
    return n * n
end function

constant WORKER_RID = routine_id("compute_square")

-- Option 1: create suspended, then start explicitly (familiar task_create style)
atom t1 = thread_create(WORKER_RID, {7})
thread_start(t1)

-- Option 2: create and start immediately (auto_start = 1)
atom t2 = thread_create(WORKER_RID, {12}, 1)

-- Wait for results: thread_join() returns {JOIN_OK, value} or {JOIN_ERROR, msg}
sequence r1 = thread_join(t1)
sequence r2 = thread_join(t2)

printf(1, "7^2 = %d, 12^2 = %d (host CPUs: %d)\n",
       {r1[2], r2[2], thread_cpu_count()})
```

Useful lifecycle helpers include:
- `thread_self()` — returns `0` on the main thread, or the worker's positive thread ID.
- `thread_status(tid)` — returns `THREAD_SUSPENDED`, `THREAD_RUNNING`,
  `THREAD_FINISHED`, `THREAD_ERROR`, or `THREAD_NOT_FOUND`.
- `thread_list()` — returns a sequence of active or unjoined thread IDs.
- `thread_join_all()` — waits for all running or finished worker threads.
- `thread_yield()` and `thread_sleep(seconds)` — yield or sleep only the calling OS thread.

## Per-Thread Direct Mailboxes

Every thread — including the main thread (ID `0`) — automatically has a
built-in, unbounded FIFO mailbox. Any thread can send any Euphoria value (atoms,
strings, nested sequences) directly to another thread by ID without creating an
extra channel handle:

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

Use `thread_try_recv()` for non-blocking polling; it returns
`{CHAN_OK, msg}` when a message is ready or `{CHAN_EMPTY, 0}` otherwise.

## Go-Style Channels and chan_select

Channels decouple producers and consumers and support classic concurrent
pipelines, fan-out/fan-in worker pools, and backpressure:

- **Unbuffered channel** (`chan_create(0)` or `chan_create()`): synchronous
  rendezvous — the sender blocks until a receiver accepts the value.
- **Buffered channel** (`chan_create(N)`): FIFO queue of capacity `N` —
  sends succeed immediately while space is available and block only when full.
- **Graceful shutdown:** calling `chan_close(ch)` wakes all waiting threads;
  receivers drain remaining buffered items and then receive `{CHAN_CLOSED, 0}`.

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

### Multiplexing with chan_select

`chan_select(cases, timeout_sec)` waits on multiple channel receives and/or
sends simultaneously, with an optional timeout (`-1` blocks indefinitely,
`0` polls without blocking, `> 0` waits up to `timeout_sec` seconds):

```euphoria
sequence res = chan_select({
    {SELECT_RECV, ch_fast},
    {SELECT_RECV, ch_slow},
    {SELECT_SEND, ch_out, 42}
}, 0.5)

switch res[1] do
    case SELECT_RECV then
        -- res[2] is the 1-based case index, res[3] is the received value
    case SELECT_SEND then
        -- res[2] is the 1-based case index that completed sending
    case SELECT_CLOSED then
        -- channel at res[2] was closed
    case SELECT_TIMEOUT then
        -- no channel became ready within 0.5 seconds
end switch
```

## Synchronized Shared Variables

When multiple threads need a shared counter, status flag, or structured state
without message passing, use `shared_*` handles. Values are safely copied
through a neutral runtime transport so no heap pointers ever cross thread
boundaries:

```euphoria
include std/thread.e

atom counter = shared_create(0)

procedure bump(atom sv, integer n)
    for i = 1 to n do
        atom ignored = shared_add(sv, 1)
    end for
end procedure

atom t1 = thread_create(routine_id("bump"), {counter, 5000}, 1)
atom t2 = thread_create(routine_id("bump"), {counter, 5000}, 1)
thread_join(t1)
thread_join(t2)

-- shared_get(counter) is guaranteed to equal 10000
shared_destroy(counter)
```

## Zero-Copy Immutable Shared Sequences (shared_freeze)

For large read-only datasets (lookup tables, matrices, dictionaries, or
configuration trees) shared by many worker threads, copying the whole sequence
per thread is wasteful. `shared_freeze(seq)` creates an immutable, read-only
shared structure backed by a reader-writer lock so all threads can inspect
individual elements, nested paths, and slices in parallel without copying the
entire dataset:

```euphoria
include std/thread.e

atom fz = shared_freeze({100, 200, {301, 302, 303}, 400})

-- Concurrent readers in any thread:
integer n    = frozen_len(fz)        -- 4 (O(1), zero copy)
object elem  = frozen_at(fz, {3, 2}) -- 302 (nested path lookup)
sequence sub = frozen_slice(fz, 1, 2) -- {100, 200}

-- When all threads are finished reading:
frozen_destroy(fz)
```

## Mutexes and Condition Variables

For synchronizing access to external resources (files, console sections, C
libraries, or multi-step invariants across multiple shared variables),
`std/thread.e` provides standard mutual exclusion locks (`mutex_*`) and
condition variables (`cond_*`):

```euphoria
include std/thread.e

atom mtx = mutex_create()
atom cv  = cond_create()
atom ready = shared_create(0)

-- Waiter pattern (always check the predicate inside a while loop):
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

## Reusable Thread Pools

Spawning a new OS thread for every tiny unit of work adds overhead. The
built-in thread pool API (`pool_create`, `pool_submit`, `pool_submit_proc`,
`pool_await`, `pool_map`, `pool_shutdown`) keeps a fixed team of worker
threads alive and distributes jobs over a buffered channel:

```euphoria
include std/thread.e

function double_it(integer x)
    return x * 2
end function

sequence pool = pool_create() -- defaults to thread_cpu_count() workers
sequence out  = pool_map(pool, routine_id("double_it"), {1, 2, 3, 4, 5})
-- out is {2, 4, 6, 8, 10} (order is always preserved)
pool_shutdown(pool)
```

## Error Handling and Isolated Try/Catch (std/try.e)

By default, Euphoria MT runs with the crash policy
`THREAD_CRASH_ISOLATE`. If a worker thread raises a runtime error (such as an
out-of-bounds subscript, type-check failure, or explicit `crash()`), the
error is captured cleanly instead of terminating the entire process:

- The worker transitions to `THREAD_ERROR`.
- `thread_join(tid)` returns `{JOIN_ERROR, error_message}`.
- `thread_error(tid)` returns the captured error string.
- If the main thread exits while worker threads are still running, Euphoria MT
  prints a clear diagnostic listing pending thread IDs so leaked
  workers never silently hang or fail unnoticed.

Call `thread_set_crash_policy(THREAD_CRASH_ABORT)` if you prefer worker
errors to terminate the whole program immediately (classic Euphoria behavior).

### Pure-Euphoria Try/Catch with std/try.e

Because worker threads isolate both runtime errors and global mutations,
`std/try.e` builds a lightweight try/catch helper directly on top of
`std/thread.e` with automatic rollback of partial global changes:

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

-- Or supply a default fallback value on error:
integer val = try_or(routine_id("parse_positive"), {-5}, 99) -- 99
```

## Hybrid Concurrency: Native Threads + Cooperative Tasks

Cooperative multitasking (`task_create`, `task_schedule`, `task_yield`)
is fully preserved and upgraded to be **thread-local**. Each native OS thread
owns its own independent cooperative task scheduler (implemented with POSIX
`ucontext` fibers on Linux and Win32 Fibers on Windows).

This enables **hybrid M:N concurrency**: you can spawn one OS thread per CPU
core with `thread_create()` and multiplex dozens of lightweight cooperative
`task_*` state machines inside each OS thread.

## C FFI and Callbacks in Multithreaded Programs

All dynamic library loading and C foreign-function calls (`open_dll`,
`define_c_func`, `define_c_proc`, `define_c_var`, `c_func`, `c_proc`,
and `call_back`) are thread-safe:

- Worker threads can invoke C functions concurrently without contending on
  global argument buffers.
- Euphoria callbacks created with `call_back()` work safely when invoked from
  worker threads (for example, C `qsort` comparators or Win32 window
  procedures).
- Even if an external C library spawns its own native OS thread (a "foreign C
  thread" not created by `thread_create`) and invokes a Euphoria callback on
  that thread, the runtime automatically attaches an isolated Euphoria thread
  context on first entry and cleans it up when the foreign OS thread exits.

## Cooperative Tasks vs. Native Threads

| Feature | Cooperative Tasks (`std/task.e`) | Native Threads (`std/thread.e`) |
| --- | --- | --- |
| Scheduling | Cooperative (`task_yield`) | Preemptive OS scheduler |
| Multi-core CPU parallelism | No (single OS thread) | Yes (1:1 OS threads across all cores) |
| Blocking I/O or C FFI | Blocks all tasks on that thread | Only blocks the calling OS thread |
| Global variables | Shared among tasks on the same OS thread | Isolated per thread (snapshot at spawn) |
| Communication | Shared globals / queues | Mailboxes, channels, `shared_*`, `shared_freeze` |
| Error isolation | Fatal error ends the thread/process | Isolated per thread (`JOIN_ERROR` / `std/try.e`) |

## Bundled Threading Demos

Nine progressive, self-contained demonstrations are included under
`demo/threads/` covering every feature from basic thread creation to thread
pools, `chan_select`, `shared_freeze`, `std/try.e`, hybrid tasks + C FFI
callbacks, and a multithreaded native Win32 GUI application.

## See Also

- Library Reference: `Native Multithreading` (`std/thread.e`)
- Library Reference: `Isolated Try/Catch` (`std/try.e`)
- Mini-Guide: `Multitasking in Euphoria` (`std/task.e`)
