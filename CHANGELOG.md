# Changelog

All notable changes to **Euphoria MT** (formerly Threaded Euphoria) are documented in this file.
For detailed engineering notes in Portuguese, see [project_docs/human/CHANGELOG.md](./project_docs/human/CHANGELOG.md).

## [v1.0.0] - 2027-01-01

### Breaking Changes & Rebranding
- **Renamed project to Euphoria MT 1.0.0:** repository `xfox26/EuphoriaMT`, official site `https://euphoriamt.org`, documentation `https://docs.euphoriamt.org`, and archive `https://archive.euphoriamt.org`.
- **Release package naming:** `euphoriamt-1.0.0-<platform>-<sha>.{tar.gz,zip}` (Pure) and `euphoriamt-bundle-1.0.0-<platform>-<sha>.{tar.gz,zip}` (Bundle).
- **Version numbering reset to SemVer `1.0.0`:** `version.h` (`MAJ_VER=1`, `MIN_VER=0`, `PAT_VER=0`), `source/version_info.rc`, `mkver.c` (`git describe --match 'v<MAJ>.<MIN>.*'`), and `configure` (removed legacy `MIN_VER=0` guards).
- **Conditional compilation (`ifdef`) migration:** replaced `EU4_2` with `EUMT`, `EUMT_1`, `EUMT_1_0`, and `EUMT_1_0_0` across `source/`, `include/`, and `tests/`. Legacy Euphoria code is not guaranteed to run unmodified.
- **Binaries & tooling identity:** updated `-v` / `--version` banners across `eui`, `euiw`, `euc`, `eub`, `eubw`, `eubind`, `eushroud`, `eudis`, `eutest`, `eucoverage`, `eudist`, Windows `.rc` resources, runtime error/warning prefixes, `thread_dump()` header, and added `"product": "Euphoria MT"` to `eui --dump-builtins`.

### Documentation
- **Euphoria MT Docs Theme (`docs/style.css`, `docs/offline-template.html`, `tools/build_bundle_docs.py`):** aligned visual identity with `euphoriamt.org` (Ecosystem Bar, Brand Ribbon, inline SVG mascot, `Inter` / `JetBrains Mono`) with **Light (default)** / **Dark** toggle persisted in `localStorage`, dark-mode Creole syntax highlight remapping, and `Extensions` nav injection across all Bundle HTML pages.
- **Manual updates:** added `docs/release/1.0.0.txt`, added `std/parallel.e`, `std/process.e`, and `std/fenv.e` to `docs/manual.af`, cleaned residual git conflict markers in `docs/refman_2.txt`, and modernized links/requirements across `docs/`.

### Included Since `v4.2.0-threaded.10`
- Pre-rebrand consolidation release `v4.2.0-threaded.12`: CLI/JSON diagnostics (`--json`, `--no-exerr`, `--dump-builtins`), relative `eu.cfg` paths, `std/io.e:set_binary_mode()`, Windows `stderr`/UNC fixes, `include/euphoria/*` modernization + `be_debug.c` worker `SIGSEGV` fix, `std/net/*` dual-stack `M_SOCK_GETADDRINFO`, ARM64 `binary128` (`F16B`), `M_PARSE_SCINOT`, `M_FENV`, and `std/syncmap.e`.

## [v4.2.0-threaded.10] - 2026-12-26

### Added
- **Modern `include/std/net/socket.e` (`946f8064`, `INS-068`):** new thread-safe IPv4 socket module (`namespace socket`) with multicast constants/helpers, `local_address()` (`getsockname`), `OK`-returning `set_option()`, host-byte-order `receive_from()`, backend opcodes `M_SOCK_GETSOCKNAME` (`348`), `M_SOCK_MULTICAST_GROUP` (`349`), `M_SOCK_RECVFROM_HBO` (`350`), and `tests/t_net_socket.e`. Legacy `include/std/socket.e` (`namespace sockets`) remains intact and is marked `@deprecated@`.
- **Surgical Bundle Refresh Workflow (`e268e9cf`):** added `.github/workflows/refresh-bundle.yml` to refresh Bundle extension archives on an existing release without creating a new `threaded_euphoria` tag.

### Fixed
- **`RISK-064` (`9d761a6c`, `INS-069`):** eliminated heap-allocated `sockaddr_in` pointers and `delete_routine` from `std/net/socket.e` handles (now `{ fd, 0 }`) via stack-local opcodes `M_SOCK_SOCKET_NOSTRUCT` (`351`), `M_SOCK_CONNECT_STACK` (`352`), and `M_SOCK_BIND_STACK` (`353`) — preventing cross-thread UAF/race risks and fixing the legacy `INADDR_NONE` buffer leak in `connect`.

