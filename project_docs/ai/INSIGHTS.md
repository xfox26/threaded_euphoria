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
  - **Summary:** Because the development environment is WSL2 on Windows x64, Windows x64 cross-compiled `.exe` binaries can be smoke-tested directly via WSL2 Windows interop without needing Wine. Verified working for `eui.exe` (`t_tasks.e` 2/2, `t_regex.e` 116/116) and cross-translated `.exe` binaries (`platform=2`).

- **[INS-005]** | `2026-12-13` | `windows/cli` | `high` | `eui.exe`, `euc.exe`, `AGENTS.md`
  - **Summary:** Windows Euphoria executables pause at exit/errors with `"press any key and window will close ..."` unless invoked with **`-batch`** (also redirect `</dev/null` for safety). Furthermore, Windows Euphoria parses arguments starting with `/` as CLI switches, so WSL2 interop invocations must pass relative paths rather than `/home/...` or `/tmp/...`.

- **[INS-006]** | `2026-12-13` | `build/gcc14` | `high` | `source/be_pcre.c`, `source/be_rterror.c`, `source/compile.e`
  - **Summary:** GCC 14 promotes `-Wincompatible-pointer-types`, `-Wint-conversion`, `-Wimplicit-int`, and `-Wimplicit-function-declaration` to hard errors. Fixed in commit `0b9e2ea2`: (1) `be_pcre.c:140,143` cast `rcp->re` to `(pcre *)(uintptr_t)` instead of `(struct real_pcre *)`; (2) `be_rterror.c:1275` cast `*(pc+3)` to `(symtab_ptr)`; (3) `compile.e:7723,7760` emit `extern void init_literalN();` before calling chunked literal initializers and `void init_literalN()` on their definitions.

- **[INS-007]** | `2026-12-13` | `build/makefile` | `medium` | `source/build.mak`, `source/Makefile.gnu`
  - **Summary:** Passing multiple top-level targets simultaneously to `make -f build.mak -j$(nproc)` can race on `./config.gnu` (shared temp file before `mv`) and on `transobj/init-.c` (opened in append mode by `compile.e`). Running `config-<platform>.gnu` first and then iterating top-level targets (`library`, `backend`, `interpreter`, `translator`, `tools`) sequentially with `-j$(nproc)` per target completely eliminates the race.

- **[INS-008]** | `2026-12-13` | `build/threading` | `high` | Debian 13 `gcc-mingw-w64-{x86-64,i686}`
  - **Summary:** On Debian 13 (`trixie`), both `x86_64-w64-mingw32-gcc` and `i686-w64-mingw32-gcc` default to the **`14-win32`** thread model (not `posix`). This strongly reinforces using native Win32 threading APIs (`CreateThread`/`_beginthreadex`, `SRWLOCK`/`CRITICAL_SECTION`, `CONDITION_VARIABLE`, `Interlocked*` / C11 `<stdatomic.h>`) on Windows alongside POSIX `pthreads` on Linux, keeping `-static` Windows builds dependency-free.
