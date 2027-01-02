# Platform Notes

## Supported Platforms

**Euphoria MT 1.0.0** actively builds, tests, and ships zero-config archives
for **6 platforms**:

| Platform Slug | OS | Architecture | C Toolchain |
| :--- | :--- | :--- | :--- |
| `linux-x64` | Linux | x86-64 (64-bit) | GCC |
| `linux-x86` | Linux | x86 (32-bit) | GCC (`-m32`) |
| `linux-arm64` | Linux | AArch64 (64-bit) | `aarch64-linux-gnu-gcc` |
| `linux-arm` | Linux | ARMv7 hard-float (`armhf`) | `arm-linux-gnueabihf-gcc` |
| `windows-x64` | Windows | x86-64 (64-bit) | MinGW-w64 GCC (`msvcrt`) |
| `windows-x86` | Windows | x86 (32-bit) | MinGW-w64 GCC (`msvcrt`) |

> [!NOTE]
> DOS32, Open Watcom, and Windows 95/98/ME are no longer supported. FreeBSD,
> NetBSD, OpenBSD, and macOS `ifdef` constants remain recognized by the
> frontend for source portability, though official binary releases focus on
> Linux and Windows.

---

## Common File Extensions

| Extension | Purpose |
| :--- | :--- |
| `.e` | Euphoria include/library file |
| `.ew` | Windows/GUI-specific include file (convention) |
| `.ex` | Main program file |
| `.exw` | Windows-specific main program file (convention) |
| `.exu` | Unix/Linux-specific main program file (convention) |
| `.eup` | Embedded Euphoria template (supported by `eu-web` and `eumt-lsp`) |

---

## Detecting Platforms at Parse Time vs. Runtime

### Parse-Time (`ifdef`)

Use `ifdef` for zero-overhead conditional compilation (including top-level
declarations and platform-specific `include` statements):

```euphoria
ifdef WINDOWS then
    public constant SLASH = '\\'
    public constant EOLSEP = "\r\n"
    public constant PATHSEP = ';'
    public constant NULLDEVICE = "NUL:"
    public constant SHARED_LIB_EXT = "dll"
elsifdef UNIX then
    public constant SLASH = '/'
    public constant EOLSEP = "\n"
    public constant PATHSEP = ':'
    public constant NULLDEVICE = "/dev/null"
    ifdef OSX then
        public constant SHARED_LIB_EXT = "dylib"
    elsedef
        public constant SHARED_LIB_EXT = "so"
    end ifdef
end ifdef
```

> [!WARNING]
> Branches skipped by `ifdef` are **not** syntax-checked on other platforms,
> and misspelled symbols (such as `TRASHOS`) produce no error. Test
> platform-specific code paths on every target OS or use runtime `platform()`.

### Runtime (`platform()`)

```euphoria
switch platform() do
    case WINDOWS then
        -- Windows code
    case LINUX then
        -- Linux code
    case else
        crash("Unsupported platform")
end switch
```

Version guards in Euphoria MT 1.0.0:

```euphoria
ifdef EUMT then
    -- Running under Euphoria MT (also EUMT_1, EUMT_1_0, EUMT_1_0_0)
end ifdef
```

---

## Windows Specifics

- **Console vs. GUI executables:** Use `eui.exe` to run in the current console.
  `euc` produces a GUI executable by default unless you pass **`-con`**.
- **Automated runs (`-batch`):** Always pass `-batch` (and redirect stdin from
  `</dev/null` in WSL2/CI scripts) so errors exit immediately instead of pausing
  with `"press any key and window will close ..."`.
- **Binary stdio:** Call `std/io.e:set_binary_mode()` when reading/writing
  binary protocols (JSON-RPC, pipes, images) on `STDIN` or `STDOUT`.
- **Windows CRT (`MSVCRT`):** Prebuilt `bin/eu.a` targets **MSVCRT**, not
  **UCRT**. See [Euphoria to C Translator](translator.md) for toolchain notes.
