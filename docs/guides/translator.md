# Euphoria to C Translator (`euc`)

## Introduction

The **Euphoria to C Translator** (`euc`) compiles any Euphoria program into
equivalent C source code and builds a native executable or shared library using
GCC (Linux) or MinGW-w64 GCC (Windows). Translated executables typically run
2x–5x+ faster than interpreted code while preserving Euphoria MT's full native
multithreading support.

The translator itself is written in Euphoria (`source/`).

---

## Supported Compilers

Euphoria MT targets **6 platforms** using GCC-family toolchains:

- **Linux (`linux-x64`, `linux-x86`, `linux-arm64`, `linux-arm` / `armhf`):**
  GNU C (`gcc`) and standard `binutils`.
- **Windows (`windows-x64`, `windows-x86`):** **MinGW-w64 GCC** targeting
  **MSVCRT** (`x86_64-w64-mingw32-gcc` / `i686-w64-mingw32-gcc`).

> [!WARNING]
> **Windows CRT Requirement (`MSVCRT` vs. `UCRT`):** Prebuilt `windows-x64`
> and `windows-x86` `bin/eu.a` runtime archives in Euphoria MT 1.0.0 target
> **MSVCRT** (not **UCRT**). Linking with a **UCRT** MinGW-w64 toolchain (such
> as MSYS2 `ucrt64` or newer GCC 15+ UCRT distributions, including
> `windows-latest` `C:/mingw64`) fails with undefined references to `_setjmp`
> and `__imp___argc`. Always use an **MSVCRT** MinGW-w64 toolchain (for
> example, MSYS2 `mingw64` or Debian `gcc-mingw-w64-x86-64`).

> [!NOTE]
> Open Watcom (`-wat` / `wmake`), DOS32, and Windows 95/98/ME are no longer
> supported in Euphoria MT 1.0.0.

---

## Quick Start

```bash
# Linux
euc demo/allsorts.ex
./allsorts

# Windows (console executable)
euc -con demo\allsorts.ex
allsorts.exe
```

By default, `euc` writes generated C files into a temporary build directory,
compiles and links them, emits the final binary in the current directory, and
cleans up the temporary directory. Pass `-keep`, `-build-dir <dir>`, or
`-makefile` to inspect or customize the generated C build.

---

## Command-Line Options

### Target & Compiler Selection

