--****
-- # Native Multithreading
--
-- Native 1:1 OS multithreading for Euphoria MT on Linux (POSIX `pthreads`) and
-- Windows (Win32 native threads, `SRWLOCK`, and `CONDITION_VARIABLE`).
--
-- Every worker thread runs on a real OS thread with an isolated heap and an
-- isolated deep-copied snapshot of initialized module globals taken at spawn time.
-- Cross-thread communication and synchronization are performed safely through
-- per-thread mailboxes (`thread_send()` / `thread_recv()`), Go-style channels
-- (`chan_*` and `chan_select()`), synchronized shared variables (`shared_*` and
-- atomic `shared_add()`), zero-copy read-only frozen sequences (`shared_freeze()`
-- / `frozen_*`), mutexes (`mutex_*`), condition variables (`cond_*`), reusable
-- thread pools (`pool_*`), and cooperative cancellation tokens (`cancel_*`).
--
-- - **Namespace:** `thread`
-- - **Include:** `include std/thread.e`
-- - **Thread-Safety:** Thread-safe (all primitives synchronize safely across OS threads)
-- - **Platforms:** Linux (`pthreads`), Windows (Win32 `SRWLOCK` / `CONDITION_VARIABLE`)
--
-- > [!WARNING]
-- > **Isolated heaps & non-transferable handles:** Never pass thread-local handles
-- > from `std/map.e`, `std/stack.e`, or `std/eumem.e` through `args`, return values,
-- > mailboxes, channels, or `shared_*` variables. Those modules store state in the
-- > creating thread's isolated snapshot. Exchange pure Euphoria sequences/atoms,
-- > use `chan_*` / `shared_freeze()`, or use `std/syncmap.e` instead.
--
-- > [!TIP]
-- > For common data-parallel tasks (`map`, `filter`, `reduce`, `sort`, directory
-- > walking), consider the higher-level helpers in `std/parallel.e`. For isolated
-- > error capture, see `std/try.e`.

namespace thread

include std/machine.e

-- Internal machine_func / machine_proc opcodes (range 300..347)
constant
	M_THREAD_CREATE       = 300,
	M_THREAD_START        = 301,
	M_THREAD_JOIN         = 302,
	M_THREAD_JOIN_ALL     = 303,
	M_THREAD_SELF         = 304,
	M_THREAD_STATUS       = 305,
	M_THREAD_ERROR        = 306,
	M_THREAD_LIST         = 307,
	M_THREAD_YIELD        = 308,
	M_THREAD_SLEEP        = 309,
	M_THREAD_CPU_COUNT    = 310,
	M_THREAD_CRASH_POLICY = 311,
	M_THREAD_SEND         = 312,
	M_THREAD_RECV         = 313,
	M_THREAD_TRY_RECV     = 314,
	M_CHAN_CREATE         = 315,
	M_CHAN_SEND           = 316,
	M_CHAN_TRY_SEND       = 317,
	M_CHAN_RECV           = 318,
	M_CHAN_TRY_RECV       = 319,
	M_CHAN_CLOSE          = 320,
	M_CHAN_IS_CLOSED      = 321,
	M_CHAN_LEN            = 322,
	M_CHAN_CAP            = 323,
	M_CHAN_DESTROY        = 324,
	M_MUTEX_CREATE        = 325,
	M_MUTEX_LOCK          = 326,
	M_MUTEX_TRYLOCK       = 327,
	M_MUTEX_UNLOCK        = 328,
	M_MUTEX_DESTROY       = 329,
	M_SHARED_CREATE       = 330,
	M_SHARED_GET          = 331,
	M_SHARED_SET          = 332,
	M_SHARED_ADD          = 333,
	M_SHARED_DESTROY      = 334,
	M_COND_CREATE         = 335,
	M_COND_WAIT           = 336,
	M_COND_TIMEDWAIT      = 337,
	M_COND_SIGNAL         = 338,
	M_COND_BROADCAST      = 339,
	M_COND_DESTROY        = 340,
	M_CHAN_SELECT         = 341,
	M_SHARED_FREEZE       = 342,
	M_FROZEN_LEN          = 343,
	M_FROZEN_AT           = 344,
	M_FROZEN_SLICE        = 345,
	M_FROZEN_GET          = 346,
	M_FROZEN_DESTROY      = 347

--****
-- ## Constants

public constant
	--** Thread ID is unknown, invalid, or has already been joined and recycled.
	THREAD_NOT_FOUND = -1,
	--** Thread was created with `auto_start = 0` and has not been started yet.
	THREAD_SUSPENDED =  0,
	--** Thread is currently executing on an OS thread.
	THREAD_RUNNING   =  1,
	--** Thread has completed normally and is waiting to be joined.
	THREAD_FINISHED  =  2,
	--** Thread terminated due to a captured runtime error (see `thread_error()`).
	THREAD_ERROR     =  3

public constant
	--** Default crash policy: capture worker runtime errors without terminating the process.
	THREAD_CRASH_ISOLATE = 0,
	--** Strict crash policy: terminate the entire process immediately if any worker fails.
	THREAD_CRASH_ABORT   = 1

public constant
	--** Channel has been closed.
	CHAN_CLOSED = -1,
	--** Channel or mailbox currently has no queued elements (non-blocking receive).
	CHAN_EMPTY  =  0,
	--** Channel buffer is currently full (non-blocking send).
	CHAN_FULL   =  0,
	--** Channel or mailbox send/receive operation succeeded.
	CHAN_OK     =  1

public constant
	--** `chan_select()` result tag: the selected channel is closed.
	SELECT_CLOSED  = -1,
	--** `chan_select()` result tag: timeout elapsed (or no case ready on poll).
	SELECT_TIMEOUT =  0,
	--** `chan_select()` case & result tag: receive operation on a channel.
	SELECT_RECV    =  1,
	--** `chan_select()` case & result tag: send operation on a channel.
	SELECT_SEND    =  2

public constant
	--** `thread_join()` / `pool_await()` result tag indicating a captured error: `{JOIN_ERROR, message}`.
	JOIN_ERROR = 0,
	--** `thread_join()` / `pool_await()` result tag indicating normal completion: `{JOIN_OK, value}`.
	JOIN_OK    = 1

--****
-- ## Thread Lifecycle and Control

