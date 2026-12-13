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
- **Status:** Proposed (Awaiting User Approval)
- **Context:** Phase 1 audit proved: (1) `eui` stores all private vars/temps in global `fe.st[idx].obj` and uses self-modifying bytecode; (2) refcounting (`Ref`/`DeRef`/`UNIQUE`) is non-atomic and shared mutable globals would suffer use-after-free segfaults even with atomic refcounts; (3) pure Go M:N preemptive goroutines are infeasible with GCC/MinGW native C stacks and blocking FFI; (4) `std/*.e` relies on top-level initialized constants/tables.
- **Decision:** Adopt a **Hybrid 1:1 Isolated-Heap Model**:
  1. True OS 1:1 threads (`thread_create`, `thread_join`, `thread_self`, `thread_list`, `thread_status`, `thread_yield`, `thread_cpu_count`).
  2. Per-thread isolated heaps and `_Thread_local` allocator/VM/scratch/module globals (`eui`: cloned `fe.st` + rebased bytecode & `e_routine[]`; `euc`: `_Thread_local struct eu_globals *eu_g`), deep-copied from the spawning thread at `thread_create()` so all `std/*.e` libraries work out-of-the-box.
  3. Go-style Channels (`chan_create`, `chan_send`, `chan_recv`, `chan_try_recv`, `chan_close`, future `chan_select`) with fast iterative C deep-copy (`eu_clone_object()`, cycle-free thanks to Euphoria value semantics), plus explicit synchronized primitives (`mutex_*`, `cond_*`, `shared_*`, `atomic_*`).
  4. Per-thread cooperative `task_*` (`be_task.c` in `_Thread_local`), providing free hybrid M:N concurrency (many cooperative tasks per OS thread).
  5. Optional Phase 4 extension: `shared_freeze(seq)` read-only zero-copy objects with dedicated atomic refcount for huge payloads.
- **Consequences:** 0% single-thread refcount slowdown; zero refcount-race segfaults; 100% consistent semantics across `eui` and `euc`; zero rewrite of `be_execute.c`'s 150-opcode dispatch loop; full backwards compatibility. Trade-off: sharing data across threads uses Channels/`shared_*` rather than direct unsynchronized global variable mutation.

### [ADR-005] Cross-Platform OS Threading Layer (`pthreads` + Native Win32)
- **Date:** 2026-12-13
- **Status:** Proposed (Awaiting User Approval)
- **Context:** Debian 13 MinGW-w64 (`x86_64-w64-mingw32-gcc`, `i686-w64-mingw32-gcc`) uses the `14-win32` thread model and OpenEuphoria Windows builds link `-static`.
- **Decision:** Implement a thin internal OS abstraction (`source/be_os_thread.h`, `source/be_os_thread.c`) backed by POSIX `pthreads` on Linux/Unix and native Win32 APIs (`_beginthreadex`, `SRWLOCK`, `CONDITION_VARIABLE`, `-D_WIN32_WINNT=0x0600`) on Windows, plus C11 `_Thread_local` and `<stdatomic.h>`.
- **Consequences:** Empirically verified on Linux x64, Windows x64, and Windows x86 with `-static` and zero extra DLL dependencies (minimum Windows target: Vista/Server 2008+).
