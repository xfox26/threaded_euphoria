# AI Technical Insights Log

> Append-only structured insights discovered during setup, auditing, and implementation.
> Format: `[INS-NNN]` | `date` | `area` | `impact` | `files` | `summary`

---

- **[INS-001]** | `2026-12-13` | `build` | `high` | `.github/workflows/euphoria.yml`, `source/build.mak`
  - **Summary:** Official CI builds OpenEuphoria using `source/build.mak` with `PLATFORM={linux-x64,windows-x64,windows-x86,...}` and bootstraps from `euphoria-4.1.0-Linux-x64-57179171dbed.tar.gz`. Using `WITH_EUBIN=1` first builds native host `eui`/`euc` in `source/build-eubin` to accelerate translating target platforms (including cross-compiling Windows).
  - **Note:** `WITH_EUDOC=0 WITH_CREOLE=0` skips cloning external doc repos during fast compiler iteration cycles.

- **[INS-002]** | `2026-12-13` | `build/threading` | `medium` | `source/Makefile.gnu` (lines 118, 166, 204)
  - **Summary:** On Linux (`EMINGW` unset), `Makefile.gnu` already sets `EPTHREAD=-pthread` and appends it to `LDLFLAG`. On MinGW (`EMINGW=1`), `EPTHREAD=` is empty and `LDLFLAG=-static`. When implementing native threads, Windows builds can either target Win32 native threads directly (`<windows.h>` / `_beginthreadex` / `CreateThread` / `SRWLOCK` / `CONDITION_VARIABLE`) to keep `-static` clean with zero winpthreads DLL dependency, or link static winpthreads. Native Win32 + POSIX `pthreads` thin abstraction is likely cleaner.

- **[INS-003]** | `2026-12-13` | `build/bootstrap` | `low` | `~/.local/opt/euphoria-4.1.0-Linux-x64/bin/eu.cfg`
  - **Summary:** The upstream `euphoria-4.1.0-Linux-x64` tarball hardcodes `/usr/local/euphoria-4.1.0-Linux-x64` inside `bin/eu.cfg`. Installing in user-space (`~/.local/opt/...`) requires rewriting those paths in `eu.cfg` so `include std/*.e` resolves cleanly without `sudo`.

- **[INS-004]** | `2026-12-13` | `environment` | `medium` | host WSL2
  - **Summary:** Because the development environment is WSL2 on Windows x64, Windows x64 cross-compiled `.exe` binaries can potentially be smoke-tested directly via WSL2 Windows interop (`./build-windows-x64/eui.exe -v`) without needing Wine! To be verified once MinGW build succeeds.