--**
-- Create a native OS worker thread running `rid` with `args`.
--
-- **Parameters:**
-- - `rid` (`integer`): `routine_id` of a Euphoria procedure or function.
-- - `args` (`sequence`, default `{}`): Arguments forwarded to `rid`.
-- - `auto_start` (`integer`, default `0`): `0` to start suspended (like
--   `task_create()`), or `1` to start executing immediately.
--
-- **Returns:**
-- `atom` — Positive thread ID assigned to the new worker thread.
--
-- > [!NOTE]
-- > Each worker receives an isolated heap and a deep-copied snapshot of the
-- > spawning thread's initialized module globals, so standard library modules
-- > operate safely without data races. Mutations to module globals inside a worker
-- > never affect the parent or sibling threads.
--
-- > [!WARNING]
-- > Never pass thread-local handles from `std/map.e`, `std/stack.e`, or
-- > `std/eumem.e` in `args` or return them from a worker. Pass pure Euphoria
-- > sequences/atoms, channel/shared handles, or `std/syncmap.e` handles instead.
--
-- **Example:**
-- ```euphoria
-- include std/thread.e
--
-- function square(integer x)
--     return x * x
-- end function
--
-- atom tid = thread_create(routine_id("square"), {9}, 1)
-- sequence res = thread_join(tid) -- {JOIN_OK, 81}
-- ```
--
-- **See Also:**
-- `thread_start()`, `thread_join()`, `thread_status()`, `pool_create()`, `std/parallel.e`, `std/try.e`, `std/syncmap.e`
public function thread_create(integer rid, sequence args = {}, integer auto_start = 0)
	return machine_func(M_THREAD_CREATE, {rid, args, auto_start})
end function

--**
-- Start a previously created suspended thread.
--
-- **Parameters:**
-- - `tid`: an atom, thread ID returned by `thread_create`.
--
-- **Returns:**
-- An **integer**, `1` on success, or `0` if `tid` is invalid or already started.
--
-- **See Also:**
-- `thread_create`, `thread_join`, `thread_status`
public function thread_start(atom tid)
	return machine_func(M_THREAD_START, tid)
end function

--**
-- Block until worker thread `tid` finishes and collect its result.
--
-- **Parameters:**
-- - `tid`: an atom, thread ID returned by `thread_create`.
--
-- **Returns:**
-- A 2-element **sequence**:
-- - `{JOIN_OK, value}` if the thread completed normally (`value` is `0` for procedures).
-- - `{JOIN_ERROR, error_message}` if the thread raised a captured runtime error.
--
-- **Comments:**
-- Joining releases the worker's OS thread handle and internal slot. Every
-- created thread should be joined with `thread_join` or `thread_join_all`.
--
-- **See Also:**
-- `thread_create`, `thread_join_all`, `thread_error`, `JOIN_OK`, `JOIN_ERROR`
public function thread_join(atom tid)
	return machine_func(M_THREAD_JOIN, tid)
end function

--**
-- Wait for all running or finished worker threads (other than the calling thread).
--
-- **Comments:**
-- Threads still in the `THREAD_SUSPENDED` state are not started.
--
-- **See Also:**
-- `thread_join`, `thread_list`
public procedure thread_join_all()
	machine_proc(M_THREAD_JOIN_ALL, 0)
end procedure

--**
-- Return the ID of the currently executing thread.
--
-- **Returns:**
-- An **atom**: `0` for the main thread, or a positive integer (`>= 1`) for worker threads.
--
-- **See Also:**
-- `thread_list`, `thread_send`
public function thread_self()
	return machine_func(M_THREAD_SELF, 0)
end function

--**
-- Query the lifecycle state of thread `tid`.
--
-- **Parameters:**
-- - `tid`: an atom, the thread ID to query.
--
-- **Returns:**
-- An **integer**, one of `THREAD_SUSPENDED`, `THREAD_RUNNING`,
-- `THREAD_FINISHED`, `THREAD_ERROR`, or `THREAD_NOT_FOUND`.
--
-- **See Also:**
-- `thread_error`, `thread_list`
public function thread_status(atom tid)
	return machine_func(M_THREAD_STATUS, tid)
end function

--**
-- Retrieve the captured runtime error message of a failed worker thread.
--
-- **Parameters:**
-- - `tid`: an atom, the thread ID to inspect.
--
-- **Returns:**
-- A **sequence** containing the captured error text if `tid` is in the
-- `THREAD_ERROR` state, or `""` otherwise.
--
-- **See Also:**
-- `thread_status`, `thread_join`, `thread_set_crash_policy`
public function thread_error(atom tid)
	return machine_func(M_THREAD_ERROR, tid)
end function

--**
-- Return a list of all active or unjoined thread IDs.
--
-- **Returns:**
-- A **sequence** of thread IDs, including `0` for the main thread.
--
-- **See Also:**
-- `thread_self`, `thread_status`
public function thread_list()
	return machine_func(M_THREAD_LIST, 0)
end function

--**
-- Hint the operating system scheduler to yield the current thread's CPU time slice.
--
-- **See Also:**
-- `thread_sleep`
public procedure thread_yield()
	machine_proc(M_THREAD_YIELD, 0)
end procedure

--**
-- Sleep only the calling OS thread for `seconds`.
--
-- **Parameters:**
-- - `seconds` (`atom`): Duration in seconds (supports fractional values, e.g. `0.05`).
--
-- > [!NOTE]
-- > Other native OS threads continue executing uninterrupted while the calling
-- > thread sleeps. If you use cooperative multitasking (`std/task.e`) on this
-- > thread, use `task_delay()` instead to avoid pausing sibling cooperative tasks.
--
-- **See Also:**
-- `thread_yield()`, `sleep()`, `task_delay()`, `std/task.e`
public procedure thread_sleep(atom seconds)
	machine_proc(M_THREAD_SLEEP, seconds)
end procedure

--**
-- Return the number of logical CPU cores available on the host machine.
--
-- **Returns:**
-- An **integer**, at least `1`.
--
-- **See Also:**
-- `pool_create`
public function thread_cpu_count()
	return machine_func(M_THREAD_CPU_COUNT, 0)
end function

