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
