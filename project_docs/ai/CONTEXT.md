# AI Context — Euphoria MT

## Identity
- **Project:** **Euphoria MT** (`1.0.0`, formerly `threaded_euphoria` / `OpenEuphoria/euphoria` fork)
- **Repository:** `https://github.com/xfox26/EuphoriaMT` *(renamed from `xfox26/threaded_euphoria` on 2027-01-01)*
- **Sites:** `https://euphoriamt.org` | `https://docs.euphoriamt.org` | `https://archive.euphoriamt.org`
- **Local Root:** `/home/doug/threadEU`
- **Pre-rebrand consolidation tag:** `v4.2.0-threaded.12` (commit `87f67516`)
- **Current Status:** **Phase 1 & Phase 2 code/repo migrations complete!**
  - Core rebranded to **Euphoria MT 1.0.0**, `ifdef EU4_2` replaced by `EUMT` / `EUMT_1` / `EUMT_1_0` / `EUMT_1_0_0`, native ARMv7 (`armhf`) CallBack trampoline added in `source/be_machine.c`, docs modernized with `euphoriamt.org`-aligned **Light (default) / Dark** theme.
  - All 9 Bundle extension repos (`/home/doug/*`) updated & tagged with incremented patch versions (`eu-json v0.1.5`, `eu-sqlite v0.1.5`, `eu-audio v0.1.3`, `EULibCurl v0.1.4`, `paho.mqtt.euphoria v0.1.4`, `eu-lvgl v0.2.4`, `eu-web v0.2.3`, `eu-image v0.1.1`, `eu-crypto v0.1.1`); `bundle.json` and `README.md` updated.
  - Satellite repos updated: `eu-ecosystem` (`ba94be5`, local), `EuArchive` (`a170a5e`, local), `eumt-lsp` (`969da1d`, pushed; CI/release workflows now target `xfox26/EuphoriaMT` `v1.0.0` `euphoriamt-bundle-1.0.0-*`).
  - Repository renamed to `xfox26/EuphoriaMT`; automatic CI (`ci.yml`) re-enabled.
  - Pending final action: publish tag **`v1.0.0`** once all 9 extension release workflows finish publishing their 6-platform archives (so `assemble-bundle` succeeds on the first try).
- **Goal:** Native OS multithreading in Euphoria MT (`eui`, `euc`, `eu.a`, `std/thread.e`, `std/try.e`, `std/parallel.e`, `std/process.e`, `std/syncmap.e`, `std/net/socket.e`) for Linux & Windows with Go-style channels/select, isolated per-thread heaps/globals, hybrid cooperative `task_*`, and multi-arch GitHub Releases (`euphoriamt-1.0.0-*` and `euphoriamt-bundle-1.0.0-*`).

## Environment (Verified)
- **Host OS:** Debian GNU/Linux 13 (`trixie`) on WSL2 (`x86_64`)
- **ARM Hardware Test Host:** Raspberry Pi 4 (`ssh nas`, `root`, passwordless; Debian 13 `trixie`, `aarch64` kernel with both `arm64` and `armhf` multiarch userspace)
- **Bootstrap Euphoria:** `4.1.0` Linux x64 at `/home/doug/.local/opt/euphoria-4.1.0-Linux-x64` (`PATH="$HOME/.local/bin:$PATH"`)
- **Installed Toolchains (PINNED baseline — see `INS-057`):**
  - Linux native: `gcc 14.2.0`, `GNU Make 4.4.1`, `ccache 4.11.2`
  - Windows cross-compile: `x86_64-w64-mingw32-gcc 14-win32`, `i686-w64-mingw32-gcc 14-win32`, `windres 2.44`
  - ARM cross-compile: `aarch64-linux-gnu-gcc 14`, `arm-linux-gnueabihf-gcc 14`

## Critical Rules
1. **ALWAYS pass `-batch`** (and `</dev/null`) when executing Windows `eui.exe` / `euc.exe`, and use relative paths (never `/`-prefixed Linux paths).
2. **WSL2 Memory Limit (~3.8 GiB RAM + 1 GiB swap):** Cap parallel compiler jobs at `JOBS=2` / `-j2`.
3. Follow `AGENTS.md`, auto-commit & push every meaningful change, and keep `project_docs/human/*` + `project_docs/ai/*` synchronized.