--**
-- Set the process-wide crash policy for runtime errors occurring inside worker threads.
--
-- **Parameters:**
-- - `policy` (`integer`): Either `THREAD_CRASH_ISOLATE` (default) or
--   `THREAD_CRASH_ABORT`.
--
-- > [!IMPORTANT]
-- > Under `THREAD_CRASH_ISOLATE`, worker errors are captured and reported via
-- > `thread_join()` and `thread_error()` without terminating the main process.
-- > Under `THREAD_CRASH_ABORT`, any worker runtime error terminates the entire
-- > program immediately. Note that `std/try.e` requires `THREAD_CRASH_ISOLATE`.
--
-- **See Also:**
-- `thread_get_crash_policy()`, `thread_error()`, `try_call()`, `std/try.e`
public procedure thread_set_crash_policy(integer policy)
	object ignored = machine_func(M_THREAD_CRASH_POLICY, policy)
	if atom(ignored) then end if
end procedure

--**
-- Return the current global worker crash policy.
--
-- **Returns:**
-- An **integer**, either `THREAD_CRASH_ISOLATE` or `THREAD_CRASH_ABORT`.
--
-- **See Also:**
-- `thread_set_crash_policy`
public function thread_get_crash_policy()
	return machine_func(M_THREAD_CRASH_POLICY, -1)
end function

--****
-- ## Per-Thread Direct Mailbox

--**
-- Send any Euphoria value `msg` directly to thread `tid`'s built-in mailbox.
--
-- **Parameters:**
-- - `tid` (`atom`): Destination thread ID (`0` for the main thread).
-- - `msg` (`object`): Any Euphoria object (atom, string, or nested sequence).
--
-- **Returns:**
-- `integer` — `1` (`CHAN_OK`) if queued, or `0` if `tid` does not exist or has exited.
--
-- > [!NOTE]
-- > Every thread has an automatic unbounded FIFO mailbox. Values are deep-copied
-- > safely across isolated thread heaps with no shared heap pointers. Never send
-- > thread-local handles from `std/map.e`, `std/stack.e`, or `std/eumem.e`.
--
-- **Example:**
-- ```euphoria
-- include std/thread.e
--
-- integer rc = thread_send(0, {"PROGRESS", 50})
-- ```
--
-- **See Also:**
-- `thread_recv()`, `thread_try_recv()`, `chan_send()`, `std/syncmap.e`
public function thread_send(atom tid, object msg)
	return machine_func(M_THREAD_SEND, {tid, msg})
end function

--**
-- Block until a message arrives in the current thread's mailbox and return it.
--
-- **Returns:**
-- An **object**, the next queued message in FIFO order.
--
-- **See Also:**
-- `thread_send`, `thread_try_recv`
public function thread_recv()
	return machine_func(M_THREAD_RECV, 0)
end function

--**
-- Perform a non-blocking check of the current thread's mailbox.
--
-- **Returns:**
-- A 2-element **sequence**:
-- - `{CHAN_OK, msg}` if a message was available.
-- - `{CHAN_EMPTY, 0}` if the mailbox is currently empty.
--
-- **See Also:**
-- `thread_recv`, `thread_send`
public function thread_try_recv()
	return machine_func(M_THREAD_TRY_RECV, 0)
end function

--****
-- ## Synchronized Shared Variables

--**
-- Create a thread-safe shared variable initialized to `initial_val`.
--
-- **Parameters:**
-- - `initial_val`: any Euphoria object (default `0`).
--
-- **Returns:**
-- An **atom**, handle to the shared variable (pass this handle to worker threads).
--
-- **Comments:**
-- Destroy the handle with `shared_destroy` when all threads have finished using it.
--
-- **See Also:**
-- `shared_get`, `shared_set`, `shared_add`, `shared_destroy`, `shared_freeze`
public function shared_create(object initial_val = 0)
	return machine_func(M_SHARED_CREATE, initial_val)
end function

--**
-- Read a thread-local copy of the current value stored in shared variable `sv`.
--
-- **Parameters:**
-- - `sv`: an atom, shared variable handle returned by `shared_create`.
--
-- **Returns:**
-- An **object**, a safe thread-local copy of the stored value.
--
-- **See Also:**
-- `shared_set`, `shared_add`
public function shared_get(atom sv)
	return machine_func(M_SHARED_GET, sv)
end function

--**
-- Atomically replace the value stored in shared variable `sv`.
--
-- **Parameters:**
-- - `sv`: an atom, shared variable handle returned by `shared_create`.
-- - `val`: any Euphoria object to store.
--
-- **See Also:**
-- `shared_get`, `shared_add`
public procedure shared_set(atom sv, object val)
	machine_proc(M_SHARED_SET, {sv, val})
end procedure

--**
-- Atomically add `delta` to a numeric shared variable `sv` and return the updated value.
--
-- **Parameters:**
-- - `sv` (`atom`): Shared variable handle holding a numeric value.
-- - `delta` (`atom`): Numeric value to add (may be negative or floating-point).
--
-- **Returns:**
-- `atom` — Updated value after addition.
--
-- **Example:**
-- ```euphoria
-- include std/thread.e
--
-- atom counter = shared_create(0)
-- atom next_val = shared_add(counter, 1) -- atomically increments to 1
-- shared_destroy(counter)
-- ```
--
-- **See Also:**
-- `shared_create()`, `shared_get()`, `shared_set()`, `shared_destroy()`
public function shared_add(atom sv, atom delta)
	return machine_func(M_SHARED_ADD, {sv, delta})
end function

--**
-- Destroy shared variable handle `sv` and release its resources.
--
-- **Parameters:**
-- - `sv` (`atom`): Shared variable handle returned by `shared_create()`.
--
-- > [!WARNING]
-- > Call `shared_destroy()` only after all threads referencing `sv` have finished
-- > accessing it (for example, after `thread_join()`).
--
-- **See Also:**
-- `shared_create()`
public procedure shared_destroy(atom sv)
	machine_proc(M_SHARED_DESTROY, sv)
end procedure

--****
-- ## Go-Style Channels

--**
-- Create a thread-safe Go-style channel.
--
-- **Parameters:**
-- - `capacity`: an integer buffer size (default `0`).
--
-- **Returns:**
-- An **atom**, the channel handle.
--
-- **Comments:**
-- - `capacity = 0` creates an **unbuffered** synchronous rendezvous channel where
--   `chan_send` blocks until another thread calls `chan_recv`.
-- - `capacity > 0` creates a **buffered** FIFO channel that holds up to `capacity`
--   items before senders block.
--
-- **See Also:**
-- `chan_send`, `chan_recv`, `chan_close`, `chan_select`, `chan_destroy`
public function chan_create(integer capacity = 0)
	return machine_func(M_CHAN_CREATE, capacity)
end function

