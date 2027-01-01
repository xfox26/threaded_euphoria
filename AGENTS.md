# Euphoria MT — Project Global Agent Configuration

> **Scope:** Permanent project-wide instructions for all AI agents (Antigravity, Gemini CLI, Claude Code, Codex, Cursor, etc.) operating in `EuphoriaMT` (formerly `threaded_euphoria`).

## 1. Project Mission

- **Repository:** `https://github.com/xfox26/EuphoriaMT` (evolved from `https://github.com/OpenEuphoria/euphoria`)
- **Website & Docs:** `https://euphoriamt.org` | `https://docs.euphoriamt.org` | `https://archive.euphoriamt.org`
- **Primary Objective:** Design and implement **native multithreading** in the Euphoria programming language (interpreter `eui`, translator `euc`, runtime `eu.a`/`be_*.c`, and standard library).
- **Design Philosophy:**
  - Preserve ergonomic familiarity with Euphoria's existing cooperative `task_*` API wherever possible.
  - Introduce genuine OS-level parallel execution and synchronization primitives.
  - Evaluate feasibility of Go-like concurrency ergonomics (goroutines/channels or hybrid M:N vs 1:1 thread models) against Euphoria's C runtime architecture (refcounting, global VM state, symbol table, allocator, sequence copy-on-write, C call interface).
- **Target Platforms:**
  - **Linux** (`linux-x64` primary, native compilation on Debian/WSL2)
  - **Windows** (`windows-x64` primary, `windows-x86` secondary, cross-compiled from Linux via MinGW-w64)

---

## 2. Mandatory Session Startup Protocol (For Any AI Agent)

Before planning or editing code in a new session, ALWAYS read:
1. `project_docs/ai/CONTEXT.md` — concise technical overview and commands
2. `project_docs/ai/STATE.json` — current phase, build status, blockers, and environment facts
3. `project_docs/ai/ROADMAP.json` — current milestones and active tasks
4. `project_docs/ai/INSIGHTS.md` — recorded technical discoveries and pitfalls

---

## 3. Git & Automatic Commit Rules (MANDATORY)

- **Git Identity:**
  - `user.name`: `Douglas Pereira`
  - `user.email`: `xfox26@gmail.com`
- **Automatic Commits & Push:**
  - Make a clean, atomic git commit **and `git push` automatically after every meaningful change** (configuration, documentation updates, build fixes, analysis updates, code increments, tests).
  - This guarantees traceability, remote backup, and easy `git bisect` / rollback during low-level C runtime work.
  - Use Conventional Commit prefixes: `docs:`, `build:`, `chore:`, `feat:`, `fix:`, `refactor:`, `test:`, `perf:`.
  - **Never** commit generated build outputs (`source/build-*`, `source/config-*.gnu`, `*.tar.gz`, `*.zip`, `*.o`, `ex.err`).

---

## 4. Dual Documentation Synchronization Policy (MANDATORY)

All project knowledge lives under `project_docs/` (kept separate from upstream OpenEuphoria's `docs/` manual).

Every meaningful change, architectural discovery, build experiment, or decision MUST be recorded in **both** formats:

### A. Human-Readable Documentation (`project_docs/human/`, in Portuguese)
- `project_docs/human/README.md` — Overview and navigation index
- `project_docs/human/BUILD_GUIDE.md` — Environment, dependencies, and Linux/Windows build commands
- `project_docs/human/ROADMAP.md` — Project phases, goals, and progress
- `project_docs/human/ARCHITECTURE_NOTES.md` — Technical analysis of Euphoria internals and threading design
- `project_docs/human/CHANGELOG.md` — Chronological narrative log of changes and verification results

### B. AI-Readable Documentation (`project_docs/ai/`, structured & token-efficient)
- `project_docs/ai/CONTEXT.md` — High-signal agent onboarding summary
- `project_docs/ai/STATE.json` — Machine-readable snapshot of phase, toolchains, build status, and blockers
- `project_docs/ai/ROADMAP.json` — Structured milestones and task statuses
- `project_docs/ai/INSIGHTS.md` — Append-only indexed insights (`[INS-NNN]`) with file paths and evidence
- `project_docs/ai/STRUCTURES.md` — Map of critical files, C structs, globals, opcodes, and subsystem boundaries
- `project_docs/ai/DECISIONS.md` — Structured Architecture Decision Records (`[ADR-NNN]`)
- `project_docs/ai/CHANGELOG.jsonl` — Append-only JSON Lines change log synchronized with commits

---

## 5. Build & Verification Standards

- **Bootstrap Euphoria:** Installed at `~/.local/opt/euphoria-4.1.0-Linux-x64` with executables symlinked in `~/.local/bin` (`eui`, `euc`, etc.). Ensure `PATH="$HOME/.local/bin:$PATH"` in non-login shells.
- **Linux Build:** Verify native `linux-x64` compilation (interpreter `eui`, translator `euc`, backend `eub`, runtime libraries `eu.a`/`euso.a`, and tests).
- **Windows Cross-Compile:** Verify `windows-x64` (and `windows-x86` when relevant) via MinGW-w64 (`x86_64-w64-mingw32-gcc` / `i686-w64-mingw32-gcc`) using `source/build.mak` or `source/configure`.
- **CRITICAL — Running Windows `.exe` Binaries (`-batch` Switch):**
  - **ALWAYS pass `-batch`** when invoking Windows Euphoria executables (`eui.exe`, `euc.exe`, etc.) in automated shells/WSL2 interop, and redirect stdin from `</dev/null` as extra safety. Without `-batch`, Windows Euphoria pauses with a `"press any key and window will close ..."` prompt and hangs non-interactive commands.
  - When invoking Windows `.exe` via WSL2 interop, **never** pass Linux absolute paths starting with `/` (e.g., `/tmp/foo.ex`) as file arguments — Windows Euphoria treats leading `/` as a CLI switch; use relative paths instead (e.g., `cd /tmp && .../eui.exe -batch foo.ex`).
- **Avoiding `build.mak` Parallel Races & WSL2 Memory Limits:** Run `config-<platform>.gnu` sequentially first, and invoke top-level targets (`library`, `backend`, `interpreter`, `translator`, `tools`) sequentially. The WSL2 VM has **~3.8 GiB RAM + 1 GiB swap**: **NEVER** spawn unbounded background compiler loops (`for f in *.c; do gcc ... & done`); cap parallel `gcc`/`mingw32-gcc` jobs at `-j2` / `xargs -P 2` (or `-j4` max for small files) to prevent exhausting VM RAM/swap.
- **Baseline Safety:** Baseline builds for Linux (`linux-x64`) and Windows (`windows-x64`, `windows-x86` library) are verified passing on GCC 14 (`0b9e2ea2`). Keep both platforms green after every future change.

---

## 6. Communication Preferences

- Respond to the user in **Portuguese** (unless asked otherwise).
- Keep AI-facing structured files concise, factual, and grounded in verified file paths, line numbers, and command outputs.
