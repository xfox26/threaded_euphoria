# Threaded Euphoria

**Threaded Euphoria** is a fork of the [OpenEuphoria](https://github.com/OpenEuphoria/euphoria) programming language (`4.2.0` branch) adding **native OS-level multithreading** across the interpreter (`eui`), the Euphoria-to-C translator (`euc`), the C runtime (`eu.a`), and the standard library (`std/thread.e`, `std/try.e`) on **Linux** and **Windows**.

---

## Key Features

- **Real Multi-Core OS Threads (`std/thread.e`):**
  - 1:1 native OS threads (**POSIX pthreads** on Linux, **Win32 `_beginthreadex` / `SRWLOCK` / `CONDITION_VARIABLE`** on Windows — zero external runtime DLLs).
  - Familiar ergonomics inspired by Euphoria's cooperative `task_*` API: `thread_create(rid, args, auto_start = 0)`, `thread_start`, `thread_join`, `thread_join_all`, `thread_self`, `thread_status`, `thread_error`, `thread_list`, `thread_yield`, `thread_sleep`, `thread_cpu_count`.
- **Isolated Per-Thread Heaps & Globals (Lock-Free Normal Execution):**
  - Every worker thread runs with its own `_Thread_local` heap, allocator slabs, and a snapshot of the parent's globals captured at `thread_create()` time.
  - Standard Euphoria code remains fast and free of hidden global interpreter locks (no GIL) and immune to accidental data races on module globals.
- **Explicit, Ergonomic Concurrency Primitives:**
  - **Built-in Per-Thread Mailboxes:** `thread_send`, `thread_recv`, `thread_try_recv` (including `main` at `tid = 0`).
  - **Synchronized Shared Variables:** `shared_create`, `shared_get`, `shared_set`, atomic `shared_add` (with automatic integer-to-double overflow promotion), `shared_destroy`.
  - **Go-Style Channels & Multiplexing:** buffered and unbuffered rendezvous channels (`chan_create`, `chan_send`, `chan_try_send`, `chan_recv`, `chan_try_recv`, `chan_close`, `chan_is_closed`, `chan_len`, `chan_cap`, `chan_destroy`) plus fair, zero-busy-wait **`chan_select()`** with timeout.
  - **Zero-Copy Read-Only Frozen Sequences:** `shared_freeze`, `frozen_len`, `frozen_at` (index or nested path `{i, j, ...}`), `frozen_slice`, `frozen_get`, `frozen_destroy` backed by read-write locks for parallel lock-free reader scaling.
  - **Low-Level Sync & Worker Pools:** `mutex_*`, `cond_*` (`cond_wait`, `cond_timedwait`, `cond_signal`, `cond_broadcast`), and reusable **`pool_*`** (`pool_create`, `pool_submit`, `pool_submit_proc`, `pool_await`, `pool_map`, `pool_shutdown`).
- **Isolated Error Capture & Pure-Euphoria `std/try.e`:**
  - Under the default `THREAD_CRASH_ISOLATE` policy, a fatal error inside a worker is cleanly captured (`{JOIN_ERROR, message}`) without killing the main process.
  - Built atop isolated workers, `include std/try.e` provides `try_call`, `try_proc`, and `try_or` with automatic global rollback.
- **Hybrid M:N Tasks & Full C FFI / Foreign-Thread Callbacks:**
  - Every OS thread runs its own independent cooperative `task_*` scheduler (POSIX `<ucontext.h>` fibers on Linux, Win32 Fibers on Windows).
  - Thread-safe `open_dll`, `define_c_func`/`proc`, concurrent synchronous `call_back()` invocations, and **automatic foreign OS-thread attach** (`pthread_create` / `CreateThread` callbacks auto-attach and clean up TLS automatically on thread exit).

---

## Installation (Prebuilt Release Archives)

After downloading and extracting a release archive (`threaded-euphoria-*.tar.gz` or `.zip`):

> **IMPORTANT — Configure `bin/eu.cfg` before first use:**
> The default `bin/eu.cfg` inside the archive uses a placeholder installation path (`/usr/local/threaded-euphoria` on Linux, `C:\threaded-euphoria` on Windows). Run the included configuration script from the extracted root directory to automatically point `bin/eu.cfg` to your actual folder:
>
> - **Linux:**
>   ```bash
>   ./makecfg.sh
>   ```
>   *(Optionally pass `X86`, `X86_64`, `ARM`, or `ARM64` to override auto-detection.)*
> - **Windows:**
>   ```bat
>   makecfg.bat
>   ```
>   *(Optionally pass `X86` or `X86_64` to override auto-detection.)*
>
> You can also edit `bin/eu.cfg` manually if you prefer a custom layout, and add `bin/` to your `PATH`. Run `eui -v` to verify (`Threaded Euphoria Interpreter ...`).

---

## Quick Example

```euphoria
include std/thread.e

function square(integer x)
    return x * x
end function

procedure main()
    sequence pool = pool_create(4)
    sequence results = pool_map(pool, routine_id("square"), {1, 2, 3, 4, 5, 6, 7, 8})
    pool_shutdown(pool)

    printf(1, "Squares computed across 4 OS threads: ")
    ? results
end procedure

main()
```

### Safe Error Isolation (`std/try.e`)

```euphoria
include std/error.e
include std/try.e

function risky(integer x)
    if x = 0 then
        crash("cannot process zero")
    end if
    return 100 / x
end function

sequence r = try_call(routine_id("risky"), {0})
if r[1] = TRY_ERROR then
    printf(1, "Caught cleanly: %s\n", {r[2]})
end if
```

---

## Progressive Demo Suite (`demo/threads/`)

Explore the 9 progressive demos (beginner → stress benchmark → Win32 native GUI) in [demo/threads/README.md](./demo/threads/README.md):

| # | Demo | Topic |
|---|---|---|
| 01 | [01_hello_threads.ex](./demo/threads/01_hello_threads.ex) | Lifecycle, return values, and isolated global snapshots |
| 02 | [02_mailbox_and_shared.ex](./demo/threads/02_mailbox_and_shared.ex) | Per-thread mailboxes and atomic `shared_*` / `shared_add` |
| 03 | [03_channels_pipeline.ex](./demo/threads/03_channels_pipeline.ex) | Buffered/unbuffered channels, pipelines, and fan-out/fan-in |
| 04 | [04_error_isolation_and_try.ex](./demo/threads/04_error_isolation_and_try.ex) | Isolated worker crashes and `std/try.e` natural rollback |
| 05 | [05_select_and_cond.ex](./demo/threads/05_select_and_cond.ex) | `chan_select()` multiplexing + `mutex_*`/`cond_*` barriers |
| 06 | [06_thread_pool_and_frozen.ex](./demo/threads/06_thread_pool_and_frozen.ex) | `pool_*` worker pools + zero-copy `shared_freeze()` datasets |
| 07 | [07_hybrid_tasks_and_ffi.ex](./demo/threads/07_hybrid_tasks_and_ffi.ex) | Hybrid M:N `task_*`, concurrent `qsort` FFI, and foreign C-thread auto-attach |
| 08 | [08_stress_massive_threads.ex](./demo/threads/08_stress_massive_threads.ex) | Configurable massive thread waves, 16k message storm, and error stress test |
| 09 | [09_win32_gui_threads.ex](./demo/threads/09_win32_gui_threads.ex) | Native Win32 GUI (`user32.dll`, zero external DLLs) with 4 parallel workers |

---

## Building from Source

### Prerequisites (Debian / Ubuntu / WSL2)
- Bootstrap Euphoria `4.1.0+` on `PATH`
- `build-essential`, `ccache`, `zip`, `wget`
- For Windows cross-compilation: `mingw-w64` (`x86_64-w64-mingw32-gcc` / `i686-w64-mingw32-gcc`)

### Linux (`linux-x64`)
```bash
cd source
make -f build.mak -j2 PLATFORM=linux-x64 USE_CCACHE=1 WITH_EUBIN=1 WITH_EUDOC=0 WITH_CREOLE=0 eubin
make -f build.mak PLATFORM=linux-x64 USE_CCACHE=1 WITH_EUBIN=1 WITH_EUDOC=0 WITH_CREOLE=0 config-linux-x64.gnu
for t in library shared-library debug-library debug-shared-library backend interpreter translator tools; do
    make -f build.mak -j2 PLATFORM=linux-x64 USE_CCACHE=1 WITH_EUBIN=1 WITH_EUDOC=0 WITH_CREOLE=0 "$t"
done
```

### Windows Cross-Compile (`windows-x64`)
```bash
cd source
make -f build.mak PLATFORM=windows-x64 USE_CCACHE=1 WITH_EUBIN=1 WITH_EUDOC=0 WITH_CREOLE=0 config-windows-x64.gnu
for t in library backend interpreter translator tools; do
    make -f build.mak -j2 PLATFORM=windows-x64 USE_CCACHE=1 WITH_EUBIN=1 WITH_EUDOC=0 WITH_CREOLE=0 "$t"
done
```

### Running the Concurrency Test Suite
```bash
cd tests
../source/build-linux-x64/eutest \
    -eui ../source/build-linux-x64/eui \
    -euc ../source/build-linux-x64/euc \
    -lib ../source/build-linux-x64/eu.a \
    -i ../include \
    t_threads.e t_mailbox.e t_shared.e t_channels.e t_mutex.e \
    t_thread_errors.e t_thread_tasks.e t_thread_ffi.e \
    t_cond.e t_chan_select.e t_frozen.e t_thread_pool.e t_try.e t_foreign_callback.e
```
*(All 14 suites are verified in both `eui` and `euc`, plus Linux ThreadSanitizer & AddressSanitizer with 0 data races and 0 memory errors, and Windows x64 `eui.exe -batch` + cross-translated `.exe`.)*

---

## Documentation

- **Upstream Euphoria Manual:** [docs/](./docs/)
- **Demo Guide:** [demo/threads/README.md](./demo/threads/README.md)
- **Engineering Docs (Portuguese & AI-Structured):** [project_docs/human/README.md](./project_docs/human/README.md) and [project_docs/ai/CONTEXT.md](./project_docs/ai/CONTEXT.md)

## License

Threaded Euphoria preserves the original permissive **OpenEuphoria Group / RDS license** — see [LICENSE](./LICENSE) for full terms.