--**
-- Send `val` to channel `ch`, blocking if the channel is full (or until received if unbuffered).
--
-- **Parameters:**
-- - `ch`: an atom, channel handle returned by `chan_create`.
-- - `val`: any Euphoria object to send.
--
-- **Returns:**
-- An **integer**, `CHAN_OK` (`1`) on success or `CHAN_CLOSED` (`-1`) if closed.
--
-- **See Also:**
-- `chan_try_send`, `chan_recv`, `chan_close`
public function chan_send(atom ch, object val)
	return machine_func(M_CHAN_SEND, {ch, val})
end function

--**
-- Attempt a non-blocking send on channel `ch`.
--
-- **Parameters:**
-- - `ch`: an atom, channel handle.
-- - `val`: any Euphoria object to send.
--
-- **Returns:**
-- An **integer**: `CHAN_OK` (`1`), `CHAN_FULL` (`0`), or `CHAN_CLOSED` (`-1`).
--
-- **See Also:**
-- `chan_send`, `chan_try_recv`, `chan_select`
public function chan_try_send(atom ch, object val)
	return machine_func(M_CHAN_TRY_SEND, {ch, val})
end function

--**
-- Receive the next value from channel `ch`, blocking until an item is available or the channel is closed.
--
-- **Parameters:**
-- - `ch`: an atom, channel handle.
--
-- **Returns:**
-- A 2-element **sequence**:
-- - `{CHAN_OK, val}` when a value is received.
-- - `{CHAN_CLOSED, 0}` when the channel is closed and all buffered items have been drained.
--
-- **See Also:**
-- `chan_try_recv`, `chan_send`, `chan_select`
public function chan_recv(atom ch)
	return machine_func(M_CHAN_RECV, ch)
end function

--**
-- Attempt a non-blocking receive from channel `ch`.
--
-- **Parameters:**
-- - `ch`: an atom, channel handle.
--
-- **Returns:**
-- A 2-element **sequence**: `{CHAN_OK, val}`, `{CHAN_EMPTY, 0}`, or `{CHAN_CLOSED, 0}`.
--
-- **See Also:**
-- `chan_recv`, `chan_try_send`
public function chan_try_recv(atom ch)
	return machine_func(M_CHAN_TRY_RECV, ch)
end function

--**
-- Close channel `ch` (idempotent) and wake all blocked senders and receivers.
--
-- **Parameters:**
-- - `ch`: an atom, channel handle.
--
-- **Comments:**
-- Any items already queued in a buffered channel remain readable via `chan_recv`
-- before `{CHAN_CLOSED, 0}` is returned. Subsequent sends return `CHAN_CLOSED`.
--
-- **See Also:**
-- `chan_is_closed`, `chan_destroy`
public procedure chan_close(atom ch)
	machine_proc(M_CHAN_CLOSE, ch)
end procedure

--**
-- Check whether channel `ch` has been closed.
--
-- **Parameters:**
-- - `ch`: an atom, channel handle.
--
-- **Returns:**
-- An **integer**, `1` if closed (or invalid), `0` if still open.
--
-- **See Also:**
-- `chan_close`, `chan_len`
public function chan_is_closed(atom ch)
	return machine_func(M_CHAN_IS_CLOSED, ch)
end function

--**
-- Return the number of items currently queued inside channel `ch`.
--
-- **Parameters:**
-- - `ch`: an atom, channel handle.
--
-- **Returns:**
-- An **integer**, current queue length.
--
-- **See Also:**
-- `chan_cap`
public function chan_len(atom ch)
	return machine_func(M_CHAN_LEN, ch)
end function

--**
-- Return the buffer capacity of channel `ch`.
--
-- **Parameters:**
-- - `ch`: an atom, channel handle.
--
-- **Returns:**
-- An **integer**, capacity passed to `chan_create` (`0` for unbuffered channels).
--
-- **See Also:**
-- `chan_len`, `chan_create`
public function chan_cap(atom ch)
	return machine_func(M_CHAN_CAP, ch)
end function

--**
-- Close and destroy channel handle `ch`, freeing its internal resources.
--
-- **Parameters:**
-- - `ch` (`atom`): Channel handle returned by `chan_create()`.
--
-- > [!WARNING]
-- > Call `chan_destroy()` only after all senders, receivers, and `chan_select()`
-- > callers have finished using `ch`. Calling `chan_close()` first wakes any
-- > blocked threads cleanly.
--
-- **See Also:**
-- `chan_create()`, `chan_close()`
public procedure chan_destroy(atom ch)
	machine_proc(M_CHAN_DESTROY, ch)
end procedure

--****
-- ## Mutexes

--**
-- Create a new mutual exclusion lock (mutex).
--
-- **Returns:**
-- An **atom**, the mutex handle.
--
-- **See Also:**
-- `mutex_lock`, `mutex_trylock`, `mutex_unlock`, `mutex_destroy`, `cond_wait`
public function mutex_create()
	return machine_func(M_MUTEX_CREATE, 0)
end function

--**
-- Acquire mutex `mtx`, blocking until it becomes available.
--
-- **Parameters:**
-- - `mtx` (`atom`): Mutex handle returned by `mutex_create()`.
--
-- > [!WARNING]
-- > Mutexes are **non-recursive**: locking the same mutex twice on the same thread
-- > without unlocking will deadlock. Always pair every `mutex_lock()` with a
-- > matching `mutex_unlock()` from the same thread.
--
-- **See Also:**
-- `mutex_trylock()`, `mutex_unlock()`, `mutex_destroy()`
public procedure mutex_lock(atom mtx)
	machine_proc(M_MUTEX_LOCK, mtx)
end procedure

--**
-- Try to acquire mutex `mtx` without blocking.
--
-- **Parameters:**
-- - `mtx`: an atom, mutex handle.
--
-- **Returns:**
-- An **integer**, `1` if acquired, or `0` if already held by another thread.
--
-- **See Also:**
-- `mutex_lock`, `mutex_unlock`
public function mutex_trylock(atom mtx)
	return machine_func(M_MUTEX_TRYLOCK, mtx)
end function

--**
-- Release a previously acquired mutex `mtx`.
--
-- **Parameters:**
-- - `mtx`: an atom, mutex handle currently held by the calling thread.
--
-- **See Also:**
-- `mutex_lock`, `mutex_destroy`
public procedure mutex_unlock(atom mtx)
	machine_proc(M_MUTEX_UNLOCK, mtx)
end procedure

