# Native Multithreading in Threaded Euphoria

Threaded Euphoria adds true **1:1 OS-level parallel execution** (POSIX `pthreads` on Linux; native Win32 `_beginthreadex`, `SRWLOCK`, and `CONDITION_VARIABLE` on Windows with zero external DLLs) to both the interpreter (`eui`) and the C translator (`euc`).

> **Compiler requirement for `euc`:** **GCC** (Linux) or **MinGW-w64 GCC `msvcrt`** (Windows). **Open Watcom**, **DOS**, and **Windows 95/98/ME** are no longer supported — see [README.md](../README.md#installing-the-c-compiler-required-for-euc) and [docs/installing.txt](./installing.txt) for per-platform setup.

---

## 1. Execution & Memory Model

- **No GIL:** worker threads execute simultaneously across all CPU cores.
- **Per-thread isolated heaps & globals (`_Thread_local`):** every worker thread owns its own allocator free-lists, double cache, runtime scratch state, and module/global variable storage. Reference counting stays non-atomic and fast on the hot path.
- **Parent snapshot clone:** when `thread_create()` runs, the worker receives a deep copy of the parent thread's initialized module/global variables so `std/*.e` lookup tables and user constants work out of the box.
- **Hybrid M:N concurrency:** each OS thread runs its own independent cooperative `task_*` scheduler (POSIX `<ucontext.h>` fibers on Linux, Win32 Fibers on Windows).
- **Explicit message passing & synchronization:** threads never share mutable Euphoria variables implicitly. Communicate safely using:
  - **Channels** (`chan_*`, `chan_select`) — Go-style buffered/unbuffered queues backed by neutral wire transport (`eu_msg_t`).
  - **Per-thread mailboxes** (`thread_send`, `thread_recv`, `thread_try_recv`).
  - **Synchronized shared slots** (`shared_*`, `shared_add`).
  - **Zero-copy immutable snapshots** (`shared_freeze`, `frozen_*`).
  - **Locks & condition variables** (`mutex_*`, `cond_*`).

---

## 2. Quick Start

```euphoria
include std/thread.e

function worker(integer x)
    return x * x
end function

atom t1 = thread_create(routine_id("worker"), {6}, 1) -- auto_start = 1
atom t2 = thread_create(routine_id("worker"), {7}, 1)

sequence r1 = thread_join(t1) -- {JOIN_OK, 36}
sequence r2 = thread_join(t2) -- {JOIN_OK, 49}

printf(1, "%d + %d = %d\n", {r1[2], r2[2], r1[2] + r2[2]})
```

---

## 3. `std/thread.e` API Reference

### Constants

| Group | Constants |
| :--- | :--- |
| Thread status | `THREAD_NOT_FOUND = -1`, `THREAD_SUSPENDED = 0`, `THREAD_RUNNING = 1`, `THREAD_FINISHED = 2`, `THREAD_ERROR = 3` |
| Crash policy | `THREAD_CRASH_ISOLATE = 0` (default), `THREAD_CRASH_ABORT = 1` |
| Channel / Mailbox | `CHAN_CLOSED = -1`, `CHAN_EMPTY = 0`, `CHAN_FULL = 0`, `CHAN_OK = 1` |
| `chan_select()` | `SELECT_CLOSED = -1`, `SELECT_TIMEOUT = 0`, `SELECT_RECV = 1`, `SELECT_SEND = 2` |
| Join / Await | `JOIN_ERROR = 0` (`{JOIN_ERROR, msg}`), `JOIN_OK = 1` (`{JOIN_OK, value}`) |

### Thread Lifecycle & Control

- `thread_create(rid, args = {}, auto_start = 0)` — create a worker thread (`auto_start = 0` starts suspended like `task_create`).
- `thread_start(tid)` — start a suspended thread.
- `thread_join(tid)` — wait for completion and return `{JOIN_OK, value}` or `{JOIN_ERROR, message}`.
- `thread_join_all()` — wait for all remaining spawned threads.
- `thread_self()`, `thread_status(tid)`, `thread_error(tid)`, `thread_list()`
- `thread_yield()`, `thread_sleep(seconds)`, `thread_cpu_count()`
- `thread_set_crash_policy(policy)`, `thread_get_crash_policy()`

### Per-Thread Mailbox

- `thread_send(tid, msg)` — send a message to a thread's mailbox.
- `thread_recv()` — blocking receive from current thread's mailbox.
- `thread_try_recv()` — non-blocking receive (`{CHAN_OK, msg}` or `{CHAN_EMPTY, 0}`).

### Channels & Select

- `chan_create(capacity = 0)` — create unbuffered (`0`) or buffered (`> 0`) channel.
- `chan_send(ch, val)` / `chan_try_send(ch, val)`
- `chan_recv(ch)` / `chan_try_recv(ch)`
- `chan_close(ch)`, `chan_is_closed(ch)`, `chan_len(ch)`, `chan_cap(ch)`, `chan_destroy(ch)`
- `chan_select(cases, timeout_sec = -1)` — multiplex across multiple send/recv cases with optional timeout (`-1` blocks indefinitely, `0` polls immediately).

### Shared Values & Zero-Copy Frozen Data

- `shared_create(initial_val = 0)`, `shared_get(sv)`, `shared_set(sv, val)`, `shared_add(sv, delta)`, `shared_destroy(sv)`
- `shared_freeze(val)` — create a read-only zero-copy snapshot readable from any thread.
- `frozen_len(fz)`, `frozen_at(fz, index_or_path)`, `frozen_slice(fz, start_idx, end_idx)`, `frozen_get(fz)`, `frozen_destroy(fz)`

### Mutexes & Condition Variables

- `mutex_create()`, `mutex_lock(mtx)`, `mutex_trylock(mtx)`, `mutex_unlock(mtx)`, `mutex_destroy(mtx)`
- `cond_create()`, `cond_wait(cv, mtx)`, `cond_timedwait(cv, mtx, timeout_sec)`, `cond_signal(cv)`, `cond_broadcast(cv)`, `cond_destroy(cv)`

### Worker Pools

- `pool_create(num_workers = 0, queue_cap = 0)` (`0` defaults to `thread_cpu_count()`).
- `pool_size(pool)`
- `pool_submit(pool, rid, args = {})` — submit a function and get a future handle.
- `pool_submit_proc(pool, rid, args = {}, want_future = 0)` — submit a procedure.
- `pool_await(fut)` — wait for a future (`{JOIN_OK, val}` or `{JOIN_ERROR, msg}`).
- `pool_map(pool, rid, items)` — map `rid` over `items` in parallel and return results in order.
- `pool_shutdown(pool)` — drain queued jobs and join all pool workers.

### Cooperative Cancellation (`cancel_token`)

Zero-busy-wait cancellation tokens integrated directly with `chan_select()`:

- `cancel_create(timeout_sec = -1)` — create a cancellation token with optional deadline in seconds (`-1` = no deadline).
- `cancel_fire(tok)` — idempotently cancel the token and immediately wake all waiters via `chan_close()`.
- `cancel_is_set(tok)` — return `1` if canceled or deadline elapsed, `0` otherwise.
- `cancel_chan(tok)` — return the underlying channel handle for `chan_select({{SELECT_RECV, cancel_chan(tok)}, ...})`.
- `cancel_wait(tok, timeout_sec = -1)` — block until canceled (`1`) or timeout (`0`).
- `cancel_destroy(tok)` — release internal channel and shared-flag handles.

### Data Parallelism (`std/parallel.e`)

Declarative high-level helpers built atop `pool_*`:

- `par_map(items, rid, workers = 0)` — parallel map preserving input order.
- `par_filter(items, pred_rid, workers = 0)` — parallel filter preserving input order.
- `par_reduce(items, map_rid, combine_rid, init_val = 0, workers = 0)` — parallel map followed by deterministic left-to-right fold.
- `par_sort(items, workers = 0)` — parallel chunk sorting with deterministic k-way merge.
- `par_walk_dir(root_dir, match_rid = -1, workers = 0)` — recursive directory walk traversing top-level subdirectories in parallel.

### Async Subprocesses (`std/process.e`)

Deadlock-free subprocess runner using two concurrent reader threads (`stdout` and `stderr`) + unified channel + `cancel_token`:

- `process_run(cmd, timeout_sec = -1, on_chunk_rid = -1)` — returns `{status, exit_code, stdout_data, stderr_data}` (`PROC_OK = 0`, `PROC_TIMEOUT = -1`, `PROC_SPAWN_ERR = -2`). Optional streaming callback `procedure(integer stream_tag, sequence data)`.

### Concurrent Map (`std/syncmap.e`)

Sharded, thread-safe key-value map built atop `mutex_*` + `shared_*` (`namespace syncmap`), aligned with `std/map.e` naming and argument order for low-friction migration (`include std/map.e` → `include std/syncmap.e as map`):

- `new(num_shards = 16)`, `put(m, key, val, op = PUT)` (`PUT`, `ADD`, `SUBTRACT`, `MULTIPLY`, `DIVIDE`, `APPEND`, `CONCAT`, `LEAVE`), `add(m, key, delta)`, `get(m, key, default_val = 0)`, `has(m, key)`, `remove(m, key)`, `clear(m)`, `size(m)`, `keys(m, sorted_result = 0)`, `values(m, key_list = 0, default_values = 0)`, `pairs(m, sorted_result = 0)`, `syncmap:delete(m)`.

### Thread Introspection (`thread_dump`)

- `thread_dump()` — returns a formatted diagnostic string listing all active/known threads, status labels, self marker, and captured runtime error messages.

---

## 4. Isolated Error Handling (`std/try.e`)

`std/try.e` provides zero-extra-C-code structured error isolation built on top of `thread_create(..., 1)` + `thread_join()`:

- `try_call(rid, args = {})` — returns `{TRY_OK, value}` or `{TRY_ERROR, message}`.
- `try_proc(rid, args = {})` — runs a procedure and returns `{TRY_OK, 0}` or `{TRY_ERROR, message}`.
- `try_or(rid, args = {}, fallback = 0)` — returns the computed value, or `fallback` on runtime error.

> **Note (`euc` release builds):** `RTFatal` and `crash()` errors are always captured in both `eui` and `euc`. In `euc` release builds (without `-debug`), OpenEuphoria compiles integer divide-by-zero and bounds checks into raw C operations (hardware `SIGFPE`/OOB).

---

## 5. Error Policies

- **`THREAD_CRASH_ISOLATE` (default):** runtime errors inside a worker thread are caught via `setjmp`, stored as `THREAD_ERROR`, and returned by `thread_join()` / `pool_await()` without terminating the process.
- **`THREAD_CRASH_ABORT`:** terminates the process immediately when any worker fails.

---

## 6. C FFI, Zero-Config Libraries & Foreign Thread Callbacks

- `open_dll()`, `define_c_func()`, `define_c_proc()`, and `call_back()` are thread-safe.
- **Zero-config library discovery:** for relative library names, `open_dll()` automatically checks `<eu_root>/lib/<name>` relative to the executable (`/proc/self/exe` on Linux, `GetModuleFileName` on Windows) and `$EUDIR/lib/<name>` before falling back to the OS loader — no `LD_LIBRARY_PATH` or `SetDllDirectoryW` needed.
- **Foreign C threads** (e.g., callbacks invoked by `pthreads`/Win32 threads created inside external libraries like Paho MQTT or audio engines) **auto-attach** to the Euphoria runtime safely.
- Inside foreign-thread callbacks, **never** mutate ordinary module globals; always publish state back via `chan_send()`, `thread_send()`, `shared_*`, or `mutex_*`.
- On **32-bit Windows (`windows-x86`)**, use the `'+'` `cdecl` prefix on both `define_c_*` and `call_back({'+', rid})` when binding `cdecl` functions.

---

## 7. Best Practices

1. Prefer **channels (`chan_*`) and `pool_map()`** over manual mutexes.
2. Always **join threads / shut down pools** before exiting and destroy handles when no longer needed.
3. Use **`shared_freeze()`** for large read-only tables/configs accessed by many workers.
4. Keep hot loops free of unnecessary cross-thread sends; batch work per message.
5. On **Linux**, validate concurrent code with ThreadSanitizer (`TSan`) and AddressSanitizer (`ASan`).
