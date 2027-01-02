# Euphoria MT 1.0.0

**Euphoria MT 1.0.0** marks the project's milestone release as an independent,
modern, natively multithreaded programming language descended from
OpenEuphoria.

Official website: <https://euphoriamt.org>
Documentation: <https://docs.euphoriamt.org>
Repository: <https://github.com/xfox26/EuphoriaMT>

## Branding, Versioning & Compatibility Policy

- **New identity & SemVer numbering:** All binaries (`eui`, `euc`, `eub`,
  `eubind`, `eushroud`, `eudis`, `eutest`, `eucoverage`, `eudist`),
  Windows version resources, diagnostics, and release packages now identify as
  **Euphoria MT 1.0.0** (`euphoriamt-1.0.0-<platform>` and
  `euphoriamt-bundle-1.0.0-<platform>`).
- **New `ifdef` symbols:** Replaces `EU4_2` with `EUMT`, `EUMT_1`,
  `EUMT_1_0`, and `EUMT_1_0_0`. Code using `info:version()` now sees
  `version_major() = 1`, `version_minor() = 0`, `version_patch() = 0`,
  and `version_tag() = "v1.0.0"`.
- **Legacy compatibility policy:** Euphoria MT does **not** guarantee
  unmodified execution of legacy Euphoria code. The goal is minimal friction
  for modernization while prioritizing features, performance, security, and
  usability.
- **Modern documentation portal:** Offline HTML docs (and
  <https://docs.euphoriamt.org>) share the **Euphoria MT** visual identity
  with **Light (default)** and **Dark** modes, persistent theme toggle,
  updated standard library modules (including `std/parallel.e`,
  `std/process.e`, `std/fenv.e`, `std/syncmap.e`, `std/net/socket.e`),
  and unified Bundle extension navigation across all pages.

## Core Language & Multithreading Highlights

- **True 1:1 OS Multithreading (`std/thread.e`):** Native parallel execution
  with no GIL across both `eui` and `euc` (POSIX `pthreads` on Linux;
  Win32 `_beginthreadex`, `SRWLOCK`, and `CONDITION_VARIABLE` on Windows).
- **Isolated Per-Thread Heaps & Snapshots:** Every thread owns an isolated
  heap, allocator cache, and snapshot of initialized module globals.
- **Go-Style Channels & Multiplexing:** Buffered/unbuffered `chan_*`,
  `chan_select()` with timeout, direct per-thread mailboxes
  (`thread_send`/`thread_recv`), `mutex_*`, `cond_*`, atomic
  `shared_*` / `shared_add`, zero-copy `shared_freeze()`, reusable
  `pool_*`, and `std/parallel.e` / `std/process.e` / `std/syncmap.e`.
- **Error Isolation & `std/try.e`:** Isolated worker crashes
  (`THREAD_CRASH_ISOLATE`) and pure-Euphoria `try_call` / `try_proc` /
  `try_or` with automatic rollback.
- **Modern Networking & Math:** Thread-safe IPv4/IPv6 `std/net/socket.e`,
  dual-stack `M_SOCK_GETADDRINFO`, lossless ARM64 `binary128` (`F16B`)
  serialization, built-in C `M_PARSE_SCINOT` (`356`), and built-in
  `M_FENV` (`357`).
- **Modern CLI & Tooling:** Structured JSON Lines diagnostics (`--json`),
  `ex.err` suppression (`--no-exerr` / `-test`), deterministic
  `eui --dump-builtins` (now including `"product": "Euphoria MT"`),
  relative-path resolution in `eu.cfg`, and portable
  `std/io.e:set_binary_mode()`.

## Platforms & Official Bundle

- **6 Supported Platforms:** `linux-x64`, `linux-x86`, `linux-arm64`,
  `linux-arm`, `windows-x64`, and `windows-x86`.
- **Zero-Config Portable Archives:** Extract and run — no `EUDIR` or
  mandatory setup script required.
- **9 Official Bundle Extensions:** `eu-json`, `eu-sqlite`, `eu-audio`,
  `EULibCurl`, `paho.mqtt.euphoria`, `eu-lvgl`, `eu-web`, `eu-image`,
  and `eu-crypto`.
