# Threaded Euphoria — Progressive Concurrency Demo Suite

This directory contains a progressive, self-contained set of demos designed to teach native OS multithreading in **Threaded Euphoria** (`std/thread.e` and `std/try.e`), from introductory concepts to advanced concurrency patterns, C FFI integration, and stress benchmarking.

Every demo works in **both** the interpreter (`eui`) and the C translator (`euc`) on **Linux** and **Windows**.

---

## Learning Path

| # | Demo | Level | Concepts Covered |
|---|---|---|---|
| **01** | [01_hello_threads.ex](./01_hello_threads.ex) | Beginner | `thread_create` (suspended vs `auto_start = 1`), `thread_start`, `thread_join`, `thread_self`, `thread_cpu_count`, and isolated global snapshots |
| **02** | [02_mailbox_and_shared.ex](./02_mailbox_and_shared.ex) | Beginner | Built-in per-thread mailboxes (`thread_send`, `thread_recv`, `thread_try_recv`) and synchronized shared variables (`shared_create`, `shared_get`, `shared_set`, atomic `shared_add`) |
| **03** | [03_channels_pipeline.ex](./03_channels_pipeline.ex) | Intermediate | Go-style buffered & unbuffered channels (`chan_create`, `chan_send`, `chan_recv`, `chan_close`), multi-stage pipelines, and fan-out / fan-in workers |
| **04** | [04_error_isolation_and_try.ex](./04_error_isolation_and_try.ex) | Intermediate | Isolated worker crash capture (`THREAD_CRASH_ISOLATE`, `JOIN_ERROR`, `thread_error`) and pure-Euphoria `std/try.e` (`try_call`, `try_or`) with natural global rollback |
| **05** | [05_select_and_cond.ex](./05_select_and_cond.ex) | Intermediate / Advanced | Multiplexing channels with `chan_select()` + timeout/cancellation, and `mutex_*` + `cond_*` (`cond_wait`, `cond_timedwait`, `cond_broadcast`) start-gate barriers |
| **06** | [06_thread_pool_and_frozen.ex](./06_thread_pool_and_frozen.ex) | Advanced | Reusable worker pools (`pool_create`, `pool_submit`, `pool_await`, `pool_map`, `pool_shutdown`) paired with zero-copy read-only `shared_freeze()` (`frozen_len`, `frozen_at`, `frozen_slice`) |
| **07** | [07_hybrid_tasks_and_ffi.ex](./07_hybrid_tasks_and_ffi.ex) | Advanced | Hybrid M:N concurrency (OS threads running independent cooperative `task_*` schedulers), concurrent C `qsort()` callbacks, and foreign OS-thread callback auto-attach (`pthread_create` / `CreateThread`) |
| **08** | [08_stress_massive_threads.ex](./08_stress_massive_threads.ex) | Stress & Benchmark | Configurable massive thread waves (`[waves] [threads_per_wave]`), 16,000-message channel/mailbox storm with exact checksum, and concurrent error isolation under load |
| **09** | [09_win32_gui_threads.ex](./09_win32_gui_threads.ex) | GUI Integration (Windows) | Native Win32 API window (`user32.dll` / `std/dll.e`, x64 & x86, zero external DLLs) running 4 parallel prime-counting workers with live progress channel, cancellation, and a "Ping UI" responsiveness button (`--autotest` supported) |

---

## How to Run

### Linux (Interpreter & C Translator)
```bash
# Run with the interpreter (eui)
./source/build-linux-x64/eui -i include demo/threads/01_hello_threads.ex

# Translate to native C binary (euc) and run
./source/build-linux-x64/euc -c source/build-linux-x64/eu.cfg -i include -o /tmp/demo01 demo/threads/01_hello_threads.ex
/tmp/demo01

# Stress test with custom wave configuration (e.g. 10 waves x 50 threads = 500 wave threads)
./source/build-linux-x64/eui -i include demo/threads/08_stress_massive_threads.ex 10 50
```

### Windows (`cmd.exe` / PowerShell / WSL2)
```bat
REM Use -batch in automated/non-interactive shells to skip the "press any key" pause
source\build-windows-x64\eui.exe -batch -i include demo\threads\01_hello_threads.ex
```

---

## Key Concurrency Design Principles

1. **Isolated Heaps & Globals:** Each thread has its own thread-local heap, allocator slabs, and snapshot of globals captured at `thread_create()` time. Normal Euphoria code stays fast and free of hidden global locks.
2. **Explicit Safe Communication:** Exchange data safely via per-thread mailboxes (`thread_send`/`thread_recv`), shared variables (`shared_*` + atomic `shared_add`), Go-style channels (`chan_*` + `chan_select`), or zero-copy read-only frozen sequences (`shared_freeze`).
3. **Structured Lifecycle:** Always call `thread_join()`, `thread_join_all()`, or `pool_shutdown()` before `main` exits — exiting while workers are still `THREAD_RUNNING` produces a diagnostic `stderr` warning and writes `ex.err`.
