# AI Context — Euphoria MT

## Identity
- **Project:** **Euphoria MT** (`1.0.0`, formerly `threaded_euphoria` / `OpenEuphoria/euphoria` fork)
- **Remote (target):** `https://github.com/xfox26/EuphoriaMT` (current origin `https://github.com/xfox26/threaded_euphoria` pending GitHub rename in Phase 2)
- **Sites:** `https://euphoriamt.org` | `https://docs.euphoriamt.org` | `https://archive.euphoriamt.org`
- **Local Root:** `/home/doug/threadEU`
- **Pre-rebrand consolidation tag:** `v4.2.0-threaded.12` (commit `87f67516`)
- **Current Status:** **Phase 1 of Euphoria MT 1.0.0 complete and verified!** Core rebranded to `1.0.0`, `ifdef EU4_2` replaced by `EUMT` / `EUMT_1` / `EUMT_1_0` / `EUMT_1_0_0`, docs modernized with `euphoriamt.org`-aligned **Light (default) / Dark** theme, native ARMv7 (`armhf`) CallBack trampoline added in `source/be_machine.c`, and all 4 tested targets (`linux-x64`, `windows-x64`, `linux-arm64`, `linux-arm` on real Raspberry Pi 4) + TSan/ASan + 224/224 offline HTML docs pages verified passing. Automatic CI (`ci.yml`) is **temporarily paused** (`workflow_dispatch`-only) until Phase 2 completes.
- **Goal:** Native OS multithreading in Euphoria MT (`eui`, `euc`, `eu.a`, `std/thread.e`, `std/try.e`, `std/parallel.e`, `std/process.e`, `std/syncmap.e`, `std/net/socket.e`) for Linux & Windows with Go-style channels/select, isolated per-thread heaps/globals, hybrid cooperative `task_*`, and multi-arch GitHub Releases (`euphoriamt-1.0.0-*` and `euphoriamt-bundle-1.0.0-*`).

## Environment (Verified)
- **Host OS:** Debian GNU/Linux 13 (`trixie`) on WSL2 (`x86_64`)
- **ARM Hardware Test Host:** Raspberry Pi 4 (`ssh nas`, `root`, passwordless; Debian 13 `trixie`, `aarch64` kernel with **both** `arm64` and `armhf` multiarch userspace)
- **Bootstrap Euphoria:** `4.1.0` Linux x64 at `/home/doug/.local/opt/euphoria-4.1.0-Linux-x64` (`PATH="$HOME/.local/bin:$PATH"`)
- **Installed Toolchains (PINNED baseline — see `INS-057`):**
  - Linux native: `gcc 14.2.0`, `GNU Make 4.4.1`, `ccache 4.11.2`
  - Windows cross-compile: `x86_64-w64-mingw32-gcc 14-win32`, `i686-w64-mingw32-gcc 14-win32`, `windres 2.44`
  - ARM cross-compile: `aarch64-linux-gnu-gcc 14`, `arm-linux-gnueabihf-gcc 14`

## Critical Rules
1. **ALWAYS pass `-batch`** (and `</dev/null`) when executing Windows `eui.exe` / `euc.exe`, and use relative paths (never `/`-prefixed Linux paths).
2. **WSL2 Memory Limit (~3.8 GiB RAM + 1 GiB swap):** Cap parallel compiler jobs at `JOBS=2` / `-j2`.
3. Follow `AGENTS.md`, auto-commit & push every meaningful change, and keep `project_docs/human/*` + `project_docs/ai/*` synchronized.
4. Keep `ci.yml` paused (`workflow_dispatch`-only) until Phase 2 finishes updating the 9 Bundle extension repos + `eu-ecosystem`, `EuArchive`, and `eumt-lsp`.