### Bundle Extensions (`glibc <= 2.34` on all 24 Linux `.so`)
Updated Bundle extensions (`e583d198`, `e268e9cf`):
- **`eu-sqlite`:** `v0.1.3` → **`v0.1.4`** (`debian:bookworm`, `GLIBC_2.34`)
- **`EULibCurl`:** `v0.1.2` → **`v0.1.3`** (`debian:bookworm`, `GLIBC_2.34`)
- **`paho.mqtt.euphoria`:** `v0.1.2` → **`v0.1.3`** (`debian:bookworm`, `GLIBC_2.34`)
- **`eu-lvgl`:** `v0.2.2` → **`v0.2.3`** (`debian:bookworm`, `GLIBC_2.34`)
- **`eu-esp`:** `v0.1.0` → **`v0.1.1`** *(will be refreshed to `v0.1.2` with `mdns.e` right after `v4.2.0-threaded.10` publishes)*
- Kept `eu-json v0.1.3` (`GLIBC <= 2.17`) and `eu-audio v0.1.2` (`GLIBC <= 2.34`).

### Documentation
- **GCC / MinGW-w64 Setup Guide (`2af98bae`):** added per-platform installation instructions for `euc` across `README.md`, `docs/installing.txt`, `docs/THREADING.md`, and `project_docs/human/BUILD_GUIDE.md`; explicitly noted Open Watcom, DOS, and Windows 95/98/ME are no longer supported.

## [v4.2.0-threaded.9] - 2026-12-26

### Bundle Extensions (Now 7 Official Extensions!)
- **Added `eu-esp` (`v0.1.0`):** pure-Euphoria multi-thread HTTP/1.1 server & classic-ASP-style `.esp` dynamic page engine (`include/ext/esp/`, `tools/esp_build.ex`, `docs/ext/esp/{README,API,ARCHITECTURE}.md`, `demo/ext/esp/`).

### Fixed
- **`BUG-014` (`6fb90b17`):** fixed `HasDelete` overwrite regression in `source/compile.e` (`unary_div`, `unary_optimize`, `opRHS_SUBS`, `opPLUS1`) that caused `filesys:move_file(src, dest, 1)` to segfault in `euc`.
- **`BUG-015` (`6fb90b17`):** fixed `signal 11` on worker thread teardown / `thread_join()` in `eui` (`source/be_execute.c`, `source/be_runtime.c`) and hardened reverse 2-phase TLS cleanup in `euc` (`source/be_thread.c`).
- **`BUG-016` / `RISK-063` (`3cf55c84`):** fixed upstream LLP64 64-bit pointer truncation (`unsigned long` → `uintptr_t`) in `source/be_machine.c:get_pos_int()`, fixing `allocate_string(s, 1)` (`delete_routine`) crashes on Windows x64 `eui.exe` and `euc.exe`.

### Documentation & CI
- **Synced `tools/build_bundle_docs.py` (`75367816`):** added optional `ARCHITECTURE.md` → `architecture.html` rendering, `Architecture` column in `docs/ext/{INDEX.md,index.html}`, and conditional `ext_nav` links.
- **Bundle `LICENSE` protection (`.github/workflows/euphoria.yml`):** `assemble-bundle` now removes any extension-root `LICENSE` file before copying into the Bundle root (extension licenses are merged via `THIRD_PARTY_NOTICES.txt`).

## [v4.2.0-threaded.8] - 2026-12-25

### Bundle Extensions (Now 6 Official Extensions!)
Updated all 6 enabled official Bundle extensions in `bundle.json` to their latest published releases — including the first official release of **`eu-lvgl`** (LVGL 9.6.1 + slim SDL3 3.4.22, built-in OS-inspired themes, live resize, `code_editor`, TinyTTF OS Unicode/CJK, UTF-8 textarea input & focus fixes):
- **`eu-json`:** `v0.1.2` → **`v0.1.3`** (idiomatic return-value discard cleanup)
- **`eu-sqlite`:** `v0.1.2` → **`v0.1.3`** (idiomatic return-value discard cleanup)
- **`eu-audio`:** `v0.1.1` → **`v0.1.2`** (direct `thread_join()` cleanup)
- **`EULibCurl`:** `v0.1.1` → **`v0.1.2`** (idiomatic return-value discard cleanup)
- **`paho.mqtt.euphoria`:** `v0.1.1` → **`v0.1.2`** (idiomatic return-value discard cleanup)
- **`eu-lvgl`:** *(new in Bundle)* → **`v0.2.2`**