--**
-- Destroy mutex handle `mtx` and release its OS synchronization primitive.
--
-- **Parameters:**
-- - `mtx` (`atom`): Mutex handle returned by `mutex_create()`.
--
-- > [!WARNING]
-- > Ensure `mtx` is unlocked and no thread is waiting on it before calling
-- > `mutex_destroy()`.
--
-- **See Also:**
-- `mutex_create()`, `mutex_unlock()`
public procedure mutex_destroy(atom mtx)
	machine_proc(M_MUTEX_DESTROY, mtx)
end procedure

--****
-- ## Channel Multiplexing

--**
-- Wait on multiple channel receive and/or send operations simultaneously, with optional timeout.
--
-- **Parameters:**
-- - `cases` (`sequence`): Sequence of channel operation descriptors. Each element may be:
--   - `ch` (`atom`) — shorthand for receiving from channel `ch`.
--   - `{ch}` — receive from channel `ch`.
--   - `{SELECT_RECV, ch}` — receive from channel `ch`.
--   - `{SELECT_SEND, ch, value}` — send `value` to channel `ch`.
-- - `timeout_sec` (`atom`, default `-1`):
--   - `< 0` — block indefinitely until a case completes or a channel closes.
--   - `= 0` — non-blocking poll (immediately returns `{SELECT_TIMEOUT, 0, 0}` if none ready).
--   - `> 0` — wait up to `timeout_sec` seconds.
--
-- **Returns:**
-- `sequence` — A 3-element sequence:
-- - `{SELECT_RECV, case_index, value}` — received `value` from `cases[case_index]`.
-- - `{SELECT_SEND, case_index, 0}` — sent `value` to `cases[case_index]`.
-- - `{SELECT_CLOSED, case_index, 0}` — channel at `cases[case_index]` is closed
--   (and drained for receives).
-- - `{SELECT_TIMEOUT, 0, 0}` — timed out (or no case ready on poll).
--
-- > [!TIP]
-- > Pass `{SELECT_RECV, cancel_chan(tok)}` as a case to make any `chan_select()`
-- > loop immediately interruptible by a cooperative cancellation token — when
-- > canceled, `chan_select()` reports `SELECT_CLOSED` for that case index.
--
-- > [!NOTE]
-- > `case_index` is 1-based and refers to the position inside `cases`. Keep closed
-- > channels out of subsequent loop iterations to avoid spinning on `SELECT_CLOSED`.
--
-- **Example:**
-- ```euphoria
-- include std/thread.e
--
-- sequence r = chan_select({{SELECT_RECV, ch1}, {SELECT_RECV, ch2}}, 0.25)
-- if r[1] = SELECT_RECV then
--     printf(1, "Case %d delivered a value\n", {r[2]})
-- elsif r[1] = SELECT_TIMEOUT then
--     puts(1, "Timed out waiting for channels\n")
-- end if
-- ```
--
-- **See Also:**
-- `chan_create()`, `chan_recv()`, `chan_send()`, `cancel_chan()`, `SELECT_RECV`, `SELECT_SEND`, `SELECT_CLOSED`, `SELECT_TIMEOUT`
public function chan_select(sequence cases, atom timeout_sec = -1)
	return machine_func(M_CHAN_SELECT, {cases, timeout_sec})
end function

--****
-- ## Condition Variables

--**
-- Create a new condition variable handle.
--
-- **Returns:**
-- An **atom**, the condition variable handle.
--
-- **See Also:**
-- `cond_wait`, `cond_timedwait`, `cond_signal`, `cond_broadcast`, `cond_destroy`
public function cond_create()
	return machine_func(M_COND_CREATE, 0)
end function

--**
-- Atomically release `mtx`, wait until `cv` is signaled or broadcast, then reacquire `mtx`.
--
-- **Parameters:**
-- - `cv`: an atom, condition variable handle.
-- - `mtx`: an atom, mutex handle currently locked by the calling thread.
--
-- **Comments:**
-- Always invoke `cond_wait` inside a `while` loop checking your application
-- predicate in order to handle spurious wakeups safely.
--
-- **See Also:**
-- `cond_timedwait`, `cond_signal`, `cond_broadcast`, `mutex_lock`
public procedure cond_wait(atom cv, atom mtx)
	machine_proc(M_COND_WAIT, {cv, mtx})
end procedure

--**
-- Wait on condition variable `cv` for at most `timeout_sec` seconds.
--
-- **Parameters:**
-- - `cv`: an atom, condition variable handle.
-- - `mtx`: an atom, mutex handle currently locked by the calling thread.
-- - `timeout_sec`: an atom, maximum wait duration in seconds.
--
-- **Returns:**
-- An **integer**, `1` if woken by signal/broadcast, or `0` if the timeout elapsed.
--
-- **Comments:**
-- Mutex `mtx` is always reacquired before `cond_timedwait` returns, regardless
-- of whether it was signaled or timed out.
--
-- **See Also:**
-- `cond_wait`, `cond_signal`, `cond_broadcast`
public function cond_timedwait(atom cv, atom mtx, atom timeout_sec)
	return machine_func(M_COND_TIMEDWAIT, {cv, mtx, timeout_sec})
end function

--**
-- Wake one thread currently waiting on condition variable `cv`.
--
-- **Parameters:**
-- - `cv`: an atom, condition variable handle.
--
-- **See Also:**
-- `cond_broadcast`, `cond_wait`
public procedure cond_signal(atom cv)
	machine_proc(M_COND_SIGNAL, cv)
end procedure

--**
-- Wake all threads currently waiting on condition variable `cv`.
--
-- **Parameters:**
-- - `cv`: an atom, condition variable handle.
--
-- **See Also:**
-- `cond_signal`, `cond_wait`
public procedure cond_broadcast(atom cv)
	machine_proc(M_COND_BROADCAST, cv)
end procedure

--**
-- Destroy condition variable handle `cv`.
--
-- **Parameters:**
-- - `cv`: an atom, condition variable handle.
--
-- **See Also:**
-- `cond_create`
public procedure cond_destroy(atom cv)
	machine_proc(M_COND_DESTROY, cv)
end procedure

--****
-- ## Zero-Copy Immutable Shared Sequences

