# AI Context — Threaded Euphoria

## Identity
- **Project:** `threaded_euphoria` (fork of `OpenEuphoria/euphoria`)
- **Remote:** `https://github.com/xfox26/threaded_euphoria`
- **Local Root:** `/home/doug/threadEU`
- **Upstream Base Commit:** `fdac8fd9`
- **Baseline Verified Commit:** `0b9e2ea2` (GCC 14 compatibility fixes + Linux/Windows baseline verified)
- **Current Status:** All roadmap phases (0–5) and performance optimization steps (1–5) completed! Releases are now fully automated via GitHub Actions (`.github/workflows/euphoria.yml`) on every `v*` tag (`v4.2.0-threaded.3` tagged on `bbbd19a4`), compiling all 6 platforms (`linux-x64`, `linux-x86`, `linux-arm64`, `linux-arm`, `windows-x64`, `windows-x86` + `SHA256SUMS.txt`), flat offline HTML manual (`docs/`), and `demo/thread-bench/`, with 0 open CodeQL code-scanning alerts.
- **Goal:** Native OS multithreading in Euphoria (`eui`, `euc`, `eu.a`, `std/thread.e`, `std/try.e`) for Linux & Windows with Go-style channels/select, isolated per-thread heaps/globals, hybrid cooperative `task_*`, and multi-arch GitHub Releases.

## Environment (Verified)
- **Host OS:** Debian GNU/Linux 13 (`trixie`) on WSL2 (`x86_64`)
- **Bootstrap Euphoria:** `4.1.0` Linux x64 at `/home/doug/.local/opt/euphoria-4.1.0-Linux-x64`
  - Executables symlinked into `/home/doug/.local/bin`
  - Always prepend `export PATH="$HOME/.local/bin:$PATH"` in non-login shells
  - `eu.cfg` patched to point to `/home/doug/.local/opt/euphoria-4.1.0-Linux-x64`
- **Installed Toolchains (PINNED baseline — see `INS-057`):**
  - Linux native: `gcc 14.2.0`, `GNU Make 4.4.1`, `ccache 4.11.2`
  - Windows cross-compile: `x86_64-w64-mingw32-gcc 14-win32`, `i686-w64-mingw32-gcc 14-win32`, `windres 2.44`
  - **IMPORTANT:** Do NOT silently downgrade/upgrade compiler versions across CI or local builds (`GCC 13` / `ubuntu-24.04` regressed `eui` vs `GCC 14` / `debian:trixie` by up to ~10% on Linux stdlib and ~5–8% broadly on `windows-x86 eui`). Always benchmark same-toolchain pairs.
  - Utilities: `zip`, `wget`

## Standard Build Commands (from `/home/doug/threadEU/source`)
Run `eubin` once, then run top-level targets sequentially with `-j$(nproc)` inside each call (avoids `config.gnu` / `init-.c` parallel races in `build.mak`):
```bash
export PATH="$HOME/.local/bin:$PATH"
# Native bootstrap eubin
make -f build.mak -j$(nproc) PLATFORM=linux-x64 USE_CCACHE=1 WITH_EUBIN=1 WITH_EUDOC=0 WITH_CREOLE=0 eubin

# Linux x64
make -f build.mak PLATFORM=linux-x64 USE_CCACHE=1 WITH_EUBIN=1 WITH_EUDOC=0 WITH_CREOLE=0 config-linux-x64.gnu
for t in library shared-library debug-library debug-shared-library backend interpreter translator tools; do
  make -f build.mak -j$(nproc) PLATFORM=linux-x64 USE_CCACHE=1 WITH_EUBIN=1 WITH_EUDOC=0 WITH_CREOLE=0 "$t"
done

# Windows x64 (cross-compile)
make -f build.mak PLATFORM=windows-x64 USE_CCACHE=1 WITH_EUBIN=1 WITH_EUDOC=0 WITH_CREOLE=0 config-windows-x64.gnu
for t in library backend interpreter translator tools; do
  make -f build.mak -j$(nproc) PLATFORM=windows-x64 USE_CCACHE=1 WITH_EUBIN=1 WITH_EUDOC=0 WITH_CREOLE=0 "$t"
done
```

## Critical Windows & WSL2 Rules
1. **ALWAYS pass `-batch`** (and `</dev/null`) when executing `eui.exe` / `euc.exe` on Windows — otherwise Windows Euphoria prompts `"press any key and window will close ..."` and hangs non-interactive runs.
2. **NEVER pass `/`-prefixed Linux paths** to Windows `.exe` arguments — Windows Euphoria parses leading `/` as CLI switches. Use relative paths (e.g., `cd /home/doug/threadEU/tests && ../source/build-windows-x64/eui.exe -batch -i ../include t_tasks.e -log </dev/null`).
3. **WSL2 Memory Limit (~3.8 GiB RAM + 1 GiB swap):** NEVER spawn unbounded background compiler loops (`for f in *.c; do gcc ... & done`); always cap parallel cross-compile jobs at `-j2` / `xargs -P 2`.

## Mandatory Invariants
1. Follow `AGENTS.md` at repo root.
2. Auto-commit **and auto-push** (`git push`) every meaningful change using `Douglas Pereira <xfox26@gmail.com>`.
3. Sync both `project_docs/human/*` and `project_docs/ai/*` on every milestone/change.
4. Keep both Linux (`linux-x64`) and Windows (`windows-x64`) builds green.
5. Check `project_docs/ai/STATE.json` before taking action.
