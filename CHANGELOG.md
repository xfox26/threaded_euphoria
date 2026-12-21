# Changelog

All notable changes to **Threaded Euphoria** are documented in this file.
For detailed engineering notes in Portuguese, see [project_docs/human/CHANGELOG.md](./project_docs/human/CHANGELOG.md).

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
