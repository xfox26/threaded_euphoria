# Euphoria MT

[![Latest Release](https://img.shields.io/github/v/release/xfox26/EuphoriaMT?include_prereleases&label=release)](https://github.com/xfox26/EuphoriaMT/releases/latest)
[![CI](https://img.shields.io/github/actions/workflow/status/xfox26/EuphoriaMT/ci.yml?branch=master&label=CI%20%2B%20TSan%2FASan)](https://github.com/xfox26/EuphoriaMT/actions/workflows/ci.yml)
[![Platforms](https://img.shields.io/badge/platforms-linux%20%28x64%20x86%20arm64%20arm%29%20%7C%20windows%20%28x64%20x86%29-blue)](https://github.com/xfox26/EuphoriaMT/releases/latest)
[![License](https://img.shields.io/badge/license-Euphoria%20%28BSD--style%29-green)](./LICENSE)

**Euphoria MT** (**1.0.0**) is an independent, modern, natively multithreaded programming language evolved from [OpenEuphoria](https://github.com/OpenEuphoria/euphoria) bringing **true 1:1 OS-level multithreading** (no GIL) across the interpreter (`eui`), the Euphoria-to-C translator (`euc`), the runtime (`eu.a`), and the standard library (`std/thread.e`, `std/try.e`, `std/parallel.e`, `std/process.e`, `std/syncmap.e`) on **Linux** and **Windows**.

- **Website:** [https://euphoriamt.org](https://euphoriamt.org)
- **Documentation:** [https://docs.euphoriamt.org](https://docs.euphoriamt.org)
- **Archive:** [https://archive.euphoriamt.org](https://archive.euphoriamt.org)
- **Compatibility Policy:** Legacy Euphoria code is **not** guaranteed to run unmodified — Euphoria MT aims for minimal migration friction while prioritizing features, performance, security, and usability. Conditional compilation uses `EUMT`, `EUMT_1`, `EUMT_1_0`, and `EUMT_1_0_0` (replacing `EU4_2`).

---

## Download & Zero-Config Installation

Grab the latest prebuilt archive from **[GitHub Releases](https://github.com/xfox26/EuphoriaMT/releases/latest)** (or via [euphoriamt.org](https://euphoriamt.org)):

- **Extract and run — zero configuration required.** Both `eui` and `euc` automatically discover `<eu_root>/include` and `<eu_root>/lib/` relative to the executable path (`/proc/self/exe` on Linux, `GetModuleFileName` on Windows) — no `EUDIR`, no `LD_LIBRARY_PATH`, and no mandatory setup script.
- *(Optional)* `makecfg.sh` (Linux) and `makecfg.bat` (Windows) are still included if you want to generate an explicit `bin/eu.cfg` for a fixed installation directory or custom cross-compile target.
- Add `bin/` to your `PATH` and run `eui -v` to confirm (`Euphoria MT Interpreter v1.0.0 ...`).

### Installing the C Compiler (Required for `euc`)

The interpreter (`eui`) runs out of the box, while the Euphoria-to-C translator (`euc`) requires a **GCC / MinGW-w64** C compiler on your `PATH`.

> **Default compiler & legacy platforms:** **Open Watcom**, **DOS**, and **Windows 95/98/ME** are **no longer supported** in Euphoria MT. The default compiler toolchain is **GCC** on Linux and **MinGW-w64 (GCC)** on Windows.

#### Windows (`windows-x64` / `windows-x86`)

Euphoria MT uses native Win32 threads (`_beginthreadex`, `SRWLOCK`, `CONDITION_VARIABLE`), so you do **not** need `winpthreads`, `make`, or MSVC (`cl.exe`).

For full compatibility with the prebuilt `eu.a` runtime library, install **MinGW-w64 GCC 14** targeting **`msvcrt`** (not `ucrt`) with the **`win32`** thread model:

- **Option 1 — WinLibs (standalone, recommended):**
  1. Download a **MinGW-w64 + GCC (MSVCRT)** build from [winlibs.com](https://winlibs.com/) (prefer **GCC 14.x**).
  2. Extract it to a path **without spaces**, e.g. `C:\mingw64` (64-bit) or `C:\mingw32` (32-bit).
- **Option 2 — MSYS2:**
  1. Install [MSYS2](https://www.msys2.org/).
  2. In the MSYS2 shell, run:
     ```bash
     # For windows-x64
     pacman -S --needed mingw-w64-x86_64-gcc

     # Optional: for windows-x86 (32-bit)
     pacman -S --needed mingw-w64-i686-gcc
     ```
     The compiler binaries live in `C:\msys64\mingw64\bin` (or `C:\msys64\mingw32\bin`).

Add the compiler `bin\` folder (and `<eu_root>\bin`) to your Windows `PATH`, open a **new** Command Prompt or PowerShell, and verify:

```bat
gcc --version
euc.exe -v
euc.exe -batch -con hello.ex
```

> **Tips:**
> - Always pass **`-batch`** when running `eui.exe` / `euc.exe` in scripts or CI so Windows Euphoria does not pause waiting for a keypress.
> - If you translate both 64-bit and 32-bit targets on the same machine, keep one compiler on `PATH` and pass `-gcc <path>\gcc.exe` (or `-cc-prefix`) to `euc.exe` for the other architecture.

#### Linux (`linux-x64` / `linux-x86` / `linux-arm64` / `linux-arm`)

Install GCC (POSIX `pthreads` is included in the system C library):

| Distribution | Command |
| :--- | :--- |
| Debian / Ubuntu | `sudo apt-get update && sudo apt-get install -y gcc libc6-dev` |
| Fedora / RHEL | `sudo dnf install -y gcc` |
| Arch Linux | `sudo pacman -S --needed gcc` |

Verify with `gcc --version` and `euc -v`.

### Pure vs. Bundle Flavors

| Flavor | Contents | Best For |
| :--- | :--- | :--- |
| **Pure** (`euphoriamt-<version>-<platform>`) | Language runtime (`eui`, `euc`, `eub`, `eu.a`, tools), `std/` library, docs, demos | Minimal installs and standalone CLI tools |
| **Bundle** (`euphoriamt-bundle-<version>-<platform>`) | **Pure** + **9 official ecosystem extensions** pre-installed in `include/ext/` and `lib/` (see table below) | Batteries-included apps (JSON, SQLite, Audio, HTTP/TLS, MQTT, GUI, Web/mDNS, Image, Crypto) |

> **Mix & match:** Pure users can install any individual extension later simply by extracting its release archive over the same `<eu_root>/` directory. `open_dll()` automatically resolves libraries inside `<eu_root>/lib/`.

### Official Bundle Extensions

All extensions below are pre-installed in the **Bundle** flavor, compiled for all 6 canonical targets (`linux-x64/x86/arm64/arm`, `windows-x64/x86`), and pinned in [bundle.json](./bundle.json):

| Extension | Version | Description | Repository |
| :--- | :---: | :--- | :--- |
| **`eu-json`** | `v0.1.5` | Fast, thread-safe JSON parser and serializer (`include/ext/json/`). | [xfox26/eu-json](https://github.com/xfox26/eu-json) |
| **`eu-sqlite`** | `v0.1.5` | Embedded SQLite3 database bindings with static linking and thread safety (`include/ext/sqlite/`). | [xfox26/eu-sqlite](https://github.com/xfox26/eu-sqlite) |
| **`eu-audio`** | `v0.1.3` | Cross-platform audio playback and capture (miniaudio) (`include/ext/audio/`). | [xfox26/eu-audio](https://github.com/xfox26/eu-audio) |
| **`EULibCurl`** | `v0.1.4` | HTTP/1.1, HTTP/2, and TLS client bindings (`libcurl` + OpenSSL + zlib + `cacert.pem`) (`include/ext/eulibcurl/`). | [xfox26/EULibCurl](https://github.com/xfox26/EULibCurl) |
| **`paho.mqtt.euphoria`** | `v0.1.4` | Synchronous and async MQTT client with TLS support (`paho-mqtt3cs` + OpenSSL) (`include/ext/mqtt/`). | [xfox26/paho.mqtt.euphoria](https://github.com/xfox26/paho.mqtt.euphoria) |
| **`eu-lvgl`** | `v0.2.4` | Modern cross-platform GUI toolkit (LVGL 9.x + SDL3) (`include/ext/lvgl/`). | [xfox26/eu-lvgl](https://github.com/xfox26/eu-lvgl) |
| **`eu-web`** | `v0.2.3` | Euphoria Web Pages (`.eup`) web framework, templating engine, `WEB1` bundler, and standalone mDNS/DNS-SD module (`include/ext/web/`). | [xfox26/eu-web](https://github.com/xfox26/eu-web) |
| **`eu-image`** | `v0.1.1` | Self-contained image processing (`stb` + `libwebp`), EXIF reader, and HDR tone mapping (`include/ext/image/`). | [xfox26/eu-image](https://github.com/xfox26/eu-image) |
| **`eu-crypto`** | `v0.1.1` | Modern cryptography (`libsodium`): CSPRNG, Argon2id, SHA-256/512, BLAKE2b, HMAC, XChaCha20-Poly1305 AEAD, and Ed25519 (`include/ext/crypto/`). | [xfox26/eu-crypto](https://github.com/xfox26/eu-crypto) |

---

## OpenEuphoria 4.2.0 vs. Euphoria MT 1.0.0

| Feature | OpenEuphoria 4.2.0 | Euphoria MT 1.0.0 |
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
Benchmarked side-by-side against **OpenEuphoria 4.2.0 (vanilla)** (`0b9e2ea2` — upstream `fdac8fd9` + minimal GCC 14 build fixes) using the same toolchain (**GCC 14.2.0** / **MinGW-w64 14-win32**) on an **Intel Core i7-10510U (4C/8T, WSL2)** with `benchmarks/run_bench.sh --default --abba --cooldown 1` (`audit_perf_symbols.sh` **32/32 PASS**):

### Single-Thread Performance (`ST-01`..`ST-09`)

| Platform | Mode | Probes Faster | Mean Delta | Median Delta | Geomean Speedup |
| :--- | :---: | :---: | :---: | :---: | :---: |
| `linux-x64` | `eui` | **30 / 31** | `-25.4%` | `-20.6%` | **1.38x** |
| `linux-x64` | `euc` | **28 / 30** | `-35.1%` | `-24.0%` | **1.92x** |
| `windows-x64` | `eui` | **31 / 31** | `-22.1%` | `-19.3%` | **1.31x** |
| `windows-x64` | `euc` | **30 / 31** | `-35.3%` | `-21.1%` | **1.92x** |
| `windows-x86` | `eui` | **31 / 31** | `-28.6%` | `-20.6%` | **1.45x** |
| `windows-x86` | `euc` | **29 / 31** | `-35.2%` | `-20.4%` | **1.90x** |

#### Selected Single-Thread Highlights (`euc`)

| Probe | `linux-x64` | `windows-x64` | `windows-x86` |
| :--- | :---: | :---: | :---: |
| `tight_int_loop_dispatch` | **11.09x** (33.7 → 3.0 ms) | **14.65x** (38.0 → 2.6 ms) | **12.33x** (30.9 → 2.5 ms) |
| `seq_inplace_mutate_256` | **11.11x** (29.6 → 2.7 ms) | **12.30x** (32.7 → 2.7 ms) | **10.36x** (28.8 → 2.8 ms) |
| `int_arith_branch_chain` | **6.95x** (49.3 → 7.1 ms) | **7.57x** (57.4 → 7.6 ms) | **7.09x** (51.1 → 7.2 ms) |
| `multi_global_rw_hotloop` | **6.02x** (44.6 → 7.4 ms) | **6.72x** (61.7 → 9.2 ms) | **4.74x** (44.9 → 9.5 ms) |
| `int_floor_div_and_bits` | **6.17x** (19.6 → 3.2 ms) | **5.61x** (21.7 → 3.9 ms) | **6.35x**\* (20.4 → 3.2 ms) |
| `sieve8k_cow_find` | **4.47x** (219.6 → 49.1 ms) | **4.83x** (247.4 → 51.2 ms) | **6.46x** (267.6 → 41.4 ms) |
| `find_from_int_scan` | **2.63x** (171.6 → 65.2 ms) | — | **2.52x** (174.4 → 69.3 ms) |

*\*Correctness bonus: upstream `oe4.2.0-vanilla` hung (120s timeout) on `linux-x64 euc` `05_st_cooperative_tasks.ex` (fixed via POSIX `<ucontext.h>` fibers) and produced a wrong checksum on `windows-x86 euc` `int_floor_div_and_bits` (`539049` vs. `47485`, which Euphoria MT passes on all 6/6 platform/mode pairs).*

### Multi-Core Scaling (`PAR-01`, 8 threads vs. 1 thread on 4C/8T)

| Workload (Dynamic Pool) | `linux-x64 euc` | `linux-x64 eui` | `windows-x64 euc` | `windows-x64 eui` |
| :--- | :---: | :---: | :---: | :---: |
| `primes_dynamic_pool` | **4.65x** (92.6 → 19.9 ms) | **4.23x** (153.5 → 36.3 ms) | **4.47x** (89.8 → 20.1 ms) | **4.25x** (151.5 → 35.6 ms) |
| `mandelbrot_dynamic_pool` | **3.79x** (258.4 → 68.2 ms) | **3.86x** (386.6 → 100.1 ms) | **3.72x** (262.4 → 70.5 ms) | **3.59x** (396.6 → 110.4 ms) |
| `matmul_frozen_pool` (`shared_freeze`) | **3.27x** (79.4 → 24.3 ms) | **3.32x** (108.5 → 32.7 ms) | **2.90x** (93.3 → 32.2 ms) | **3.50x** (105.2 → 30.0 ms) |

### Runtime Primitives Highlights (`RT-01`..`RT-05`)

- **Worker pool vs. raw thread waves:** `windows-x64 euc` **172.9k jobs/s** (2.31 ms vs 65.17 ms), `linux-x64 euc` **21.5k jobs/s** (18.56 ms vs 82.45 ms)
- **Channel throughput (`chan_spsc_buf_64`):** up to **2.39M msgs/s** (`windows-x64 euc`) / **1.22M msgs/s** (`linux-x64 euc`)
- **Zero-copy `shared_freeze()` reads (`frozen_at_20k_1T`):** **15.45M reads/s** (`linux-x64 euc`) / **14.28M reads/s** (`windows-x64 euc`) vs. ~9.7k–11.3k reads/s with cloned `shared_get`
- **Hybrid M:N (8 OS threads × 8 tasks vs. 1 OS × 64 tasks):** **3.6x** (`linux-x64 euc`) / **3.5x** (`windows-x64 euc`)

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

Prerequisites: bootstrap Euphoria `4.1.0+` on `PATH`, GCC (`gcc` / `build-essential`), `make`, `ccache`, `zip`, `wget` (plus `mingw-w64` for Windows cross-compilation — see `project_docs/human/BUILD_GUIDE.md` for full Debian/WSL2 setup and pinned GCC 14 policy). Open Watcom, DOS, and Win95 are not supported.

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

### Refreshing Bundle Assets Without a Full Release

When an extension in [bundle.json](./bundle.json) publishes a new tag, you do **not** need to cut a full `EuphoriaMT` release or recompile `eui`/`euc`:

1. Update the extension's `"tag"` in [bundle.json](./bundle.json) and push to `master`.
2. Run the manual workflow **Refresh Bundle Assets** ([.github/workflows/refresh-bundle.yml](./.github/workflows/refresh-bundle.yml)):
   ```bash
   gh workflow run refresh-bundle.yml
   # or target a specific release tag:
   gh workflow run refresh-bundle.yml -f release_tag=v1.0.0
   ```
It reuses the existing pure archives from the release, overlays the enabled packages from `bundle.json`, regenerates unified HTML docs via `tools/build_bundle_docs.py`, recomputes `SHA256SUMS.txt`, and uploads only the refreshed `euphoriamt-bundle-*` and `SHA256SUMS.txt` assets (`--clobber`).

---

## Documentation & Community

- **Official Website:** [https://euphoriamt.org](https://euphoriamt.org)
- **Online Manual:** [https://docs.euphoriamt.org](https://docs.euphoriamt.org)
- **Community Archive:** [https://archive.euphoriamt.org](https://archive.euphoriamt.org)
- **Threading Guide (English):** [docs/guides/threading.md](./docs/guides/threading.md)
- **Migration from OpenEuphoria 4.x:** [docs/guides/migration_from_oe4.md](./docs/guides/migration_from_oe4.md)
- **Language Server (`eumt-lsp`):** [docs/tools/eumt_lsp.md](./docs/tools/eumt_lsp.md)
- **Documentation Generator:** [docs/tools/docs_generator.md](./docs/tools/docs_generator.md)
- **Contributing:** [CONTRIBUTING.md](./CONTRIBUTING.md)
- **Changelog:** [CHANGELOG.md](./CHANGELOG.md)
- **Internal Engineering Docs (Portuguese & AI-Structured):** [project_docs/human/README.md](./project_docs/human/README.md) and [project_docs/ai/CONTEXT.md](./project_docs/ai/CONTEXT.md)

## License

Released under the [Euphoria License](./LICENSE) (BSD-style permissive license).
