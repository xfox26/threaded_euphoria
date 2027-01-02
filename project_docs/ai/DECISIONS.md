# Architecture Decision Records (ADRs)

> Compact, immutable record of architectural and workflow decisions.

---

### [ADR-001] Separate Fork Documentation Directory (`project_docs/`)
- **Date:** 2026-12-13
- **Status:** Accepted
- **Context:** Upstream OpenEuphoria uses `docs/` for its official language manual (`manual.af`, `eudoc`, `creole`).
- **Decision:** Store all fork engineering documentation under `project_docs/`, split into `project_docs/human/` (Portuguese narrative docs) and `project_docs/ai/` (structured JSON/JSONL/Markdown for AI agents).
- **Consequences:** Zero merge/build conflicts with upstream `docs/` generation; clean dual-format documentation.

### [ADR-002] Single Source of Truth for AI Rules (`AGENTS.md` + Symlinks)
- **Date:** 2026-12-13
- **Status:** Accepted
- **Context:** Multiple AI coding agents (Antigravity, Gemini CLI, Claude Code, Codex, Cursor) discover different root rule filenames (`AGENTS.md`, `GEMINI.md`, `CLAUDE.md`).
- **Decision:** Store canonical permanent project rules in `/home/doug/threadEU/AGENTS.md` and create relative symlinks `GEMINI.md -> AGENTS.md` and `CLAUDE.md -> AGENTS.md`.
- **Consequences:** Works seamlessly across all major AI agents while Antigravity deduplicates by resolved realpath (zero duplicate token overhead).

### [ADR-003] User-Space Euphoria 4.1.0 Bootstrap
- **Date:** 2026-12-13
- **Status:** Accepted
- **Context:** OpenEuphoria requires a precompiled `eui` binary to compile its own frontend/translator.
- **Decision:** Install official `euphoria-4.1.0-Linux-x64` tarball under `~/.local/opt/euphoria-4.1.0-Linux-x64`, patch its `bin/eu.cfg`, and symlink executables into `~/.local/bin`.
- **Consequences:** Reproducible bootstrap without polluting `/usr/local` or requiring root privileges for the Euphoria bootstrap step.

### [ADR-004] Threading Architecture — Hybrid 1:1 Isolated-Heap Threads + Go-Style Channels + Per-Thread Cooperative Tasks
- **Date:** 2026-12-13
- **Status:** Accepted (Approved by user on 2026-12-13)
- **Context:** Phase 1 audit proved: (1) `eui` stores all private vars/temps in global `fe.st[idx].obj` and uses self-modifying bytecode; (2) refcounting (`Ref`/`DeRef`/`UNIQUE`) is non-atomic and shared mutable globals would suffer use-after-free segfaults even with atomic refcounts; (3) pure Go M:N preemptive goroutines are infeasible with GCC/MinGW native C stacks and blocking FFI; (4) `std/*.e` relies on top-level initialized constants/tables.
- **Decision:** Adopt a **Hybrid 1:1 Isolated-Heap Model**:
  1. True OS 1:1 threads (`thread_*`), Go-style Channels (`chan_*`), and Mutexes (`mutex_*`) in MVP v1 (deferring `cond_*`, `shared_*`, `atomic_*`, `chan_select`, `shared_freeze` to v2/Phase 4).
  2. Per-thread isolated heaps and `_Thread_local` allocator/VM/scratch/module globals (`eui`: cloned `fe.st` + rebased bytecode & `e_routine[]`; `euc`: `_Thread_local struct eu_globals *eu_g`), deep-copied from the spawning thread at `thread_create()` so all `std/*.e` libraries work out-of-the-box.
  3. Per-thread cooperative `task_*` (`be_task.c` in `_Thread_local`), providing free hybrid M:N concurrency (many cooperative tasks per OS thread).
- **Consequences:** 0% single-thread refcount slowdown; zero refcount-race segfaults; 100% consistent semantics across `eui` and `euc`; zero rewrite of `be_execute.c`'s 150-opcode dispatch loop; full backwards compatibility.

