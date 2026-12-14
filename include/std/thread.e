--****
-- == Native Multithreading (`std/thread.e`)
--
-- Native OS multithreading for Threaded Euphoria (Linux pthreads & Windows Win32 threads).
-- Provides isolated per-thread heaps/globals with parent snapshot at spawn,
-- direct per-thread mailboxes, synchronized shared variables (`shared_*` + atomic `shared_add`),
-- Go-style buffered/unbuffered channels (`chan_*`), and mutexes (`mutex_*`).
--

namespace thread

-- Internal machine_func / machine_proc opcodes (range 300..334)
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
	M_SHARED_DESTROY      = 334

--****
-- === Public Constants

-- Thread lifecycle states (returned by `thread_status`)
public constant
	THREAD_NOT_FOUND = -1,
	THREAD_SUSPENDED =  0,
	THREAD_RUNNING   =  1,
	THREAD_FINISHED  =  2,
	THREAD_ERROR     =  3

-- Worker runtime error policies (`thread_set_crash_policy` / `thread_get_crash_policy`)
public constant
	THREAD_CRASH_ISOLATE = 0,
	THREAD_CRASH_ABORT   = 1

-- Channel and mailbox operation status codes
public constant
	CHAN_CLOSED = -1,
	CHAN_EMPTY  =  0,
	CHAN_FULL   =  0,
	CHAN_OK     =  1

-- `thread_join` result tag (`{JOIN_OK, value}` or `{JOIN_ERROR, error_message}`)
public constant
	JOIN_ERROR = 0,
	JOIN_OK    = 1

--****
-- === Thread Lifecycle & Control

--**
-- Create a native OS worker thread.
-- By default (`auto_start = 0`), the thread starts in `THREAD_SUSPENDED` state
-- until `thread_start(tid)` is called (mirroring `task_create`).
-- Pass `auto_start = 1` to start execution immediately.
-- Accepts both `procedure` and `function` routine IDs.
public function thread_create(integer rid, sequence args = {}, integer auto_start = 0)
	return machine_func(M_THREAD_CREATE, {rid, args, auto_start})
end function

--**
-- Start a previously created suspended thread.
-- Returns `1` on success, `0` if invalid or already started.
public function thread_start(atom tid)
	return machine_func(M_THREAD_START, tid)
end function

--**
-- Wait for thread `tid` to finish and collect its result.
-- Returns `{JOIN_OK, value}` (where `value` is `0` for procedures)
-- or `{JOIN_ERROR, error_message}`.
public function thread_join(atom tid)
	return machine_func(M_THREAD_JOIN, tid)
end function

--**
-- Wait for all running/finished worker threads (other than the calling thread).
-- Suspended threads are not started.
public procedure thread_join_all()
	machine_proc(M_THREAD_JOIN_ALL, 0)
end procedure

--**
-- Return the current thread ID (`0` for the main thread, `>= 1` for workers).
public function thread_self()
	return machine_func(M_THREAD_SELF, 0)
end function

--**
-- Return the current status (`THREAD_*`) of thread `tid`.
public function thread_status(atom tid)
	return machine_func(M_THREAD_STATUS, tid)
end function

--**
-- Return the captured error message of thread `tid` if in `THREAD_ERROR`, or `""`.
public function thread_error(atom tid)
	return machine_func(M_THREAD_ERROR, tid)
end function

--**
-- Return a sequence of active/unjoined thread IDs (including `0`).
public function thread_list()
	return machine_func(M_THREAD_LIST, 0)
end function

--**
-- Hint the OS scheduler to yield the current thread's time slice.
public procedure thread_yield()
	machine_proc(M_THREAD_YIELD, 0)
end procedure

--**
-- Sleep only the current thread for `seconds` (supports fractional seconds).
public procedure thread_sleep(atom seconds)
	machine_proc(M_THREAD_SLEEP, seconds)
end procedure

--**
-- Return the number of logical CPU cores available on the host.
public function thread_cpu_count()
	return machine_func(M_THREAD_CPU_COUNT, 0)
end function

--**
-- Set the global worker crash policy (`THREAD_CRASH_ISOLATE` or `THREAD_CRASH_ABORT`).
public procedure thread_set_crash_policy(integer policy)
	object ignored = machine_func(M_THREAD_CRASH_POLICY, policy)
	if atom(ignored) then end if
end procedure

--**
-- Get the current global worker crash policy.
public function thread_get_crash_policy()
	return machine_func(M_THREAD_CRASH_POLICY, -1)
end function

--****
-- === Per-Thread Direct Mailbox

--**
-- Send any Euphoria value `msg` to thread `tid`'s built-in mailbox.
-- Returns `1` (`CHAN_OK`) if queued, or `0` if `tid` does not exist or has exited.
public function thread_send(atom tid, object msg)
	return machine_func(M_THREAD_SEND, {tid, msg})