### Performance
- **Backend & VM Optimizations (`INS-059`..`INS-064`):**
  - **Exact integer `opFLOOR_DIV()` (`source/compile.e`):** replaced slow 80-bit x87 `EUFLOOR` with overflow-free integer division (`int_floor_div_and_bits` `euc`: Linux `16.3 → 2.9 ms`, **5.62× faster**).
  - **4×-unrolled `find_from()` fast path (`source/be_runtime.c`):** extracted `EU_NOINLINE_COLD find_from_int_slow()` and added 32-byte alignment + 4× unroll (`find_from_int_scan` `euc`: **1.92×–2.01× faster**, `eui`: **1.34×–1.36× faster**).
  - **`euc` loop codegen (`source/buildsys.e`, `source/compile.e`):** added `-funswitch-loops` and safe COW `UNIQUE(seq)` hoisting (`scan_for_hoist_unique()`) for simple integer-indexed loops (`sieve8k_cow_find` `euc`: **1.49×–2.11× faster**).
  - **Amortized `Concat()` growth (`source/be_runtime.c`):** in-place `EXTRA_EXPAND` + `ERealloc` + `postfill` (`string_concat_append_120x`: **−13.6% to −25.8% vs `t.7`** across all 6 modes).
  - **Reduced Windows TEB TLS loads (`source/be_alloc.c`, `source/be_runtime.c`):** `eu_alloc_thread_init()` marked `noinline, cold` (`EFree` `2 → 1` load); cached `rhs_slice_target` + 4×-unrolled copy in `RHS_Slice()` (`5 → 1` load).
  - **Interpreter call/return speedups (`source/be_tls.h`, `source/be_execute.c`):** per-thread `f_pb_free[17]` `private_block` freelist, `resident_task != EU_CURRENT_TASK` guard, and Level 1 inline LIFO recursive return fast path (`recursion_tak_18_12_6` `eui`: Linux `51.8 → 45.0–47.2 ms`, Win64 `55.4 → 47.5–52.1 ms`).

### Added
- **Git Tag in Tool Banners (`371d0aaa`):** all CLI tools (`eui`, `euc`, `eubind`, `eushroud`, `eudis`, `eub`, `eutest`, `eudist`, `eucoverage`) and Windows `.rc` resources now report the release git tag via `mkver.c` `SCM_TAG` → `eu_info()[9]` → `info:version_tag()`.

### Cleanup & Reorganization
- Unified `/home/doug/thread-bench` into `benchmarks/` (with `ST-09` `sieve8k_cow_find`, `--abba`/`--cooldown`, `stddev_s` CSV columns, and `audit_perf_symbols.sh` **32/32 PASS**).
- Removed legacy DOS/Win3.1/Watcom C code (`#ifdef __WATCOMC__`/`EWATCOM`/`EOW`), `.vscode/`, `.devcontainer/`, `tutorial/`, `bin/` (relocated active tools to `tools/` and `source/eucoverage.ex`), and remaining `.hgeol` files (`53976c2b`, `4ce6a747`).

## [v4.2.0-threaded.7] - 2026-12-21

### Bundle Extensions
Updated all 5 enabled official Bundle extensions in `bundle.json` to their latest published releases (enriched 3-layer documentation, fixed GFM/HTML `#anchor` links, deduplicated constants, and native Win32 TLS in `eu-sqlite`):
- **`eu-json`:** `v0.1.1` → **`v0.1.2`**
- **`eu-sqlite`:** `v0.1.1` → **`v0.1.2`**
- **`eu-audio`:** `v0.1.0` → **`v0.1.1`**
- **`EULibCurl`:** `v0.1.0` → **`v0.1.1`**
- **`paho.mqtt.euphoria`:** `v0.1.0` → **`v0.1.1`**

### Documentation & Tooling
- **Synced `tools/build_bundle_docs.py` with `eu-ecosystem` (`70e2843e`):**
  - Aligned `slugify()` with GitHub Flavored Markdown / `gen_ext_docs.py` so `## Modules` anchor links work properly in the offline Bundle HTML manual.
  - Preserved `#anchor` fragments when rewriting `.md` links to `.html` (e.g., `./API.md#anchor` → `./api.html#anchor`).
