# Installing Euphoria MT

Euphoria MT 1.0.0 ships as **portable, zero-config archives** for 6 official platforms. Extract an archive, add its `bin/` directory to your `PATH`, and `eui` runs immediately — no installer, registry edits, or `EUDIR` variable are required.

## Official Release Archives

Download releases from [github.com/xfox26/EuphoriaMT/releases](https://github.com/xfox26/EuphoriaMT/releases) or [euphoriamt.org](https://euphoriamt.org).

### Supported Platforms

| Platform | Architecture | Archive Suffix | Format |
| :--- | :--- | :--- | :--- |
| Linux | x86-64 (64-bit) | `linux-x64` | `.tar.gz` |
| Linux | x86 (32-bit) | `linux-x86` | `.tar.gz` |
| Linux | AArch64 (64-bit ARM) | `linux-arm64` | `.tar.gz` |
| Linux | ARMv7 / `armhf` (32-bit ARM) | `linux-arm` | `.tar.gz` |
| Windows | x86-64 (64-bit) | `windows-x64` | `.zip` |
| Windows | x86 (32-bit) | `windows-x86` | `.zip` |

> [!NOTE]
> Legacy **DOS**, **Windows 95/98/ME**, and **Open Watcom** distributions are no longer supported in Euphoria MT.

### Pure vs. Bundle Archives

Each platform is published in two flavors:

- **Pure (`euphoriamt-1.0.0-<platform>`):** The core Euphoria MT toolchain (`eui`, `euc`, `eub`, `eubind`, `eushroud`, `eutest`, `eucoverage`, `eudis`, `eudist`, runtime libraries, standard library, demos, and docs).
- **Bundle (`euphoriamt-bundle-1.0.0-<platform>`):** Everything in the Pure archive plus curated official ecosystem extensions (precompiled libraries and Euphoria wrappers in `include/` and `lib/`) ready to use out of the box.

Because `open_dll()` automatically searches `<eu_root>/lib/` relative to the running executable and `eu.cfg` resolves relative `-i` paths automatically, Bundle extensions work without extra environment variables.

## Quick Install on Linux

Extract the archive to a location of your choice (for example, `/opt/euphoriamt` or `~/.local/opt/euphoriamt`) and add its `bin/` directory to `PATH`:

```bash
tar -xzf euphoriamt-1.0.0-linux-x64.tar.gz -C ~/.local/opt/
export PATH="$HOME/.local/opt/euphoriamt-1.0.0-linux-x64/bin:$PATH"
eui -v
```

To make `PATH` permanent, add the `export PATH=...` line to `~/.bashrc` or `~/.profile`.

If you prefer building from source, clone the repository and run `./configure` and `make`:

```bash
git clone https://github.com/xfox26/EuphoriaMT.git
cd EuphoriaMT/source
./configure --prefix /usr/local
make -j2
sudo make install
```

## Quick Install on Windows

1. Extract `euphoriamt-1.0.0-windows-x64.zip` (or `euphoriamt-bundle-1.0.0-windows-x64.zip`) to a directory **without spaces**, such as `C:\EuphoriaMT`.
2. Open **Settings → System → About → Advanced system settings → Environment Variables**, edit your user `Path`, and add `C:\EuphoriaMT\bin`.
3. Open a new Command Prompt or PowerShell window and verify:

```text
eui.exe -batch -v
```

> [!TIP]
> Avoid `C:\Program Files\...` for command-line toolchains when possible. A short path without spaces like `C:\EuphoriaMT` avoids quoting issues with C compilers and build scripts.

## Portable Directory Layout

Both Linux and Windows release archives share the same self-contained layout:

```text
euphoriamt-1.0.0-<platform>/
├── bin/          Executables (eui, euc, eub, eubind, eushroud, tools) & eu.a / euso.a
├── include/      Standard library (std/, euphoria/) and Bundle extensions
├── lib/          Bundled native shared libraries (.so / .dll) searched by open_dll()
├── demo/         Core demos and progressive multithreading demos (demo/threads/)
├── docs/         Offline HTML and Markdown documentation
├── tutorial/     Starter tutorial scripts
├── tests/        Unit test suite
├── eu.cfg        Portable default configuration (zero-config)
└── makecfg.*     Optional helper scripts (makecfg.sh / makecfg.bat)
```

## C Compiler Toolchain for `euc`

The interpreter (`eui`) runs with zero external dependencies. Compiling standalone executables or shared libraries with the translator (`euc`) requires a **GCC** compiler on your `PATH`.

### Linux (GCC)

Install GCC and standard C headers (POSIX `pthreads` is included in `libc`):

| Distribution | Command |
| :--- | :--- |
| Debian / Ubuntu | `sudo apt-get update && sudo apt-get install -y gcc libc6-dev` |
| Fedora / RHEL | `sudo dnf install -y gcc` |
| Arch Linux | `sudo pacman -S --needed gcc` |

Verify with:

```bash
gcc --version
euc -v
```

### Windows (MinGW-w64 / GCC)

Euphoria MT uses native Win32 threads (`_beginthreadex`, `SRWLOCK`, `CONDITION_VARIABLE`), so you do **not** need `winpthreads`, `make`, or MSVC (`cl.exe`).

> [!WARNING]
> **MSVCRT is required on Windows.** The prebuilt `bin\eu.a` runtime libraries in `windows-x64` and `windows-x86` releases are compiled against **MSVCRT** (MinGW-w64 GCC 14 `win32` thread model). Do **not** use MSYS2 `ucrt64`, UCRT-based WinLibs builds, or GitHub Actions `windows-latest`'s default `C:\mingw64` (GCC 15.2+ UCRT) — linking against them fails with undefined references to `_setjmp` and `__imp___argc`.

Install an **MSVCRT**-based MinGW-w64 GCC toolchain:

- **Option 1 — WinLibs (MSVCRT, standalone):**
  Download a **MinGW-w64 + GCC (MSVCRT)** archive (prefer **GCC 14.x**) from [winlibs.com](https://winlibs.com/) and extract it to a path without spaces such as `C:\mingw64` (64-bit) or `C:\mingw32` (32-bit).
- **Option 2 — MSYS2 (`mingw64` / `mingw32`, not `ucrt64`):**
  Install MSYS2 from [msys2.org](https://www.msys2.org/) and run:

```bash
# For windows-x64 (MSVCRT)
pacman -S --needed mingw-w64-x86_64-gcc

# Optional: for windows-x86 (32-bit MSVCRT)
pacman -S --needed mingw-w64-i686-gcc
```

Add `C:\msys64\mingw64\bin` (or `C:\mingw64\bin`) to `PATH`, open a **new** terminal, and verify:

```text
gcc --version
euc.exe -batch -v
euc.exe -batch -con hello.ex
```

> [!TIP]
> To target both `windows-x64` and `windows-x86` on the same machine, keep one compiler on `PATH` and pass `-gcc C:\mingw32\bin\gcc.exe` (or `-cc-prefix`) to `euc.exe` for the other architecture.

## Configuration File (`eu.cfg`)

Portable Euphoria MT archives work out of the box without editing `eu.cfg` or setting `EUDIR`. Both `eui` and `euc` automatically resolve `<eu_root>/include`, and `open_dll()` searches `<eu_root>/lib/` relative to the executable path.

Optional `makecfg.sh` (Linux) and `makecfg.bat` (Windows) scripts are included if you want to generate a custom `eu.cfg` for relocated or system-wide installs.

### Configuration Format

An `eu.cfg` file is plain text containing comments, section headers, command-line switches, or include paths:

```ini
-- Comments start with a double dash
[all]
-i include

[interpret:windows]
-batch

[translate:unix]
-lib bin/eu.a
-lib-pic bin/euso.a
```

Supported section headers:

- `[all]` (default for lines before the first section header)
- `[windows]`, `[unix]`
- `[interpret]`, `[translate]`, `[bind]`
- `[interpret:windows]`, `[interpret:unix]`
- `[translate:windows]`, `[translate:unix]`
- `[bind:windows]`, `[bind:unix]`

Any line starting with `-` is treated as a command-line switch. Any other non-comment line is treated as an include directory (equivalent to `-i <path>`).

### Search Order

Euphoria MT processes every matching `eu.cfg` file in the order below; later files override earlier ones:

- **Windows:**
  1. `%ALLUSERSPROFILE%\euphoria\eu.cfg`
  2. `%APPDATA%\euphoria\eu.cfg`
  3. `%EUDIR%\eu.cfg` *(if set)*
  4. `%HOMEDRIVE%%HOMEPATH%\eu.cfg`
  5. `<exe_dir>\eu.cfg`
  6. `.\eu.cfg` (current working directory)
  7. Command-line `-c <file>` switches
- **Linux / Unix:**
  1. `/etc/euphoria/eu.cfg`
  2. `${EUDIR}/eu.cfg` *(if set)*
  3. `${HOME}/.eu.cfg`
  4. `<exe_dir>/eu.cfg`
  5. `./eu.cfg` (current working directory)
  6. Command-line `-c <file>` switches

> [!IMPORTANT]
> Relative paths given to `-i`, `-c`, `-eudir`, `-lib`, and `-lib-pic` inside an `eu.cfg` file are resolved relative to the **directory containing that `eu.cfg` file**, not the caller's current working directory. This makes portable archives work regardless of where you invoke `eui` or `euc`.

Additional notes:

- Scalar switches (such as `-con`, `-arch`, and `-gcc`) follow **last-occurrence-wins** semantics, so command-line flags cleanly override defaults from `eu.cfg`.
- A `-c` switch inside an `eu.cfg` processes the referenced config file before continuing with subsequent lines.
- Each config file is processed at most once; duplicate references are ignored.
