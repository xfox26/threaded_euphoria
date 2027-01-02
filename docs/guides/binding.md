# Shrouding and Binding

**Euphoria MT** includes two tools for packaging programs as compact
intermediate language (IL) bytecode: **`eushroud`** and **`eubind`**.

---

## The `eushroud` Command

### Synopsis

```text
eushroud [-full_debug] [-list] [-quiet] [-out shrouded_file] filename.ex
```

**`eushroud`** converts a Euphoria program (main file plus all included files)
into a single compact `.il` file. Because the file contains low-level
**Intermediate Language** (IL) instead of raw source statements, it starts
faster and lets you distribute your program without releasing source code.

Shrouded `.il` files are executed using the interpreter backend (**`eub`** on
Linux, **`eub.exe`** or **`eubw.exe`** on Windows):

```bash
# Linux
eub myprog.il

# Windows
eub.exe myprog.il
eubw.exe myprog.il
```

The shrouder automatically removes unused routines, constants, and variables
(including unused items from standard library includes), reducing output size.
Even without source statements, an `.il` file still produces a useful `ex.err`
dump on runtime errors.

### Options

- **`-full_debug`**: Include full variable names and line numbers so `ex.err`
  reports complete diagnostics when a crash occurs. Without this flag, names
  are stripped (`"no-name"`) and only private variables are dumped.
- **`-list`**: Write a `deleted.txt` report listing removed routines and constants.
- **`-quiet`**: Suppress normal progress messages and statistics (errors only).
- **`-out shrouded_file`**: Write output to `shrouded_file`.

> [!NOTE]
> Interactive tracing (`with trace`) is not available on shrouded `.il` files.
> Trace your original source during development, and always keep a backup of
> your source — IL cannot be reversed back into Euphoria code.

On Linux, `eushroud` marks the output file executable and prepends a shebang
line invoking `eub`. You can override that by placing your own `#!` line at the
top of your main source file.

---

## The `eubind` Command

### Synopsis

```text
eubind [-c config-file] [-con] [-copyright] [-eub path-to-backend]
       [-full_debug] [-i dir] [-icon file] [-list] [-quiet]
       [-out executable_file] [-shroud_only] filename.ex
```

`eubind` performs the same shrouding and dead-code stripping as `eushroud`,
then attaches the interpreter backend (`eub`, `eub.exe`, or `eubw.exe`) to
produce a **single standalone executable**. Users do not need Euphoria MT
installed. At startup, the executable performs an integrity check to detect
corruption or tampering.

> [!TIP]
> Bound executables start very quickly and stay compact because they bundle
> IL bytecode rather than compiled C machine code. For maximum CPU throughput,
> compile to native code with [`euc`](translator.md) instead.

### Options

- **`-c config-file`**: Use a specific `eu.cfg` configuration file when binding.
- **`-con`** *(Windows only)*: Create a Windows console executable instead of
  a GUI executable. Console programs inherit the current console window and
  support standard input/output redirection.
- **`-eub path-to-backend`**: Use an explicit backend binary instead of the
  default installed `eub`.
- **`-full_debug`**: Embed full debug symbols for detailed `ex.err` dumps.
- **`-i dir`**: Add a directory to the include search path.
- **`-icon filename[.ico]`** *(Windows only)*: Replace the default application
  icon with a custom `.ico` file (single image, 2238 bytes or less for direct
  patching). A default `euphoria.ico` is shipped with Euphoria MT.
- **`-list`**: Emit `deleted.txt` listing stripped symbols.
- **`-quiet`**: Suppress status messages and statistics.
- **`-out executable_file`**: Specify the output executable filename.
- **`-shroud_only`**: Emit only the `.il` file without combining it with the backend.

> [!WARNING]
> The first two items returned by `command_line()` behave slightly differently
> inside a bound executable. See `command_line()` in the API reference when
> parsing arguments in bound programs.

### I/O Redirection

A bound executable supports standard shell redirection directly:

```bash
myprog < file.in > file.out
```

On Windows, wrapping `eui myprog.ex` inside a `.bat` file does not reliably
forward redirection to the inner interpreter — prefer binding or translating
for command-line tools.

## See Also

- [Euphoria to C Translator (`euc`)](translator.md)
- [Distribution Helper (`eudist`)](../tools/eudist.md)
- [Platform Notes](platform.md)