--**
-- Freeze any Euphoria sequence (or atom) into an immutable, read-only shared handle.
--
-- **Parameters:**
-- - `val` (`object`): Any Euphoria object to freeze (snapshot copied once at freeze time).
--
-- **Returns:**
-- `atom` — Handle to the immutable frozen shared structure.
--
-- > [!TIP]
-- > Multiple reader threads can concurrently inspect lengths (`frozen_len()`),
-- > individual elements or nested paths (`frozen_at()`), and slices (`frozen_slice()`)
-- > with parallel reader scaling and **zero** full-sequence copies — ideal for
-- > lookup tables, configuration trees, or read-only datasets shared across workers.
--
-- > [!WARNING]
-- > Call `frozen_destroy()` only after all reader threads have finished using `fz`.
--
-- **Example:**
-- ```euphoria
-- include std/thread.e
--
-- atom fz = shared_freeze({10, 20, {30, 31}, 40})
-- integer v = frozen_at(fz, {3, 2}) -- 31
-- frozen_destroy(fz)
-- ```
--
-- **See Also:**
-- `frozen_len()`, `frozen_at()`, `frozen_slice()`, `frozen_get()`, `frozen_destroy()`, `shared_create()`
public function shared_freeze(object val)
	return machine_func(M_SHARED_FREEZE, val)
end function

--**
-- Return the top-level length of frozen sequence `fz` in O(1) without copying.
--
-- **Parameters:**
-- - `fz`: an atom, handle returned by `shared_freeze`.
--
-- **Returns:**
-- An **integer**, number of top-level elements in `fz`.
--
-- **See Also:**
-- `shared_freeze`, `frozen_at`, `frozen_slice`
public function frozen_len(atom fz)
	return machine_func(M_FROZEN_LEN, fz)
end function

--**
-- Read a single element or nested path from frozen sequence `fz` without copying the rest.
--
-- **Parameters:**
-- - `fz`: an atom, handle returned by `shared_freeze`.
-- - `index_or_path`: either a 1-based integer index or a sequence of 1-based
-- 		  indices `{i, j, ...}` for nested lookups.
--
-- **Returns:**
-- An **object**, a thread-local copy of only the requested element.
--
-- **See Also:**
-- `shared_freeze`, `frozen_len`, `frozen_slice`
public function frozen_at(atom fz, object index_or_path)
	return machine_func(M_FROZEN_AT, {fz, index_or_path})
end function

--**
-- Read slice `start_idx..end_idx` from frozen sequence `fz` without unpacking the whole sequence.
--
-- **Parameters:**
-- - `fz`: an atom, handle returned by `shared_freeze`.
-- - `start_idx`: an integer, 1-based start index.
-- - `end_idx`: an integer, 1-based inclusive end index.
--
-- **Returns:**
-- A **sequence** containing only the requested slice.
--
-- **See Also:**
-- `shared_freeze`, `frozen_at`, `frozen_get`
public function frozen_slice(atom fz, integer start_idx, integer end_idx)
	return machine_func(M_FROZEN_SLICE, {fz, start_idx, end_idx})
end function

--**
-- Unpack a thread-local mutable copy of the entire frozen value `fz`.
--
-- **Parameters:**
-- - `fz`: an atom, handle returned by `shared_freeze`.
--
-- **Returns:**
-- An **object**, full mutable copy in the calling thread's heap.
--
-- **See Also:**
-- `shared_freeze`, `frozen_at`, `frozen_slice`
public function frozen_get(atom fz)
	return machine_func(M_FROZEN_GET, fz)
end function

--**
-- Release and destroy frozen handle `fz`.
--
-- **Parameters:**
-- - `fz`: an atom, handle returned by `shared_freeze`.
--
-- **See Also:**
-- `shared_freeze`
public procedure frozen_destroy(atom fz)
	machine_proc(M_FROZEN_DESTROY, fz)
end procedure

--****
-- ## Thread Pool

procedure pool_worker_loop(atom job_ch)
	while 1 do
		sequence item = chan_recv(job_ch)
		if item[1] = CHAN_CLOSED then
			exit
		end if
		sequence job = item[2]
		integer is_func = job[1]
		integer rid = job[2]
		sequence args = job[3]
		atom reply_ch = job[4]
		object res = 0
		if is_func then
			res = call_func(rid, args)
		else
			call_proc(rid, args)
		end if
		if reply_ch > 0 then
			integer st = chan_send(reply_ch, {JOIN_OK, res})
			if st then end if
		end if
	end while
end procedure

constant POOL_WORKER_RID = routine_id("pool_worker_loop")

--**
-- Create a reusable pool of OS worker threads.
--
-- **Parameters:**
-- - `num_workers` (`integer`, default `0`): Number of worker threads (`0` uses
--   `thread_cpu_count()`).
-- - `queue_cap` (`integer`, default `0`): Capacity of the internal buffered job
--   queue (`0` uses `num_workers * 4`).
--
-- **Returns:**
-- `sequence` — Opaque thread pool handle `{job_ch, workers}` to pass to `pool_*`
-- routines.
--
-- > [!IMPORTANT]
-- > Always call `pool_shutdown()` when finished to drain all queued jobs, join
-- > every worker thread, and release internal channel handles.
--
-- > [!WARNING]
-- > Pool workers execute `call_func()` / `call_proc()` directly. If a submitted
-- > job raises an uncaught runtime error under `THREAD_CRASH_ISOLATE`, that worker
-- > exits without replying on its future channel (so `pool_await()` would wait
-- > indefinitely). Return explicit status tuples or wrap fallible jobs with
-- > `try_call()` from `std/try.e`.
--
-- **Example:**
-- ```euphoria
-- include std/thread.e
--
-- function triple(integer x)
--     return x * 3
-- end function
--
-- sequence p = pool_create(4)
-- sequence out = pool_map(p, routine_id("triple"), {1, 2, 3, 4}) -- {3, 6, 9, 12}
-- pool_shutdown(p)
-- ```
--
-- **See Also:**
-- `pool_size()`, `pool_submit()`, `pool_submit_proc()`, `pool_await()`, `pool_map()`, `pool_shutdown()`, `std/parallel.e`, `std/try.e`
public function pool_create(integer num_workers = 0, integer queue_cap = 0)
	if num_workers <= 0 then
		num_workers = thread_cpu_count()
		if num_workers < 1 then
			num_workers = 1
		end if
	end if
	if queue_cap <= 0 then
		queue_cap = num_workers * 4
	end if

	atom job_ch = chan_create(queue_cap)
	sequence workers = repeat(0, num_workers)
	for i = 1 to num_workers do
		workers[i] = thread_create(POOL_WORKER_RID, {job_ch}, 1)
	end for
	return {job_ch, workers}
end function