### [ADR-005] Cross-Platform OS Threading Layer (`pthreads` + Native Win32)
- **Date:** 2026-12-13
- **Status:** Accepted (Approved by user on 2026-12-13)
- **Context:** Debian 13 MinGW-w64 (`x86_64-w64-mingw32-gcc`, `i686-w64-mingw32-gcc`) uses the `14-win32` thread model and OpenEuphoria Windows builds link `-static`.
- **Decision:** Implement a thin internal OS abstraction (`source/be_os_thread.h`, `source/be_os_thread.c`) backed by POSIX `pthreads` on Linux/Unix and native Win32 APIs (`_beginthreadex`, `SRWLOCK`, `CONDITION_VARIABLE`, `-D_WIN32_WINNT=0x0600`) on Windows, plus C11 `_Thread_local` and `<stdatomic.h>`.
- **Consequences:** Empirically verified on Linux x64, Windows x64, and Windows x86 with `-static` and zero extra DLL dependencies (minimum Windows target: Vista/Server 2008+).

### [ADR-006] Standard Library Exposure (`include std/thread.e`) via `M_*` Opcodes `200..234` (Option C + `shared_add`)
- **Date:** 2026-12-13
- **Status:** Accepted (User decision: Option C + `shared_add`)
- **Context:** Adding new parser keywords risks breaking legacy Euphoria programs and increases frontend churn; upstream `source/execute.h` ends at `M_MACHINE_INFO = 106`. For idiomatic Euphoria ergonomics, users benefit from direct thread mailboxes (`thread_send`/`thread_recv`) and safe shared variables (`shared_*` + `shared_add`) alongside Go-style channels (`chan_*`) and `mutex_*`.
- **Decision:** Expose MVP v1 (Option C) through `include/std/thread.e` backed by `machine_func`/`machine_proc` opcodes `200..234` (reserving `107..199` for upstream compatibility): `thread_*` (lifecycle + per-thread mailbox), `chan_*`, `mutex_*`, and `shared_*` (including atomic `shared_add`).
- **Consequences:** Zero breaking changes to parser/scanner/IL; idiomatic Euphoria ergonomics covering futures, mailboxes, shared state, worker-pool channels, and critical sections on a single `eu_msg_t` transport engine.

### [ADR-007] Thread Lifecycle, Isolated Error Capture & Main-Exit Pending-Thread Diagnostics
- **Date:** 2026-12-13
- **Status:** Accepted (User decisions A2, A3, A4)
- **Context:** Need ergonomics close to both `task_create` and Go, safe error containment in workers, and explicit visibility when `main` exits with forgotten live threads.
- **Decision:**
  1. `thread_create(rid, args={}, auto_start=0)` creates suspended by default; optional 3rd parameter `auto_start=1` starts immediately; `thread_start(tid)` starts suspended threads; supports both `procedure` and `function`.
  2. Worker fatal errors (`CleanUpError_va`, `SimpleRTFatal`) are captured per-thread via `_Thread_local jmp_buf` (`setjmp`/`longjmp`) under default `THREAD_CRASH_ISOLATE`, surfaced via `thread_join(tid)` (`{JOIN_ERROR, msg}`) and `thread_error(tid)`; configurable to `THREAD_CRASH_ABORT`.
  3. When `main` (thread 0) exits normally while worker threads are still `THREAD_RUNNING`, emit a stderr alert AND write `ex.err` with active thread diagnostics, `fflush(NULL)`, then `_exit(1)`.
- **Consequences:** Ergonomic flexibility; safe worker isolation; zero silent thread leaks at exit.

### [ADR-008] Neutral System-Heap Wire Transport (`eu_msg_t`) for Cross-Thread Object Transfer
- **Date:** 2026-12-13
- **Status:** Accepted (Option C approved)
- **Context:** Under isolated per-thread heaps (`_Thread_local d_list` and Windows `freeblk_list`), passing raw Euphoria heap pointers across threads causes use-after-free when the sender thread exits and frees its slabs.
- **Decision:** Pack all cross-thread Euphoria `object` payloads (`args`, parent globals snapshot, `thread_send`/`thread_recv`, `chan_send`/`chan_recv`, `shared_get`/`shared_set`, `thread_join` return value) into a flat, iteratively-built `eu_msg_t` allocated via raw system `malloc`/`free` (with inline scalar fast-path for `shared_var`), unpacked into the receiver's own `_Thread_local` heap. Do not transfer `cleanup_ptr`/`delete_routine`.
- **Consequences:** Zero cross-thread Euphoria heap pointers; messages survive sender termination; 1 single allocation per message; immune to C stack overflow on deeply nested sequences; prevents double-free of external C handles.

