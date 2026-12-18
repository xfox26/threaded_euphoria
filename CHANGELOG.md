# Changelog

All notable changes to **Threaded Euphoria** are documented in this file.
For detailed engineering notes in Portuguese, see [project_docs/human/CHANGELOG.md](./project_docs/human/CHANGELOG.md).

## [Unreleased]

### Added
- Community threading reference guide in English (`docs/THREADING.md`).
- Zero-config portable startup: automatic `<eu_root>/include` fallback in `source/pathopen.e` and thread-safe `<eu_root>/lib/` resolution in `OpenDll()` (`source/be_machine.c`, without `SetDllDirectoryW`).
- Root convenience `Makefile` (`linux`, `windows`, `test-threads`, `test-tsan`, `test-asan`, `bench`, `release`, `clean`).
- `bundle.json` manifest defining the 6 official ecosystem extensions (`linux-arm` naming).
- Multi-platform CI workflow (`.github/workflows/ci.yml`) with mandatory TSan/ASan jobs and `assemble-bundle` release stage in `.github/workflows/euphoria.yml`.
- Issue templates (`.github/ISSUE_TEMPLATE/`), `CONTRIBUTING.md`, and this `CHANGELOG.md`.

### Changed
- Moved `demo/thread-bench/` to `benchmarks/`.
- Overhauled root `README.md` with badges, Pure vs. Bundle table, OpenEuphoria 4.2.0 comparison, benchmark summary, and root `Makefile` instructions.
- Fixed `ST-08 multi_global_rw_hotloop` `euc` regression via `_0g_fn` hoist on Windows and `-fno-tree-slp-vectorize` (`b50a0e48`).

### Fixed
- Resolved `INS-039` upstream refcount leaks in `inline.e`, `compile.e`, `be_execute.c`, and related `c_decl.e` bugs (`c90e9fd0`).

### Removed
- Legacy Mercurial files (`.hgeol`, `.hgignore`, `source/.hgeol`), `file_id.diz`, OpenWatcom files (`source/Makefile.wat`, `euphoria-ow.iss`, `setenv-ow.bat`), and obsolete `packaging/` directories (portable `.tar.gz`/`.zip` archives only).

## [v4.2.0-threaded.3] - 2026-12-18
- Automated tag-based CI/CD GitHub Releases across all 6 target platforms (`linux-x64`, `linux-x86`, `linux-arm64`, `linux-arm`, `windows-x64`, `windows-x86`) with `SHA256SUMS.txt`.
- Standalone `benchmarks/` suite (`thread-bench`) and GitHub Actions Node 24 upgrade.

## [v4.2.0-threaded.2] - 2026-12-17
- Performance optimization Steps 1–5: restored `TYPE_INTEGER` optimizations, consolidated `eu_rt_tls_t` + Win32 TEB inline TLS slot, `-O2 -DNDEBUG` computed-goto dispatch, consolidated `_0eu_globals_t`, and FFI/callback/task hotpath optimizations (`0` `__emutls_get_address` calls on Windows).

## [v4.2.0-threaded.1] - 2026-12-14
- First multi-arch release of native 1:1 OS multithreading (`std/thread.e`, `std/try.e`, channels, `chan_select()`, `shared_freeze()`, `pool_*`, hybrid `task_*`, foreign C-thread callback auto-attach) and 9 progressive demos.
