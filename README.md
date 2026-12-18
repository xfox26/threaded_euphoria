# Threaded Euphoria

[![Latest Release](https://img.shields.io/github/v/release/xfox26/threaded_euphoria?include_prereleases&label=release)](https://github.com/xfox26/threaded_euphoria/releases/latest)
[![CI](https://img.shields.io/github/actions/workflow/status/xfox26/threaded_euphoria/ci.yml?branch=master&label=CI%20%2B%20TSan%2FASan)](https://github.com/xfox26/threaded_euphoria/actions/workflows/ci.yml)
[![Platforms](https://img.shields.io/badge/platforms-linux%20%28x64%20x86%20arm64%20arm%29%20%7C%20windows%20%28x64%20x86%29-blue)](https://github.com/xfox26/threaded_euphoria/releases/latest)
[![License](https://img.shields.io/badge/license-Euphoria%20%28BSD--style%29-green)](./LICENSE)

**Threaded Euphoria** is an independent fork of the [OpenEuphoria](https://github.com/OpenEuphoria/euphoria) programming language (`4.2.0` branch) bringing **true 1:1 OS-level multithreading** (no GIL) across the interpreter (`eui`), the Euphoria-to-C translator (`euc`), the runtime (`eu.a`), and the standard library (`std/thread.e`, `std/try.e`) on **Linux** and **Windows**.

---

## Download & Zero-Config Installation

Grab the latest prebuilt archive from **[GitHub Releases](https://github.com/xfox26/threaded_euphoria/releases/latest)**:

- **Extract and run — zero configuration required.** Both `eui` and `euc` automatically discover `<eu_root>/include` and `<eu_root>/lib/` relative to the executable path (`/proc/self/exe` on Linux, `GetModuleFileName` on Windows) — no `EUDIR`, no `LD_LIBRARY_PATH`, and no mandatory setup script.
- *(Optional)* `makecfg.sh` (Linux) and `makecfg.bat` (Windows) are still included if you want to generate an explicit `bin/eu.cfg` for a fixed installation directory or custom cross-compile target.
- Add `bin/` to your `PATH` and run `eui -v` to confirm (`Threaded Euphoria Interpreter ...`).

### Pure vs. Bundle Flavors

| Flavor | Contents | Best For |
| :--- | :--- | :--- |
| **Pure** (`threaded-euphoria-<tag>-<platform>`) | Language runtime (`eui`, `euc`, `eub`, `eu.a`, tools), `std/` library, docs, demos | Minimal installs and standalone CLI tools |
| **Bundle** (`threaded-euphoria-bundle-<tag>-<platform>`) | **Pure** + official ecosystem extensions pre-installed in `include/ext/` and `lib/` (`eu-json`, `eu-sqlite`, `eu-audio`, `EULibCurl`, `paho.mqtt.euphoria`, `eu-lvgl`) | Batteries-included apps (GUI, HTTP/WS, MQTT, SQLite, JSON, Audio) |

> **Mix & match:** Pure users can install any individual extension later simply by extracting its release archive over the same `<eu_root>/` directory. `open_dll()` automatically resolves libraries inside `<eu_root>/lib/`.

---

## OpenEuphoria 4.2.0 vs. Threaded Euphoria

| Feature | OpenEuphoria 4.2.0 | Threaded Euphoria |
| :--- | :--- | :--- |
| Parallelism | Cooperative `task_*` (single core) | **1:1 OS threads** (POSIX `pthreads` / Win32 `_beginthreadex`) + per-thread `task_*` (hybrid M:N) |
| GIL / Global Lock | Single VM thread | **No GIL** — isolated `_Thread_local` heaps, allocator, and snapshot of globals |
| Concurrency API | None | **`std/thread.e`**: mailboxes, `chan_*`, `chan_select()`, `shared_*`, `shared_freeze()`, `mutex_*`, `cond_*`, `pool_*` |
| Error Isolation | Process terminates on fatal error | `THREAD_CRASH_ISOLATE` + pure-Euphoria **`std/try.e`** (`try_call`, `try_proc`, `try_or`) |
| C FFI & Callbacks | Single-threaded | Thread-safe `open_dll`/`call_back` + **automatic foreign C-thread attach** |
| Packaging & Setup | Manual `eu.cfg` / legacy installers | **Zero-config portable archives** for 6 targets (`linux-x64/x86/arm64/arm`, `windows-x64/x86`) |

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

## Benchmarks

Reproducible single-thread, parallel, and runtime benchmark suites live in [benchmarks/](./benchmarks/README.md).
Verified delta of final Threaded Euphoria vs. single-threaded OpenEuphoria `4.1.0` (`OldBin`, lower is faster):

| Platform | Runtime | Mean Delta vs. 4.1.0 | Notes |
| :--- | :--- | :---: | :--- |
| `windows-x64` | `eui` | **-29.6%** | Faster on 28/29 probes |
| `linux-x64` | `eui` | **-19.8%** | Faster on 28/29 probes |
| `windows-x86` | `eui` | **-11.8%** | Faster on 26/29 probes |
| `linux-x64` | `euc` | **-4.3%** | Faster on 25/28 probes (`ST-08` multi-global `1.66x` faster after `_0g_fn`/SLP fix) |
| `windows-x64` | `euc` | **-10.8%** (`ST-08`) | `24.80 ms → 7.3 ms` after `_0g_fn` hoist + `-fno-tree-slp-vectorize` |
| `windows-x86` | `euc` | **-30.6%** (`ST-08`) | `21.73 ms → 7.4 ms` (`0` `__emutls_get_address` calls across all binaries) |

---

## Progressive Demo Suite (`demo/threads/`)

Explore the 9 progressive demos (beginner → stress → Win32 native GUI) in [demo/threads/README.md](./demo/threads/README.md):

| # | Demo | Topic |
|---|---|---|
| 01 | [01_hello_threads.ex](./demo/threads/01_hello_threads.ex) | Lifecycle, return values, and isolated global snapshots |
| 02 | [02_mailbox_and_shared.ex](./demo/threads/02_mailbox_and_shared.ex) | Per-thread mailboxes and atomic `shared_*` / `shared_add` |
| 03 | [03_channels_pipeline.ex](./demo/threads/03_channels_pipeline.ex) | Buffered/unbuffered channels, pipelines, and fan-out/fan-in |
| 04 | [04_error_isolation_and_try.ex](./demo/threads/04_error_isolation_and_try.ex) | Isolated worker crashes and `std/try.e` natural rollback |
| 05 | [05_select_and_cond.ex](./demo/threads/05_select_and_cond.ex) | `chan_select()` multiplexing + `mutex_*`/`cond_*` barriers |
| 06 | [06_thread_pool_and_frozen.ex](./demo/threads/06_thread_pool_and_frozen.ex) | `pool_*` worker pools + zero-copy `shared_freeze()` datasets |
| 07 | [07_hybrid_tasks_and_ffi.ex](./demo/threads/07_hybrid_tasks_and_ffi.ex) | Hybrid M:N `task_*`, concurrent `qsort` FFI, and foreign C-thread auto-attach |
| 08 | [08_stress_massive_threads.ex](./demo/threads/08_stress_massive_threads.ex) | Massive thread waves, 16k message storm, and error stress test |
| 09 | [09_win32_gui_threads.ex](./demo/threads/09_win32_gui_threads.ex) | Native Win32 GUI (`user32.dll`, zero external DLLs) with 4 parallel workers |

---

## Building from Source

Prerequisites: bootstrap Euphoria `4.1.0+` on `PATH`, `build-essential`, `ccache`, `zip`, `wget` (plus `mingw-w64` for Windows cross-compilation).

```bash
# Build native linux-x64 binaries and runtime libraries
make linux

# Cross-compile windows-x64 binaries and runtime library
make windows

# Run concurrency & safety suites
make test-threads

# Run ThreadSanitizer & AddressSanitizer suites (Linux)
make test-tsan
make test-asan

# Clean generated build outputs
make clean
```

Pass `JOBS=<n>` to adjust parallelism (defaults to `JOBS=2` for low-memory environments such as WSL2).

---

## Documentation & Community

- **Threading Guide (English):** [docs/THREADING.md](./docs/THREADING.md)
- **Offline HTML Manual:** [docs/html/](./docs/html/)
- **Contributing:** [CONTRIBUTING.md](./CONTRIBUTING.md)
- **Changelog:** [CHANGELOG.md](./CHANGELOG.md)
- **Internal Engineering Docs (Portuguese & AI-Structured):** [project_docs/human/README.md](./project_docs/human/README.md) and [project_docs/ai/CONTEXT.md](./project_docs/ai/CONTEXT.md)

## License

Released under the [Euphoria License](./LICENSE) (BSD-style permissive license).