- Added `__pycache__/` to `.gitignore`.

### CI / Release
- Included `5aef3748` (`fix(ci): checkout repository before downloading artifacts in release job`) on the release tag so the `release` job extracts `CHANGELOG.md` notes cleanly.

## [v4.2.0-threaded.6] - 2026-12-21

### Performance
- **Recovered `t.3 → t.5` call/loop overhead with zero bug regressions (`INS-057`):**
  - Removed the unconditional `sub->u.subp.temps` linked-list walk from `be_execute.c:return_p`; added `emit_deref_temp()` in `source/emit.e` and `for_save_syms_stack` in `source/parser.e` so only early `return`s inside `for` loops with active temps emit cleanup (**0 extra instructions** on normal returns).
  - Guarded `create_temp(targetsym, NEW_REFERENCE)` in `source/compile.e:opASSIGN()` so pure `TYPE_INTEGER` non-destructor `for` limits/steps no longer emit redundant `DeRef(_limit); _limit = NOVALUE;` after loops.
  - Preserved `b50a0e48` (`_0g_fn` hoist + `-fno-tree-slp-vectorize`) and all bug fixes (`BUG-006`–`BUG-012`).

### Build / CI
- **Pinned official release toolchain to GCC 14 / MinGW-w64 14-win32 (`debian:trixie`)** with `^14` version assertions in `.github/workflows/euphoria.yml`, eliminating the silent `ubuntu-24.04` GCC 13 codegen regression measured in `v4.2.0-threaded.5` (`INS-057`).

### Verified Performance (`v4.2.0-threaded.6.test` vs `v4.2.0-threaded.3` — ABBA, thermal-throttle corrected)
Controlled `ABBA` re-measurement (`t.3 → t.6.test → t.6.test → t.3`, Intel i7-10510U, GCC 14.2 / MinGW-w64 14-win32, `audit_perf_symbols.sh` **30/30 PASS**, `0` checksum mismatches) confirmed `v4.2.0-threaded.6` matches or beats `v4.2.0-threaded.3` (`INS-058`):

| Case | Platform / Mode | `t.3` | `t.6.test` | Delta |
|---|---|---:|---:|---:|
| `shared_get_20k_1T` | `linux-x64 euc` | `36.6 ms` | **`30.5 ms`** | **-16.7%** |
| `shared_get_20k_1T` | `windows-x64 euc` | `42.7 ms` | **`39.3 ms`** | **-8.0%** |
| `shared_get_20k_1T` | `windows-x64 eui` | `28.8 ms` | **`28.5 ms`** | **-1.0%** |
| `shared_add_1T` | `linux-x64 euc` | `4.5 ms` | **`3.9 ms`** | **-13.3%** |
| `frozen_at_20k_1T` | `linux-x64 euc` | `28.7 ms` | **`23.8 ms`** | **-17.1%** |
| `cond_var_pingpong` | `windows-x64 eui` | `53.3 ms` | **`46.3 ms`** | **-13.1%** |
| `yield_storm_8T` | `linux-x64 eui` | `19.9 ms` | **`17.2 ms`** | **-13.6%** |
| `yield_storm_8T` | `windows-x86 eui` | `12.4 / 11.8 ms` | **`11.7 / 11.0 ms`** | **~-6%** |
| `io_mixed_pool_8T` | `windows-x86 eui` | `163.4 / 152.4 ms` | **`136.5 / 143.5 ms`** | **~-11%** |
| `mandelbrot_static_split` | `windows-x86 eui` | `122.5 / 128.1 ms` | **`124.4 / 111.7 ms`** | **~-6%** |
| `file_io_hash_pool` | `windows-x86 euc` | `76.5 / 63.8 ms` | **`67.0 / 66.5 ms`** | **0% (parity)** |
| `file_io_hash_chan_select` | `windows-x86 euc` | `97.0 / 86.1 ms` | **`87.3 / 87.6 ms`** | **0% (parity)** |
| `tight_int_loop_dispatch` | `windows-x86 eui` | `27.0 / 26.0 ms` | **`26.8 / 26.5 ms`** | **<0.5% (parity)** |
| `tight_int_loop_dispatch` | `linux-x64 euc` | `3.1 ms` | **`2.7 ms`** | **-12.9%** |
| `empty_call_frame_overhead` | `linux-x64 euc` | `2.2 ms` | **`2.0 ms`** | **-9.1%** |
| `multi_global_rw_hotloop` | `linux-x64 euc` | `15.8 ms` | **`7.3 ms`** | **-53.8%** |
| `multi_global_rw_hotloop` | `windows-x64 euc` | `27.1 ms` | **`8.5 ms`** | **-68.6%** |
| `multi_global_rw_hotloop` | `windows-x86 euc` | `24.3 ms` | **`10.4 ms`** | **-57.2%** |
| `recursion_tak_18_12_6` | `linux-x64 eui` | `50.3 ms` | **`48.0 ms`** | **-4.6%** |
| `recursion_tak_18_12_6` | `windows-x86 eui` | `54.4 ms` | **`54.6 ms`** | **parity** *(was `76.7 ms` in `t.5`)* |
| `std_map_put_get_remove` | `linux-x64 eui` | `21.1 ms` | **`20.7 ms`** | **-1.9%** |
| `std_map_put_get_remove` | `windows-x64 eui` | `26.4 ms` | **`26.4 ms`** | **parity** *(was `30.0 ms` in `t.5`)* |
| `std_sort_records` | `linux-x64 eui` | `24.8 ms` | **`24.4 ms`** | **-1.6%** |
| `pcre_regex_find_captures` | `windows-x86 eui` | `89.0 ms` | **`86.7 ms`** | **-2.6%** |
| `empty_call_frame_overhead` | `linux-x64 eui` | `33.0 / 34.3 ms` | **`33.6 / 34.2 ms`** | **0% (parity)** |
| `double_alloc_free_churn` | `linux-x64 eui` | `122.9 / 126.6 ms` | **`125.6 / 125.8 ms`** | **0% (parity)** |
| `seq_loop_local_privates` | `linux-x64 eui` | `51.7 ms` | **`52.2 ms`** | **+1.0% (noise)** |