- **32-bit `cdecl` calling convention:** On `windows-x86`, prefix `cdecl` C
  functions and callbacks with `'+'` (e.g., `define_c_func(lib, "+foo", ...)`,
  `call_back({'+', rid})`).
- **64-bit `C_SIZE_T` note:** Always double-check pointer-sized C struct fields
  and return types when targeting both `windows-x64` (LLP64: `long` is 32-bit)
  and `linux-x64` (LP64: `long` is 64-bit).

---

## Linux Specifics

- **Path separators:** Use `/` (or `SLASH` from `std/filesys.e`). Prefer
  portable stdlib routines (`filesys:create_directory()`,
  `filesys:delete_file()`) over shell commands (`rm`, `DEL`, `mv`, `MOVE`).
- **Line endings:** Enter is `10` (`\n`) on Linux vs. `13` (`\r`) / `\r\n` on Windows.
- **Zero-config shared libraries:** For relative library names, `open_dll()`
  automatically checks `<eu_root>/lib/<name>` next to the running binary
  (`/proc/self/exe` on Linux, `GetModuleFileName` on Windows) before falling
  back to the OS dynamic loader — no `LD_LIBRARY_PATH` required for bundled
  extensions.
- **ARM64 & ARMv7 (`armhf`):** Euphoria MT 1.0.0 supports lossless ARM64
  `binary128` (`F16B`) serialization and includes a native ARMv7 (`armhf`)
  `call_back()` trampoline.

> [!NOTE]
> Floating-point precision differs between x86/x64 (x87 80-bit `extended` /
> `double`) and ARM64 (IEEE-754 `binary64` / `binary128`). Prefer tolerant
> comparisons for transcendental math in cross-platform tests.

---

## Interfacing with C Code & Foreign-Thread Callbacks

All FFI primitives (`open_dll()`, `define_c_func()`, `define_c_proc()`,
`define_c_var()`, `c_func()`, `c_proc()`, `call_back()`) are thread-safe in
Euphoria MT:

```euphoria
include std/dll.e

atom user32 = open_dll("user32.dll")
integer LoadIcon = define_c_func(user32, "LoadIconA", {C_POINTER, C_INT}, C_INT)
atom icon = c_func(LoadIcon, {NULL, IDI_APPLICATION})
```

For callbacks (`call_back()`):

- Pass the `routine_id()` of a Euphoria **function** (0–9 atom parameters).
- On `windows-x86`, use `call_back({'+', rid})` for `__cdecl` callbacks (plain
  `call_back(rid)` is `__stdcall`).
- If an external C library invokes a Euphoria callback from a **foreign OS
  thread** (created by `pthread_create` or `CreateThread` outside Euphoria),
  Euphoria MT automatically attaches an isolated thread context on first entry
  and cleans it up on thread exit. Publish results back using `chan_send()`,
  `thread_send()`, `shared_*`, or `mutex_*` — never mutate ordinary module
  globals from a foreign-thread callback.

### C Structs & Alignment

Simulate C structs with `allocate()` and typed `peek`/`poke` helpers (or
`std/machine.e`), respecting platform pointer width (`4` bytes on 32-bit, `8`
bytes on 64-bit) and natural field alignment:

```euphoria
constant
    RECT_LEFT   = 0,
    RECT_TOP    = 4,
    RECT_RIGHT  = 8,
    RECT_BOTTOM = 12,
    RECT_SIZEOF = 16

atom rect = allocate(RECT_SIZEOF)
poke4(rect + RECT_LEFT,   10)
poke4(rect + RECT_TOP,    20)
poke4(rect + RECT_RIGHT,  90)
poke4(rect + RECT_BOTTOM, 100)
```

## See Also

- [Euphoria to C Translator](translator.md)
- [Native Multithreading](threading.md)
- [Migrating from OpenEuphoria 4.x](migration_from_oe4.md)
