# AI Context — Threaded Euphoria

## Identity
- **Project:** `threaded_euphoria` (fork of `OpenEuphoria/euphoria`)
- **Remote:** `https://github.com/xfox26/threaded_euphoria`
- **Local Root:** `/home/doug/threadEU`
- **Upstream Base Commit:** `fdac8fd9`
- **Goal:** Implement native OS multithreading in Euphoria, ergonomically close to existing cooperative `task_*` API, while evaluating Go-like goroutine/channel concurrency feasibility.

## Environment
- **Host OS:** Debian GNU/Linux 13 (`trixie`) on WSL2 (`x86_64`)
- **Bootstrap Euphoria:** `4.1.0` Linux x64 at `/home/doug/.local/opt/euphoria-4.1.0-Linux-x64`
  - Binaries symlinked into `/home/doug/.local/bin`
  - Always prepend `export PATH="$HOME/.local/bin:$PATH"` in non-login shell invocations
  - `eu.cfg` patched to point `-eudir`, `-i`, `-com`, `-lib`, `-eub` to `/home/doug/.local/opt/euphoria-4.1.0-Linux-x64`
- **System Toolchains Required (apt):**
  - Linux native: `build-essential`, `ccache`
  - Windows cross-compile: `binutils-mingw-w64-x86-64`, `gcc-mingw-w64-x86-64`, `binutils-mingw-w64-i686`, `gcc-mingw-w64-i686`
  - Utilities: `zip`, `wget`

## Standard Build Commands (from `/home/doug/threadEU/source`)
- **Linux x64 (baseline):**
  ```bash
  export PATH="$HOME/.local/bin:$PATH"
  make -f build.mak -j$(nproc) PLATFORM=linux-x64 USE_CCACHE=1 WITH_EUBIN=1 WITH_EUDOC=0 WITH_CREOLE=0 library backend interpreter translator tools
  ```
- **Windows x64 (cross-compile):**
  ```bash
  export PATH="$HOME/.local/bin:$PATH"
  make -f build.mak -j$(nproc) PLATFORM=windows-x64 USE_CCACHE=1 WITH_EUBIN=1 WITH_EUDOC=0 WITH_CREOLE=0 library backend interpreter translator tools
  ```
- **Windows x86 (cross-compile):**
  ```bash
  export PATH="$HOME/.local/bin:$PATH"
  make -f build.mak -j$(nproc) PLATFORM=windows-x86 USE_CCACHE=1 WITH_EUBIN=1 WITH_EUDOC=0 WITH_CREOLE=0 library backend interpreter translator tools
  ```

## Mandatory Invariants
1. Follow `AGENTS.md` at repo root.
2. Auto-commit every meaningful change using `Douglas Pereira <xfox26@gmail.com>`.
3. Sync both `project_docs/human/*` and `project_docs/ai/*` on every milestone/change.
4. Keep `source/` untouched until baseline builds (Linux + Windows) succeed.
5. Check `project_docs/ai/STATE.json` before taking action.