> **Note:** The only isolated microarchitectural delta is `linux-x64 eui tight_int_loop_dispatch` (`28.0 / 28.7 ms → 31.4 / 31.5 ms`, `+10.8%`), caused by a Comet Lake 32B DSB/JCC boundary shift after the shorter `L_MULTIPLY` fix (`BUG-006`). The exact same `be_execute.c` in `eub` runs in **`26.5 ms`** (faster than `t.3 eui`).

### Verification
- Linux `eutest` (`t_int_opt_safety`, `t_937`, `t_autoclose`, `t_threads`, `t_loop`, `t_flow`, `t_tasks`, `t_multiassign`): **16/16 (100%)**
- `make test-threads`: **13/13** | `test-asan`: **4/4** | `test-tsan`: **4/4**
- Windows x64 & x86: `eui.exe -batch` **6/6** each + cross-translated `t_int_opt_safety.exe` / `t_threads.exe` **2/2** each
- Static perf audit (`audit_perf_symbols.sh`): **PASS=30 FAIL=0 SKIP=0** (`0` `__emutls_get_address`, `windows-x86 do_exec jmp * = 407`)

## [v4.2.0-threaded.5] - 2026-12-21

### Fixed
- `BUG-012` (`INS-056`): bound/shrouded executables (`eubind`/`eushroud` + `eub`) now properly clone runtime-initialized named `M_CONSTANT` values (such as `define_c_func` handles) into worker thread snapshots (`source/il.e`, `source/be_execute.c`), with backwards compatibility for legacy `.il` files. Also ensures Unix `chmod +x` runs even when `-quiet` is passed to `eubind`.

## [v4.2.0-threaded.4] - 2026-12-20

### Added
- **First Official 5-Extension Bundle (`bundle.json`):** `eu-json v0.1.1`, `eu-sqlite v0.1.1`, `eu-audio v0.1.0`, `EULibCurl v0.1.0`, and `paho.mqtt.euphoria v0.1.0` (`eu-lvgl` postponed and disabled).
- Unified offline Bundle HTML documentation generator (`tools/build_bundle_docs.py`), matching the base manual layout and `style.css` under `docs/ext/`.
- Cumulative `THIRD_PARTY_NOTICES.txt` merging per extension in `.github/workflows/euphoria.yml` (`assemble-bundle`).
- Cooperative `cancel_token` (`cancel_create`, `cancel_fire`, `cancel_is_set`, `cancel_chan`, `cancel_wait`, `cancel_destroy`) and `thread_dump()` in `include/std/thread.e`.
- `include/std/parallel.e` (`par_map`, `par_filter`, `par_reduce`, `par_sort`, `par_walk_dir`), `include/std/process.e` (`process_run`), and `include/std/sync/map.e` (16-shard concurrent map).
- Community threading reference guide in English (`docs/THREADING.md`), issue templates (`.github/ISSUE_TEMPLATE/`), `CONTRIBUTING.md`, root `Makefile`, and `.github/workflows/ci.yml` (with TSan/ASan jobs).