### [ADR-009] External C FFI & Callback Threading Contract (v1)
- **Date:** 2026-12-13
- **Status:** Accepted (Phase 2 Spec)
- **Context:** Real-world threaded Euphoria programs call external C libraries (e.g. `libcurl`, `sqlite3`) and register C callbacks (`call_back()`).
- **Decision:**
  1. Migrate `c_routine[]` to fixed 256-entry chunks so `call_c()` reads lock-free without UAF during concurrent `define_c_func/proc`; protect `open_dll_list` and `CallBack()` JIT page allocator with mutexes (never revoking `RX` on active callback pages).
  2. Move `call_back_arg1..9` and `call_back_result` from global singletons to C stack locals; store immutable `symtab_index` in `eui` callbacks so callbacks created in `main` or any worker resolve cleanly on any Euphoria thread.
  3. Support synchronous callbacks invoked on any Euphoria-managed thread (`main` or `thread_create`) in v1; explicitly guard/reject foreign C-library-created threads via `eu_thread_is_attached()` in v1 (deferring foreign-thread auto-attach to v2).
- **Consequences:** Parallel blocking FFI (e.g. concurrent `curl_easy_perform()` with `CURLOPT_WRITEFUNCTION`) runs natively without GIL or data races; foreign C threads fail cleanly instead of segfaulting.

### [ADR-010] Consolidated Runtime TLS (`eu_rt_tls_t`) + Windows Inline TEB `TlsSlots` Slot
- **Date:** 2026-12-16
- **Status:** Approved & Implemented (Step 2)
- **Context:** Debian's MinGW-w64 `14-win32` toolchain compiles every `_Thread_local` / `__thread` variable into an external `call __emutls_get_address` (27,995 calls in `eui.exe`), causing severe Windows-only overhead (2x–4.6x slowdowns in double allocation, sequence ops, and cooperative tasks) and x87 80-bit `long double` stack spills in `NewDouble`.
- **Decision:** Consolidate all 56 runtime per-thread variables into a single struct `eu_rt_tls_t` (`source/be_tls.h` / `source/be_tls.c`) sharing an offset-0 public prefix `eu_rt_tls_public_t` with `include/euphoria.h`. On Linux/POSIX, back it with native `_Thread_local` (zero indirection). On Windows (`_WIN32`), allocate a single Win32 `TlsAlloc()` slot initialized via `__attribute__((constructor))` (`eu_rt_tls_init_main()`), and read it inline via `EU_ALWAYS_INLINE` from Win32 TEB `TlsSlots` (`%gs:0x1480` on x86_64, `%fs:0xE10` on x86 when `slot < 64`, with fallback to `noinline, cold` `TlsGetValue` if `slot >= 64` or `-DEU_WIN_NO_TEB_TLS` is defined).
- **Consequences:** **0** `__emutls_get_address` references remain in `windows-x64/eu.a`, `windows-x86/eu.a`, and all runtime hot functions (`NewDouble`, `EMalloc`, `EFree`, `do_exec`, `run_task`, `task_yield`, `general_call_back`); `ST-07 eui` on `windows-x64` and `linux-x64` already outperforms single-threaded `OldBin 4.1.0` on all 6 probes.

### [ADR-011] Consolidated Translated User Globals Struct (`_0eu_globals_t`) & Block-Local Scratch Variables
- **Date:** 2026-12-17
- **Status:** Approved & Implemented (Step 4)
- **Context:** `euc` emitted hundreds/thousands of separate `EU_TLS object` globals (module variables, `_0switches`, literals) and 12 ephemeral `EU_TLS` scratch globals (`peek*_addr`, `poke*_addr`, `temp_d`, `temp_dbl`), causing up to 27,995 `__emutls_get_address` calls on MinGW-w64 `14-win32`, 4.5x slowdowns in global-heavy loops (`ST-03`), 2.6x–4.7x slowdowns in `euc` `double_alloc_free_churn`, and 54 KB stack arrays in `_0tls_cleanup`.
- **Decision:** Group `_0switches`, all non-switch-cases module globals, switch `_cases` globals, and `literal_init` objects into a single contiguous `struct _0eu_globals` (`_0eu_globals_t`) emitted in `main-.h`/`init-.c`, accessed via `#define _<name> (_0G->f__<name>)`. Back `_0G` by `EU_RT_PUB->f_user_globals` on `_WIN32` (static `_0eu_globals_main` on main thread; CRT `malloc` + `memcpy` from `_0eu_globals_init` on worker/foreign threads via `eu_thread_register_user_globals()`) and by a single `_Thread_local _0eu_globals_t _0eu_globals_tls` on POSIX. Replace `_0tls_pack`/`_0tls_unpack`/`_0tls_cleanup` pointer arrays with contiguous `eu_tls_*_array()` helpers. Convert all 12 scratch globals to C block-local variables in `compile.e`.
- **Consequences:** **0** `__emutls_get_address` calls remain in `eu.a`, `eui.exe`, `euc.exe`, `eub.exe`, and all translated Windows `.exe` programs (64-bit & 32-bit); `euc` now matches or beats single-threaded `OldBin 4.1.0` on `ST-07`, `ST-02`, and `ST-05` across Windows x64/x86 and Linux x64.

