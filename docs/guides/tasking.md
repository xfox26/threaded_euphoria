# Cooperative Multitasking (`std/task.e`)

## Introduction

Euphoria lets you define multiple independent cooperative **tasks**. Each task
maintains its own execution point, call stack, and private variables while
sharing globals with other tasks running on the **same OS thread**. The
built-in task scheduler decides which task runs next whenever a task yields.

> [!TIP]
> Need true multi-core parallelism or non-blocking C library calls? Use
> **native OS threads** via [`std/thread.e`](threading.md) or
> [`std/parallel.e`](../std_parallel.html). In Euphoria MT, every OS thread
> owns its own independent cooperative `task_*` scheduler (hybrid M:N
> concurrency).

---

## Why Use Cooperative Tasks?

- **Games and simulations:** animate many entities at independent intervals
  with deterministic timing.
- **Responsive single-thread event loops:** interleave background state
  machines with UI or keyboard polling without mutexes.
- **Non-blocking I/O state machines:** check asynchronous I/O readiness across
  many connections on one thread while yielding during waits.
- **Producer/consumer logic:** split work cleanly into two logical flows that
  cooperate at safe points.

---

## Types of Tasks

- **Real-time tasks** (`task_schedule(tid, {min_sec, max_sec})`): activated at
  regular wall-clock intervals (for example, every `0.1` s or every `2.5`–`3.0` s).
- **Time-share tasks** (`task_schedule(tid, count)`): receive a share of CPU
  turns without rigid clock intervals.

You can reschedule a task dynamically at any time or switch it between
real-time and time-share scheduling.

---

## Small Example

In this example, the main task creates two real-time tasks that print on
independent schedules while the main loop listens for `'q'` to exit:

```euphoria
include std/task.e
include std/console.e

constant TRUE = 1, FALSE = 0

type boolean(integer x)
    return x = 0 or x = 1
end type

boolean t1_running, t2_running

procedure task1(sequence message)
    for i = 1 to 10 do
        printf(1, "task1 (%d) %s\n", {i, message})
        task_yield()
    end for
    t1_running = FALSE
end procedure

procedure task2(sequence message)
    for i = 1 to 10 do
        printf(1, "task2 (%d) %s\n", {i, message})
        task_yield()
    end for
    t2_running = FALSE
end procedure

puts(1, "main task: start\n")

atom t1 = task_create(routine_id("task1"), {"Hello"})
atom t2 = task_create(routine_id("task2"), {"Goodbye"})

task_schedule(t1, {2.5, 3})
task_schedule(t2, {5, 5.1})

t1_running = TRUE
t2_running = TRUE

while t1_running or t2_running do
    if get_key() = 'q' then
        exit
    end if
    task_yield()
end while

puts(1, "main task: stop\n")
```

---

## Built-In Scheduler Advantage

Because the task scheduler is built directly into the Euphoria runtime (POSIX
`<ucontext.h>` fibers on Linux, Win32 Fibers on Windows), a task can call
`task_yield()` from arbitrarily deep nested routines. When resumed, it picks
up immediately after `task_yield()` with its entire call stack and private
variables intact.

Simply insert `task_yield()` calls at safe logical checkpoints so no single
task monopolizes the OS thread.

---

## Cooperative Tasks vs. Native OS Threads

| Feature | Cooperative Tasks (`std/task.e`) | Native Threads (`std/thread.e`) |
| :--- | :--- | :--- |
| Scheduling | Cooperative (`task_yield()`) | Preemptive OS scheduler |
| Multi-core parallelism | No (single OS thread) | Yes (1:1 OS threads across all cores) |
| Blocking I/O or C FFI | Blocks all tasks on that OS thread | Blocks only the calling OS thread |
| Globals | Shared among tasks on the same OS thread | Isolated per thread (snapshot at spawn) |
| Communication | Shared globals / queues | Mailboxes, channels, `shared_*`, `shared_freeze()` |
| Error isolation | Fatal error ends the thread/process | Isolated per thread (`JOIN_ERROR` / `std/try.e`) |

> [!NOTE]
> **`std/task.e` badge: `isolated-per-thread`.** Never pass a `task_id` created
> on one OS thread to `task_schedule()`, `task_suspend()`, or `task_kill()` on
> another OS thread.

Classic preemptive threading risks unsynchronized read-modify-write races such
as `x = x + 1` on shared globals. Euphoria MT eliminates that problem by
isolating heaps and module globals per OS thread while keeping cooperative
tasks race-free inside each thread.

## See Also

- [Native Multithreading](threading.md)
- [API Reference: `std/task.e`](../std_task.html)
- [API Reference: `std/thread.e`](../std_thread.html)
