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

### [ADR-006] Standard Library Exposure (`include std/thread.e`) via `M_*` Opcodes `200..226`
- **Date:** 2026-12-13
- **Status:** Accepted (User decision A1 & A5)
- **Context:** Adding new parser keywords risks breaking legacy Euphoria programs and increases frontend churn; upstream `source/execute.h` ends at `M_MACHINE_INFO = 106`.
- **Decision:** Expose MVP v1 (`thread_*`, `chan_*`, `mutex_*`) through `include/std/thread.e` backed by `machine_func`/`machine_proc` opcodes `200..226` (reserving `107..199` for upstream compatibility).
- **Consequences:** Zero breaking changes to parser/scanner/IL; follows the same pattern as `std/regex.e` and `std/socket.e`.

### [ADR-007] Thread Lifecycle, Isolated Error Capture & Main-Exit Pending-Thread Diagnostics
- **Date:** 2026-12-13
- **Status:** Accepted (User decisions A2, A3, A4)
- **Context:** Need ergonomics close to both `task_create` and Go, safe error containment in workers, and explicit visibility when `main` exits with forgotten live threads.
- **Decision:**
  1. `thread_create(rid, args={}, auto_start=0)` creates suspended by default; optional 3rd parameter `auto_start=1` starts immediately; `thread_start(tid)` starts suspended threads; supports both `procedure` and `function`.
  2. Worker fatal errors (`CleanUpError_va`, `SimpleRTFatal`) are captured per-thread via `_Thread_local jmp_buf` (`setjmp`/`longjmp`) under default `THREAD_CRASH_ISOLATE`, surfaced via `thread_join(tid)` (`{JOIN_ERROR, msg}`) and `thread_error(tid)`; configurable to `THREAD_CRASH_ABORT`.
  3. When `main` (thread 0) exits normally while worker threads are still `THREAD_RUNNING`, emit a stderr alert AND write `ex.err` with active thread diagnostics, then terminate the process immediately.
- **Consequences:** Ergonomic flexibility; safe worker isolation; zero silent thread leaks at exit.

### [ADR-008] Neutral System-Heap Wire Transport (`eu_msg_t`) for Cross-Thread Object Transfer
- **Date:** 2026-12-13
- **Status:** Proposed (Phase 2 Spec — Awaiting Review)
- **Context:** Under isolated per-thread heaps (`_Thread_local d_list` and Windows `freeblk_list`), passing raw Euphoria heap pointers across threads causes use-after-free when the sender thread exits and frees its slabs.
- **Decision:** Pack all cross-thread Euphoria `object` payloads (`args`, parent globals snapshot, `chan_send`/`chan_recv`, `thread_join` return value) into a flat, iteratively-built `eu_msg_t` allocated via raw system `malloc`/`free` (outside `d_list`/`freeblk_list`), unpacked into the receiver's own `_Thread_local` heap.
- **Consequences:** Zero cross-thread Euphoria heap pointers; messages survive sender termination; 1 single allocation per message; immune to C stack overflow on deeply nested sequences.