--**
-- Return the number of worker threads belonging to `pool`.
--
-- **Parameters:**
-- - `pool`: a sequence handle returned by `pool_create`.
--
-- **Returns:**
-- An **integer**, number of worker threads in the pool.
--
-- **See Also:**
-- `pool_create`
public function pool_size(sequence pool)
	return length(pool[2])
end function

--**
-- Submit a function call to `pool` and obtain a future handle for its return value.
--
-- **Parameters:**
-- - `pool`: a sequence handle returned by `pool_create`.
-- - `rid`: an integer, `routine_id` of a Euphoria function.
-- - `args`: a sequence of arguments to pass to `rid` (default `{}`).
--
-- **Returns:**
-- An **atom**, future handle to collect via `pool_await`.
--
-- **See Also:**
-- `pool_await`, `pool_submit_proc`, `pool_map`
public function pool_submit(sequence pool, integer rid, sequence args = {})
	atom fut = chan_create(1)
	integer st = chan_send(pool[1], {1, rid, args, fut})
	if st = CHAN_CLOSED then
		chan_close(fut)
	end if
	return fut
end function

--**
-- Submit a procedure call to `pool`.
--
-- **Parameters:**
-- - `pool`: a sequence handle returned by `pool_create`.
-- - `rid`: an integer, `routine_id` of a Euphoria procedure.
-- - `args`: a sequence of arguments to pass to `rid` (default `{}`).
-- - `want_future`: an integer; pass `1` to return a future handle delivering
-- 		  `{JOIN_OK, 0}`, or `0` (default) for fire-and-forget execution completed before `pool_shutdown`.
--
-- **Returns:**
-- An **atom**, a future handle if `want_future = 1`, or `0` otherwise.
--
-- **See Also:**
-- `pool_submit`, `pool_await`, `pool_shutdown`
public function pool_submit_proc(sequence pool, integer rid, sequence args = {}, integer want_future = 0)
	atom fut = 0
	if want_future then
		fut = chan_create(1)
	end if
	integer st = chan_send(pool[1], {0, rid, args, fut})
	if st = CHAN_CLOSED and fut > 0 then
		chan_close(fut)
	end if
	return fut
end function

--**
-- Wait for a future returned by `pool_submit` or `pool_submit_proc` and release it.
--
-- **Parameters:**
-- - `fut`: an atom, future handle.
--
-- **Returns:**
-- A 2-element **sequence**, `{JOIN_OK, value}` on completion or `{JOIN_ERROR, msg}` if closed prematurely.
--
-- **See Also:**
-- `pool_submit`, `pool_submit_proc`
public function pool_await(atom fut)
	sequence r = chan_recv(fut)
	chan_destroy(fut)
	if r[1] = CHAN_OK then
		return r[2]
	end if
	return {JOIN_ERROR, "pool future closed before delivering a result"}
end function

--**
-- Parallel map: apply 1-argument function `rid` to every element of `items` across `pool`.
--
-- **Parameters:**
-- - `pool`: a sequence handle returned by `pool_create`.
-- - `rid`: an integer, `routine_id` of a 1-argument function.
-- - `items`: a sequence of input items.
--
-- **Returns:**
-- A **sequence** of results matching the exact original order of `items`.
--
-- **See Also:**
-- `pool_create`, `pool_submit`, `pool_shutdown`
public function pool_map(sequence pool, integer rid, sequence items)
	integer n = length(items)
	if n = 0 then
		return {}
	end if
	sequence futures = repeat(0, n)
	for i = 1 to n do
		futures[i] = pool_submit(pool, rid, {items[i]})
	end for
	sequence results = repeat(0, n)
	for i = 1 to n do
		sequence r = pool_await(futures[i])
		results[i] = r[2]
	end for
	return results
end function

--**
-- Gracefully shut down `pool`, draining all queued jobs and joining every worker thread.
--
-- **Parameters:**
-- - `pool` (`sequence`): Pool handle returned by `pool_create()`.
--
-- > [!IMPORTANT]
-- > Always call `pool_shutdown()` once no more jobs will be submitted; it closes
-- > the job queue, waits for all queued jobs to finish, joins every worker OS
-- > thread, and destroys the internal job channel. Do not call `pool_submit()`
-- > or `pool_shutdown()` again on the same pool afterwards.
--
-- **See Also:**
-- `pool_create()`, `pool_submit()`, `pool_map()`
public procedure pool_shutdown(sequence pool)
	atom job_ch = pool[1]
	sequence workers = pool[2]
	chan_close(job_ch)
	for i = 1 to length(workers) do
		sequence ignored = thread_join(workers[i])
		if length(ignored) then end if
	end for
	chan_destroy(job_ch)
end procedure

--****
-- ## Cooperative Cancellation Tokens

integer g_cancel_timer_inited = 0
integer g_cancel_timer_mode = 0 -- 0 = time(), 1 = POSIX clock_gettime(CLOCK_MONOTONIC), 2 = Win32 GetTickCount64
integer g_cancel_timer_fn = -1