| Option | Description |
| :--- | :--- |
| `-arch <name>` | Target architecture: `X86`, `X86_64`, `ARM`, `ARM64` (default: translator's own architecture) |
| `-plat <platform>` | Target platform: `LINUX`, `WINDOWS`, `FREEBSD`, `OSX`, `NETBSD`, `OPENBSD` |
| `-gcc` | Select GCC / MinGW-w64 GCC toolchain (default) |
| `-cc-prefix <prefix>` | Cross-compiler prefix (e.g., `i686-w64-mingw32-`, `aarch64-linux-gnu-`) |
| `-com <dir>` | Directory containing `include/euphoria.h` |
| `-cflags <flags>` | Replace default C compiler flags |
| `-extra-cflags <flags>` | Append extra flags to the default C compiler flags |
| `-lflags <flags>` | Replace default linker flags |
| `-extra-lflags <flags>` | Append extra flags to the default linker flags |
| `-lib <file>` | Link against a custom Euphoria runtime archive (e.g., `eu.a` / debug archive) |
| `-lib-pic <file>` | Custom PIC runtime archive used when building shared libraries (`euso.a`) |

> [!NOTE]
> **Idempotent flags:** Passing `-con`, `-arch`, or `-gcc` on the command line
> cleanly overrides or deduplicates matching defaults from `eu.cfg` (last
> occurrence wins).

### Output & Build Control

| Option | Description |
| :--- | :--- |
| `-o <file>` | Output executable or shared-library filename |
| `-con` | *(Windows only)* Build a console executable instead of a GUI executable |
| `-dll` / `-so` | Build a shared library (`.dll` on Windows, `.so` on Linux) |
| `-build-dir <dir>` | Place translated C sources and object files in `<dir>` |
| `-keep` | Preserve generated C and object files after linking |
| `-makefile` | Emit a GNU Makefile instead of compiling directly |
| `-makefile-partial` | Emit a partial Makefile fragment for integration into larger builds |
| `-nobuild` | Generate C files without compiling or writing a build file |
| `-force-build` | Force rebuilding even when outputs appear up to date |
| `-debug` | Emit C debug symbols and runtime diagnostics for use with `gdb`/`lldb` |
| `-maxsize <n>` | Maximum number of C statements per generated `.c` file before splitting |
| `-rc-file <file.rc>` | *(Windows only)* Compile and link a Windows resource file (icon, version info, manifest) |
| `-stack <bytes>` | Set stack size reservation |
| `-silent` | Suppress status messages |
| `-verbose` | Print detailed translation and compilation steps |

### Common Shared Flags (with `eui`)

| Option | Description |
| :--- | :--- |
| `-batch` | Never prompt for `"Press Enter"` on error (always use in CI / Windows automation) |
| `-c <file>` | Load an explicit `eu.cfg` file (relative `-i` paths resolve relative to `<file>`) |
| `-d <word>` | Define an `ifdef` symbol (e.g., `-d RELEASE`) |
| `-i <dir>` | Add an include search path |
| `-json` / `--json` | Emit structured JSON Lines diagnostics on `stderr` |
| `-no-exerr` / `--no-exerr` | Suppress writing `ex.err` |
| `-strict` | Enable all warnings, overriding `without warning` |
| `-test` | Parse/validate only without generating C or executing |
| `-w <name>` / `-x <name>` | Enable / suppress specific warnings |
| `-wf <file>` | Redirect warnings to a file |
| `-version` / `-copyright` | Print version (`Euphoria MT 1.0.0`) or copyright notice |

### Cross-Compiling Example

```bash
# Cross-compile a Windows x64 console binary from Linux
euc -plat WINDOWS -arch X86_64 -con -cc-prefix x86_64-w64-mingw32- myapp.ex

# Cross-compile for ARM64 Linux from x86_64 Linux
euc -plat LINUX -arch ARM64 -cc-prefix aarch64-linux-gnu- myapp.ex
```

---

## Building Shared Libraries (`-dll` / `-so`)

Pass `-dll` or `-so` to compile Euphoria routines into a native shared library
loadable from Euphoria (`open_dll()`, `define_c_func()`, `define_c_proc()`)
or external languages:

```bash
euc -so mylib.e
```

Only routines marked `global`, `public`, or `export` are exported. Top-level
statements execute automatically when the library is loaded via `open_dll()`.

When exchanging Euphoria values with a Euphoria-compiled shared library, use
the constants from `std/dll.e`:

```euphoria
-- Euphoria object types for translated shared libraries
constant
    E_INTEGER  = #06000004,
    E_ATOM     = #07000004,
    E_SEQUENCE = #08000004,
    E_OBJECT   = #09000004
```

> [!NOTE]
> GCC prefixes exported C symbols with a file-index prefix (such as `_0foo`
> or `_1foo`) to avoid collisions. Inspect the generated `.c` file with `-keep`
> if you need the exact exported symbol name.

---

## Windows Resource Files (`-rc-file`)

On Windows, `euc -rc-file myapp.rc myapp.ex` invokes `windres` with the
`SRCDIR` macro pointing to your source directory so you can embed icons,
version metadata, and application manifests:

```rc
myapp ICON SRCDIR\myapp.ico
```

```rc
1 VERSIONINFO
FILEVERSION 1,0,0,0
PRODUCTVERSION 1,0,0,0
BEGIN
  BLOCK "StringFileInfo"
  BEGIN
    BLOCK "040904B0"
    BEGIN
      VALUE "ProductName",     "My Application\0"
      VALUE "ProductVersion",  "1.0.0\0"
      VALUE "OriginalFilename","myapp.exe\0"
    END
  END
  BLOCK "VarFileInfo"
  BEGIN
    VALUE "Translation", 0x409, 1200
  END
END
```

---

## Interpreter vs. Translator Differences

`eui` and `euc` share the same parser, so syntax and scope errors match.
However, for maximum native performance, **release builds of `euc` omit most
runtime safety checks** (subscript bounds, uninitialized reads, type checks,
and hardware integer divide-by-zero checks).

> [!IMPORTANT]
> Always debug with `eui` first (with `type_check` enabled). If a bug appears
> only in translated code:
> 1. Rebuild with `euc -debug` and inspect under `gdb` (or `TSan`/`ASan` on Linux).
> 2. Or add `with trace` + `trace(3)` to log the last 500 statements into
>    `ctrace.out`.
> 3. In `std/try.e` / `THREAD_CRASH_ISOLATE` workers, `RTFatal` and `crash()`
>    are always caught; hardware `SIGFPE` or out-of-bounds memory faults occur
>    in non-`-debug` `euc` builds.

Other tips:

- **Native stack size:** Unlike `eui`'s dynamically growing call stack, C
  binaries use the OS thread stack. Use `-lflags` (for example,
  `-Wl,--stack,16777216` on MinGW-w64) if you have very deep recursion.
- **Optimization:** GCC defaults to `-O2`; pass `-extra-cflags -O3` for
  aggressive inlining of small routines.
- **32-bit Windows (`windows-x86`) FFI:** Prefix `cdecl` C function names with
  `'+'` in `define_c_func()`, `define_c_proc()`, and `call_back({'+', rid})`.
- **Huge single routines:** `euc` splits large files across multiple `.c`
  files automatically (`-maxsize`), but will not split a single giant routine;
  decompose very large routines into helpers if GCC hits memory or optimizer
  limits.
- **Dead-code elimination:** `euc` strips unused routines (including unused
  standard library code) transitively to keep binaries lean.

## See Also

- [Native Multithreading](threading.md)
- [Migrating from OpenEuphoria 4.x](migration_from_oe4.md)
- [Shrouding and Binding](binding.md)
- [Performance Guide](performance.md)
- [Platform Notes](platform.md)