### Changed
- **True zero-config portability (`eui`, `euc`, `eubind`, `OpenDll`):**
  - `source/pathopen.e`: `exe_path()` resolves bare executable names via `e_path_find()` + `fs:canonical_path()`, and `GetDefaultArgs()` auto-derives both `-i <eu_root>/include` and `-eudir <eu_root>`.
  - `source/traninit.e`: defaults `compiler_type` on Windows to `COMPILER_GCC` (replacing removed OpenWatcom default).
  - `source/il.e`: `eubind` searches `<eu_dir>/bin/eub` before `/usr/bin/eub` and `/usr/local/bin/eub` on Unix.
  - `source/be_machine.c`: thread-safe `<eu_root>/lib/` resolution in `OpenDll()` (without `SetDllDirectoryW`).
  - `.github/workflows/euphoria.yml`: ships portable path-free `bin/eu.cfg` (no hardcoded `/usr/local/threaded-euphoria` or `C:\threaded-euphoria`).
- Moved `demo/thread-bench/` to `benchmarks/` and overhauled root `README.md`.
- Fixed `ST-08 multi_global_rw_hotloop` `euc` regression via `_0g_fn` hoist on Windows and `-fno-tree-slp-vectorize` (`b50a0e48`).

### Fixed
- `INS-039` / `INS-044`: upstream refcount leaks in `inline.e`, `compile.e`, `be_execute.c`, and related `c_decl.e` fixes (`c90e9fd0`).
- `BUG-006` (`INS-046`): 64-bit integer multiplication overflow in `compile.e` and `be_execute.c`.
- `BUG-007` (`INS-047`): non-inlined `delete_routine()` losing `S_HAS_DELETE` in `c_decl.e:HasDelete()` and `compile.e`.
- `BUG-008` (`INS-048`): `udt_clean_rt()` refcount UAF/leak in `be_runtime.c`.
- `BUG-009` (`INS-049`): `exit_block()` refcount leak for `U_UNUSED` routine parameters in `compile.e`.
- `BUG-010` / `RISK-005` (`INS-048`, `INS-053`): strict C23 (`-std=gnu23`) prototypes/casts across `include/euphoria.h` and `compile.e`.
- `BUG-011` (`INS-051`): empty/wildcard multi-assign (`{} = fn()` / `{?} = fn()`) corrupting following initialized declaration in `eui`/`euc`.
- `INS-050`: parallel `make` race on PCRE targets via `.stamp` file.
- `INS-052`, `INS-053`, `INS-054`: `euc -debug` / `euc -dll` fixes (`uninit_eu()` `<stdlib.h>` / `eu_alloc_thread_cleanup()`, Windows `-dll` export alias, and MinGW-w64 `DllMain` entry point).

### Removed
- Legacy Mercurial files (`.hgeol`, `.hgignore`, `source/.hgeol`), `file_id.diz`, OpenWatcom files (`source/Makefile.wat`, `euphoria-ow.iss`, `setenv-ow.bat`), and obsolete `packaging/` directories (portable `.tar.gz`/`.zip` archives only).

## [v4.2.0-threaded.3] - 2026-12-18
- Automated tag-based CI/CD GitHub Releases across all 6 target platforms (`linux-x64`, `linux-x86`, `linux-arm64`, `linux-arm`, `windows-x64`, `windows-x86`) with `SHA256SUMS.txt`.
- Standalone `benchmarks/` suite (`thread-bench`) and GitHub Actions Node 24 upgrade.

## [v4.2.0-threaded.2] - 2026-12-17
- Performance optimization Steps 1–5: restored `TYPE_INTEGER` optimizations, consolidated `eu_rt_tls_t` + Win32 TEB inline TLS slot, `-O2 -DNDEBUG` computed-goto dispatch, consolidated `_0eu_globals_t`, and FFI/callback/task hotpath optimizations (`0` `__emutls_get_address` calls on Windows).

## [v4.2.0-threaded.1] - 2026-12-14
- First multi-arch release of native 1:1 OS multithreading (`std/thread.e`, `std/try.e`, channels, `chan_select()`, `shared_freeze()`, `pool_*`, hybrid `task_*`, foreign C-thread callback auto-attach) and 9 progressive demos.