function cancel_now()
	if not g_cancel_timer_inited then
		g_cancel_timer_inited = 1
		ifdef WINDOWS then
			atom k32 = machine_func(50, "kernel32.dll") -- M_OPEN_DLL
			if k32 != 0 then
				integer fn = machine_func(51, {k32, "GetTickCount64", {}, #03000010}) -- M_DEFINE_C, C_ULONGLONG
				if fn >= 0 then
					g_cancel_timer_fn = fn
					g_cancel_timer_mode = 2
				end if
			end if
		elsifdef UNIX then
			atom libc = machine_func(50, "") -- RTLD_DEFAULT
			if libc != 0 then
				integer fn = machine_func(51, {libc, "clock_gettime", {#01000004, #03000001}, #01000004}) -- C_INT, C_POINTER -> C_INT
				if fn >= 0 then
					g_cancel_timer_fn = fn
					g_cancel_timer_mode = 1
				end if
			end if
		end ifdef
	end if
	if g_cancel_timer_mode = 2 then
		return c_func(g_cancel_timer_fn, {}) / 1000.0
	elsif g_cancel_timer_mode = 1 then
		atom buf = allocate(16)
		integer rc = c_func(g_cancel_timer_fn, {1, buf}) -- CLOCK_MONOTONIC = 1
		atom secs = 0
		if rc = 0 then
			ifdef BITS64 then
				secs = peek8s(buf) + peek8s(buf + 8) / 1000000000.0
			elsedef
				secs = peek4s(buf) + peek4s(buf + 4) / 1000000000.0
			end ifdef
		end if
		free(buf)
		return secs
	end if
	return time()
end function

--**
-- Create a lightweight cooperative cancellation token integrated with `chan_select()`.
--
-- **Parameters:**
-- - `timeout_sec` (`atom`, default `-1`): Optional deadline in seconds (`< 0` means
--   no automatic deadline). Uses monotonic clocks (`clock_gettime(CLOCK_MONOTONIC)`
--   on POSIX, `GetTickCount64` on Windows, falling back to `time()`).
--
-- **Returns:**
-- `sequence` — Opaque token handle `{channel, flag, deadline}`.
--
-- > [!NOTE]
-- > Cancellation is **cooperative**: workers are never forcibly killed. Poll
-- > `cancel_is_set(tok)` periodically, block with `cancel_wait(tok)`, or include
-- > `{SELECT_RECV, cancel_chan(tok)}` in `chan_select()`.
--
-- **Example:**
-- ```euphoria
-- include std/thread.e
--
-- sequence tok = cancel_create(5.0)
-- -- Inside worker loop: if cancel_is_set(tok) then exit end if
-- cancel_fire(tok)
-- cancel_destroy(tok)
-- ```
--
-- **See Also:**
-- `cancel_fire()`, `cancel_is_set()`, `cancel_chan()`, `cancel_wait()`, `cancel_destroy()`, `chan_select()`
public function cancel_create(atom timeout_sec = -1)
	atom ch = chan_create(0)
	atom flag = shared_create(0)
	atom deadline = -1
	if timeout_sec >= 0 then
		deadline = cancel_now() + timeout_sec
	end if
	return {ch, flag, deadline}
end function

--**
-- Trigger cancellation on `tok` (idempotent). Closes the internal channel so
-- every thread waiting in `chan_select` or `cancel_wait` wakes immediately.
--
-- **Parameters:**
-- - `tok`: a token handle returned by `cancel_create`.
public procedure cancel_fire(sequence tok)
	atom ch = tok[1]
	atom flag = tok[2]
	shared_set(flag, 1)
	chan_close(ch)
end procedure

--**
-- Return `1` if `tok` has been canceled or its deadline has elapsed, else `0`.
--
-- **Parameters:**
-- - `tok`: a token handle returned by `cancel_create`.
public function cancel_is_set(sequence tok)
	atom ch = tok[1]
	atom flag = tok[2]
	atom deadline = tok[3]
	if shared_get(flag) != 0 then
		return 1
	end if
	if deadline >= 0 and cancel_now() >= deadline then
		shared_set(flag, 1)
		chan_close(ch)
		return 1
	end if
	return 0
end function

--**
-- Return the underlying channel handle of `tok` for direct use in `chan_select`.
-- When canceled, `chan_select` immediately reports `SELECT_CLOSED` for that case.
--
-- **Parameters:**
-- - `tok`: a token handle returned by `cancel_create`.
public function cancel_chan(sequence tok)
	return tok[1]
end function

--**
-- Block until `tok` is canceled, its deadline expires, or `timeout_sec` elapses.
--
-- **Parameters:**
-- - `tok`: a token handle returned by `cancel_create`.
-- - `timeout_sec`: max seconds to wait (default `-1` = wait until canceled/deadline).
--
-- **Returns:**
-- `1` if canceled (or token deadline elapsed), `0` if `timeout_sec` elapsed first.
public function cancel_wait(sequence tok, atom timeout_sec = -1)
	if cancel_is_set(tok) then
		return 1
	end if
	atom wait_sec = timeout_sec
	atom deadline = tok[3]
	integer deadline_won = 0
	if deadline >= 0 then
		atom rem = deadline - cancel_now()
		if rem <= 0 then
			cancel_fire(tok)
			return 1
		end if
		if wait_sec < 0 or rem <= wait_sec then
			wait_sec = rem
			deadline_won = 1
		end if
	end if
	sequence r = chan_select({{SELECT_RECV, tok[1]}}, wait_sec)
	if r[1] = SELECT_CLOSED then
		return 1
	end if
	if r[1] = SELECT_TIMEOUT and deadline_won then
		cancel_fire(tok)
		return 1
	end if
	if deadline >= 0 and cancel_now() >= deadline then
		cancel_fire(tok)
		return 1
	end if
	return 0
end function

--**
-- Destroy internal handles owned by `tok`.
--
-- **Parameters:**
-- - `tok` (`sequence`): Token handle returned by `cancel_create()`.
--
-- > [!WARNING]
-- > Call `cancel_destroy()` only after all threads calling `cancel_wait()`,
-- > `cancel_is_set()`, or `chan_select()` on `cancel_chan(tok)` have exited.
--
-- **See Also:**
-- `cancel_create()`, `cancel_fire()`
public procedure cancel_destroy(sequence tok)
	chan_destroy(tok[1])
	shared_destroy(tok[2])
end procedure

--****
-- ## Thread Introspection & Diagnostics

function status_label(integer st)
	if st = THREAD_SUSPENDED then
		return "SUSPENDED"
	elsif st = THREAD_RUNNING then
		return "RUNNING"
	elsif st = THREAD_FINISHED then
		return "FINISHED"
	elsif st = THREAD_ERROR then
		return "ERROR"
	end if
	return "NOT_FOUND"
end function

--**
-- Return a human-readable diagnostic snapshot of all known threads, their status,
-- and any captured runtime error message.
--
-- **Returns:**
-- `sequence` — Formatted multi-line string suitable for printing or logging.
--
-- **Example:**
-- ```euphoria
-- include std/thread.e
--
-- puts(1, thread_dump())
-- ```
--
-- **See Also:**
-- `thread_list()`, `thread_status()`, `thread_error()`, `thread_self()`
public function thread_dump()
	sequence tids = thread_list()
	atom self_id = thread_self()
	sequence report = sprintf("=== Euphoria MT Dump (self=%d, total=%d) ===\n",
		{self_id, length(tids)})
	for i = 1 to length(tids) do
		atom tid = tids[i]
		integer st = thread_status(tid)
		sequence line = sprintf("  tid=%-4d status=%-9s", {tid, status_label(st)})
		if tid = self_id then
			line &= " (self)"
		end if
		if st = THREAD_ERROR then
			object err = thread_error(tid)
			if sequence(err) then
				line &= " error=\"" & err & "\""
			end if
		end if
		report &= line & "\n"
	end for
	return report
end function
