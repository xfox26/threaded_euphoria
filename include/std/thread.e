--****
-- == Native Multithreading (`std/thread.e`)
--
-- Native OS multithreading for Threaded Euphoria (Linux pthreads & Windows Win32 threads).
-- Provides isolated per-thread heaps/globals with parent snapshot at spawn,
-- direct per-thread mailboxes, synchronized shared variables (`shared_*` + atomic `shared_add`),
-- Go-style buffered/unbuffered channels (`chan_*`), and mutexes (`mutex_*`).
--

namespace thread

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

-- `chan_select` operation & result tags
public constant
	SELECT_CLOSED  = -1,
	SELECT_TIMEOUT =  0,
	SELECT_RECV    =  1,
	SELECT_SEND    =  2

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

--****
-- === Go-Style Channel Multiplexing (`chan_select`)

--**
-- Wait on multiple channel operations simultaneously with optional timeout.
--
-- Each element of `cases` can be:
-- * `ch` (atom) — shorthand for receiving from channel `ch`
-- * `{ch}` — receive from channel `ch`
-- * `{SELECT_RECV, ch}` — receive from channel `ch`
-- * `{SELECT_SEND, ch, value}` — send `value` to channel `ch`
--
-- `timeout_sec`:
-- * `< 0` (default `-1`): block indefinitely until a case completes or a channel closes
-- * `= 0`: non-blocking poll (immediately returns `{SELECT_TIMEOUT, 0, 0}` if none ready)
-- * `> 0`: wait up to `timeout_sec` seconds
--
-- Returns a 3-element sequence:
-- * `{SELECT_RECV, case_index, value}` — received `value` from `cases[case_index]`
-- * `{SELECT_SEND, case_index, 0}` — sent value to `cases[case_index]`
-- * `{SELECT_CLOSED, case_index, 0}` — channel at `cases[case_index]` is closed
-- * `{SELECT_TIMEOUT, 0, 0}` — timed out (or no case ready when `timeout_sec = 0`)
public function chan_select(sequence cases, atom timeout_sec = -1)
	return machine_func(M_CHAN_SELECT, {cases, timeout_sec})
end function

--****
-- === Condition Variables (`cond_*`)

--**
-- Create a new condition variable handle.
public function cond_create()
	return machine_func(M_COND_CREATE, 0)
end function

--**
-- Atomically release `mtx`, wait until `cv` is signaled/broadcast, then reacquire `mtx`.
-- Always call inside a `while` loop checking your predicate to handle spurious wakeups.
public procedure cond_wait(atom cv, atom mtx)
	machine_proc(M_COND_WAIT, {cv, mtx})
end procedure

--**
-- Same as `cond_wait`, but waits at most `timeout_sec` seconds.
-- Returns `1` if woken by signal/broadcast, or `0` if timed out.
public function cond_timedwait(atom cv, atom mtx, atom timeout_sec)
	return machine_func(M_COND_TIMEDWAIT, {cv, mtx, timeout_sec})
end function

--**
-- Wake one thread waiting on condition variable `cv`.
public procedure cond_signal(atom cv)
	machine_proc(M_COND_SIGNAL, cv)
end procedure

--**
-- Wake all threads waiting on condition variable `cv`.
public procedure cond_broadcast(atom cv)
	machine_proc(M_COND_BROADCAST, cv)
end procedure

--**
-- Destroy condition variable handle `cv`.
public procedure cond_destroy(atom cv)
	machine_proc(M_COND_DESTROY, cv)
end procedure

--****
-- === Zero-Copy Read-Only Shared Sequences (`shared_freeze` / `frozen_*`)

--**
-- Freeze any Euphoria sequence (or atom) into an immutable, read-only shared handle.
-- Multiple threads can concurrently read elements (`frozen_at`), lengths (`frozen_len`),
-- and slices (`frozen_slice`) with parallel lock-free reader scaling and zero full-sequence copies.
public function shared_freeze(object val)
	return machine_func(M_SHARED_FREEZE, val)
end function

--**
-- Return the top-level length of frozen sequence `fz` in O(1) without copying.
public function frozen_len(atom fz)
	return machine_func(M_FROZEN_LEN, fz)
end function

--**
-- Read element at 1-based `index` (integer) or nested path sequence `{i, j, ...}` from `fz`
-- without copying the rest of the frozen sequence.
public function frozen_at(atom fz, object index_or_path)
	return machine_func(M_FROZEN_AT, {fz, index_or_path})
end function

--**
-- Read slice `start..stop` from frozen sequence `fz` without unpacking the whole sequence.
public function frozen_slice(atom fz, integer start_idx, integer end_idx)
	return machine_func(M_FROZEN_SLICE, {fz, start_idx, end_idx})
end function

--**
-- Unpack a thread-local mutable copy of the entire frozen value `fz`.
public function frozen_get(atom fz)
	return machine_func(M_FROZEN_GET, fz)
end function

--**
-- Release and destroy frozen handle `fz`.
public procedure frozen_destroy(atom fz)
	machine_proc(M_FROZEN_DESTROY, fz)
end procedure

--****
-- === Thread Pool (`pool_*`)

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
-- Create a reusable pool of `num_workers` OS worker threads (defaults to `thread_cpu_count()`).
-- `queue_cap` sets the buffered job queue capacity (defaults to `num_workers * 4`).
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
-- Return the number of worker threads in `pool`.
public function pool_size(sequence pool)
	return length(pool[2])
end function

--**
-- Submit a function `rid` with `args` to `pool`.
-- Returns a future handle to collect the result via `pool_await(future)`.
public function pool_submit(sequence pool, integer rid, sequence args = {})
	atom fut = chan_create(1)
	integer st = chan_send(pool[1], {1, rid, args, fut})
	if st = CHAN_CLOSED then
		chan_close(fut)
	end if
	return fut
end function

--**
-- Submit a procedure `rid` with `args` to `pool`.
-- If `want_future = 1`, returns a future handle delivering `{JOIN_OK, 0}`;
-- otherwise runs fire-and-forget (returns `0`) and completes before `pool_shutdown`.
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
-- Wait for a future returned by `pool_submit` / `pool_submit_proc`, destroy it,
-- and return `{JOIN_OK, value}` (or `{JOIN_ERROR, msg}` if closed).
public function pool_await(atom fut)
	sequence r = chan_recv(fut)
	chan_destroy(fut)
	if r[1] = CHAN_OK then
		return r[2]
	end if
	return {JOIN_ERROR, "pool future closed before delivering a result"}
end function

--**
-- Parallel map: apply 1-argument function `rid` to every element of `items` across `pool`,
-- returning the sequence of results in the exact original order.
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
-- Gracefully shut down `pool`: stop accepting new jobs, drain all queued jobs,
-- join every worker thread, and destroy the internal job channel.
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