### [ADR-012] Rebrand to Euphoria MT 1.0.0, `EUMT*` Defines & Compatibility Policy
- **Date:** 2027-01-01
- **Status:** Accepted (Phase 1 Implemented & Verified)
- **Context:** Following the launch of `https://euphoriamt.org`, `https://docs.euphoriamt.org`, and `https://archive.euphoriamt.org`, the project established an independent identity from upstream OpenEuphoria 4.2.0.
- **Decision:**
  1. Rename the project to **Euphoria MT** with SemVer reset to **`1.0.0`** (target repo `xfox26/EuphoriaMT`, release prefixes `euphoriamt-1.0.0-<platform>` and `euphoriamt-bundle-1.0.0-<platform>`).
  2. Replace `EU4`/`EU4_2`/`EU4_2_0` defines with **`EUMT`**, **`EUMT_1`**, **`EUMT_1_0`**, and **`EUMT_1_0_0`** (`source/parser.e`), keeping OpenEuphoria 4.1.0 bootstrap working cleanly via `ifdef EUMT` fallbacks.
  3. Explicitly drop strict guarantees of unmodified legacy code execution (minimal migration friction where practical, prioritizing functionality, performance, security, and usability).
  4. Align `docs/` and `tools/build_bundle_docs.py` with `euphoriamt.org` branding (Ecosystem Bar, Brand Ribbon, inline SVG mascot, `Inter` / `JetBrains Mono`) using **Light (default) / Dark** theme toggle persisted in `localStorage`.
- **Consequences:** Clean standalone identity across binaries, `.rc` metadata, JSON tooling (`"product": "Euphoria MT"`), docs portal, and release archives; `source/configure`, `source/mkver.c`, and `source/platform.e` hardened for `1.0.0`.


### [ADR-013] Migrate Official Docs from Creole/`eudoc` to GFM Markdown + First-Party `tools/build_docs.py`
- **Date:** `2027-01-02`
- **Status:** Accepted & Implemented
- **Context:** Core docs used legacy Creole (`##code##`, `<eucode>`, `[[:link]]`) built via external clones of `OpenEuphoria/eudoc` and `OpenEuphoria/creole`, while all 9 Bundle extensions (`eu-ecosystem`) and `eumt-lsp` already use GFM Markdown. Additionally, 485/695 stdlib routines (70%) had a blank line between `--**` and their declaration, causing `eumt-lsp` Hover/Completion to show empty docs.
- **Decision:**
  1. Migrate all 62 `include/` modules, 98 `-- <built-in>` blocks, and standalone `docs/*.txt` (split `refman_2.txt` into 8 chapters under `docs/language/`) to **100% GFM Markdown + GitHub Alerts** (`> [!NOTE|TIP|IMPORTANT|WARNING|CAUTION]`), with **zero blank lines** between `--**` docblocks and declarations.
  2. Replace `eudoc`/`creole`/`pdflatex`/`prototype.js`/`scriptaculous.js` with a single zero-dependency Python 3 stdlib generator **`tools/build_docs.py`** (unified with `tools/build_bundle_docs.py`).
  3. Emit multi-format artifacts working identically over `https://docs.euphoriamt.org/` and offline `file://`: 3-column navigable HTML, unified `js/search-index.js` (`Ctrl+K`), `docs-index.json`, `llms.txt` / `llms-full.txt`, `sitemap.xml`, `robots.txt`, `print.html`, and **`euphoriamt-1.0.0-manual.pdf`** (auto-detecting `weasyprint`, Linux Chrome/Chromium, or WSL2 Windows Chrome/Edge).
  4. Document `eumt-lsp` integration & hardening instructions in `project_docs/EUMT_LSP_DOCS_HANDOFF.md`.
- **Consequences:** 0 external repo clones in CI, 100% `eumt-lsp` hover coverage on `std/thread.e` (63/63) and `std/sequence.e` (39/39), 0 executable diffs across all 62 `include/` files (`tools/verify_code_unchanged.py`), and `-69,631` lines of legacy weight removed.