end function

--**
-- Block until a message arrives in the current thread's mailbox and return it.
public function thread_recv()
	return machine_func(M_THREAD_RECV, 0)
end function

--**
-- Non-blocking check of the current thread's mailbox.
-- Returns `{CHAN_OK, msg}` or `{CHAN_EMPTY, 0}`.
public function thread_try_recv()
	return machine_func(M_THREAD_TRY_RECV, 0)
end function

--****
-- === Synchronized Shared Variables (`shared_*`)

--**
-- Create a thread-safe shared variable initialized to `initial_val`.
public function shared_create(object initial_val = 0)
	return machine_func(M_SHARED_CREATE, initial_val)
end function

--**
-- Read a thread-local copy of the current value stored in `sv`.
public function shared_get(atom sv)
	return machine_func(M_SHARED_GET, sv)
end function

--**
-- Atomically replace the value stored in `sv`.
public procedure shared_set(atom sv, object val)
	machine_proc(M_SHARED_SET, {sv, val})
end procedure

--**
-- Atomically add `delta` to a numeric shared variable `sv` and return the new value.
public function shared_add(atom sv, atom delta)
	return machine_func(M_SHARED_ADD, {sv, delta})
end function

--**
-- Destroy shared variable handle `sv`.
public procedure shared_destroy(atom sv)
	machine_proc(M_SHARED_DESTROY, sv)
end procedure

--****
-- === Go-Style Channels (`chan_*`)

--**
-- Create a channel. `capacity = 0` creates an unbuffered synchronous rendezvous channel;
-- `capacity > 0` creates a buffered FIFO channel.
public function chan_create(integer capacity = 0)
	return machine_func(M_CHAN_CREATE, capacity)
end function

--**
-- Send `val` to channel `ch`, blocking if full (or until received if unbuffered).
-- Returns `CHAN_OK` (`1`) or `CHAN_CLOSED` (`-1`).
public function chan_send(atom ch, object val)
	return machine_func(M_CHAN_SEND, {ch, val})
end function

--**
-- Non-blocking send on channel `ch`.
-- Returns `CHAN_OK` (`1`), `CHAN_FULL` (`0`), or `CHAN_CLOSED` (`-1`).
public function chan_try_send(atom ch, object val)
	return machine_func(M_CHAN_TRY_SEND, {ch, val})
end function

--**
-- Receive from channel `ch`, blocking until a value is available or channel is closed.
-- Returns `{CHAN_OK, val}` or `{CHAN_CLOSED, 0}`.
public function chan_recv(atom ch)
	return machine_func(M_CHAN_RECV, ch)
end function

--**
-- Non-blocking receive on channel `ch`.
-- Returns `{CHAN_OK, val}`, `{CHAN_EMPTY, 0}`, or `{CHAN_CLOSED, 0}`.
public function chan_try_recv(atom ch)
	return machine_func(M_CHAN_TRY_RECV, ch)
end function

--**
-- Close channel `ch` (idempotent) and wake all waiting senders/receivers.
public procedure chan_close(atom ch)
	machine_proc(M_CHAN_CLOSE, ch)
end procedure

--**
-- Return `1` if channel `ch` is closed (or invalid), `0` otherwise.
public function chan_is_closed(atom ch)
	return machine_func(M_CHAN_IS_CLOSED, ch)
end function

--**
-- Return the number of elements currently queued in channel `ch`.
public function chan_len(atom ch)
	return machine_func(M_CHAN_LEN, ch)
end function

--**
-- Return the buffer capacity of channel `ch` (`0` for unbuffered).
public function chan_cap(atom ch)
	return machine_func(M_CHAN_CAP, ch)
end function

--**
-- Close and destroy channel handle `ch`.
public procedure chan_destroy(atom ch)
	machine_proc(M_CHAN_DESTROY, ch)
end procedure

--****
-- === Mutexes (`mutex_*`)

--**
-- Create a new mutex handle.
public function mutex_create()
	return machine_func(M_MUTEX_CREATE, 0)
end function

--**
-- Acquire mutex `mtx` (blocking until available).
public procedure mutex_lock(atom mtx)
	machine_proc(M_MUTEX_LOCK, mtx)
end procedure

--**
-- Try to acquire mutex `mtx` without blocking.
-- Returns `1` if acquired, `0` if already locked.
public function mutex_trylock(atom mtx)
	return machine_func(M_MUTEX_TRYLOCK, mtx)
end function

--**
-- Release mutex `mtx`.
public procedure mutex_unlock(atom mtx)
	machine_proc(M_MUTEX_UNLOCK, mtx)
end procedure

--**
-- Destroy mutex handle `mtx`.
public procedure mutex_destroy(atom mtx)
	machine_proc(M_MUTEX_DESTROY, mtx)
end procedure
