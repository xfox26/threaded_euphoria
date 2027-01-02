# Using Euphoria MT

This page covers running programs, editing code with `eumt-lsp` or `edx`, packaging executables, and the complete command-line reference for `eui`, `euc`, and `eub`.

## Quick Start

### Hello, World

```euphoria
puts(1, "Hello, World!\n")
```

Run it directly with the interpreter:

```bash
eui hello.ex
```

Output:

```text
Hello, World!
```

### Try a Multithreading Demo

Run any of the progressive multithreading demos in `demo/threads/`:

```bash
eui demo/threads/01_hello_threads.ex
eui demo/threads/03_channels_pipeline.ex
```

### Common Things to Explore

- **Run demos:** Execute examples under `demo/` (including `demo/threads/`, `demo/net/`, and `demo/bench/`).
- **Trace execution:** Add `with trace` and `trace(1)` at the top of a script to step through code interactively. See [Debugging & Tracing](../guides/debugging.md).
- **Write a one-liner file:** A Euphoria program can be as short as `? 2 + 2`.
- **Visit the ecosystem:** Check [euphoriamt.org](https://euphoriamt.org), [docs.euphoriamt.org](https://docs.euphoriamt.org), and [archive.euphoriamt.org](https://archive.euphoriamt.org). Report bugs on [GitHub Issues](https://github.com/xfox26/EuphoriaMT/issues).

## Running Programs

Invoke the interpreter followed by your source file and optional program arguments:

```bash
eui [switches] myprog.ex [program args...]
```

| Executable | Purpose |
| :--- | :--- |
| `eui` | General console interpreter on Linux and Windows. |
| `euiw` | Console-less Windows interpreter for GUI applications. |

Read program arguments inside Euphoria using `command_line()`.

By convention:

- `.ex` — console programs
- `.exw` — GUI programs (not limited to Windows)
- `.e` — include/library files

Standard input and output redirection work as expected:

```bash
eui filesort.ex < raw.txt > sorted.txt
```

### Unix Shebang Scripts

On Linux and other Unix-like systems, add a shebang line (with LF `\n` endings, not CRLF `\r\n`):

```euphoria
#!/usr/bin/env eui

procedure main()
    ? 2 + 2
end procedure

main()
```

Make the script executable and run it directly:

```bash
chmod +x foo.ex
./foo.ex
```

For shrouded `.il` bytecode files, invoke `eub` instead of `eui`.

### Running Under Windows

> [!WARNING]
> **Windows `/` path pitfall:** On Windows, `eui.exe` and `euc.exe` treat any argument starting with `/` as a **command-line switch**, not a file path. When invoking Windows binaries from WSL2 or Git Bash, always pass relative paths (for example, `cd /tmp && ./eui.exe -batch foo.ex`) instead of Linux absolute paths like `/tmp/foo.ex`.

> [!IMPORTANT]
> **Always pass `-batch` in automation:** Without `-batch`, Windows Euphoria pauses with a `"press any key and window will close ..."` prompt on errors, hanging CI jobs and non-interactive scripts. Always invoke `eui.exe -batch` / `euc.exe -batch` (and redirect stdin from `NUL` or `/dev/null`).

## Editing Programs

Any plain-text editor works for Euphoria source code, and two first-party options are available:

- **`eumt-lsp` (recommended for modern IDEs):** Full Language Server Protocol support with hover docs, completion, signature help, go-to-definition, and real-time diagnostics powered by `eui -test --json` and `eui --dump-builtins`. See the [Language Server & IDE (`eumt-lsp`) guide](../tools/eumt_lsp.md).
- **`edx` (built-in terminal editor):** A lightweight, syntax-colored editor written in Euphoria. Run `edx filename.ex`, or run `edx` with no arguments right after a failure to jump directly to the error file and line recorded in `ex.err`. Press `Esc` for menus (`Esc q` quits, `Esc h` opens help).

## Distributing Programs

Euphoria MT offers four distribution options:

1. **Interpreted:** Ship `eui` along with your `.ex`/`.e` source files.
2. **Shrouded:** Run `eushroud` to compile your program and all includes into a single `.il` bytecode file executed by `eub`.
3. **Bound:** Run `eubind` to attach your shrouded `.il` program directly to the `eub` (or `eubw`) backend, producing a standalone executable. See [Binding & Shrouding](../guides/binding.md).
4. **Translated & Compiled:** Run `euc` to translate Euphoria source into C and compile a fast standalone native executable or shared library (`.so` / `.dll`) with GCC / MinGW-w64. See [Euphoria to C Translator (`euc`)](../guides/translator.md).

## Command-Line Switches

Switches are case-insensitive (`-i` and `-I` are equivalent). Place them **before** the source filename.

In the table below, scope indicates which tool accepts the switch: `all` (`eui`, `euc`, `eubind`/`eushroud`), `interpreter` (`eui`), or `translator` (`euc`).

| Switch | Scope | Description |
| :--- | :--- | :--- |
| `-batch` | all | Suppresses the "Press Enter" pause on errors/warnings and exits with status `1` on error, `0` on success. Equivalent to `with batch`. |
| `-c config_file` | all | Loads an additional `eu.cfg` configuration file. Relative `-i`, `-c`, `-eudir`, `-lib`, and `-lib-pic` paths inside it resolve relative to that config file's directory. |
| `-com dir` | translator | Overrides the directory containing `include/euphoria.h` for the C compiler (normally auto-detected). |
| `-con` | translator | Windows only: builds a console application instead of the default windowed GUI application. |
| `-copyright` | all | Displays the copyright banner. |
| `-d word` | all | Defines a symbol for parse-time `ifdef` checks. Equivalent to `with define word`. |
| `-debug` | translator | Enables debug symbols/checks in translated C code. |
| `--debugger lib` | interpreter | Loads an external debugger shared library (`.dll` / `.so`) instead of the built-in debugger. |
| `-dll`, `-so` | translator | Compiles translated code into a shared library (`.dll`, `.so`, or `.dylib`). |
| `-dump-builtins`, `--dump-builtins` | all | Prints a deterministic JSON manifest to `STDOUT` (`keywords`, `contextual_keywords`, `types`, `builtins` with arity/defaults, and `stdlib_concurrency` symbols) and exits `0`. Used by `eumt-lsp`, IDEs, and highlighters. |
| `-eudir dir` | all | Overrides the `EUDIR` environment variable if used. |
| `-gcc path` / `-cc-prefix prefix` | translator | Selects a specific GCC binary or cross-compiler prefix. |
| `-h`, `--help`, `-?` | all | Displays the list of command-line switches. |
| `-i include_path` | all | Adds an extra include search directory. Inside an `eu.cfg` file, relative `-i` paths resolve relative to that `eu.cfg` file's directory. |
| `-json`, `--json` | all | Emits compile-time errors, warnings, and interpreted runtime errors as UTF-8 JSON Lines (`severity`, `kind`, `code`, `file`, `line`, `column`, `message`, `stack`) on `STDERR`. Preserves `ex.err` unless combined with `-test` or `-no-exerr`. |
| `-lib file` | translator | Specifies the static runtime library (`eu.a`) for executables. |
| `-lib-pic file` | translator | Specifies the position-independent runtime library (`euso.a`) for shared libraries (`-dll` / `-so`). |
| `-no-exerr`, `--no-exerr` | all | Suppresses creation of `ex.err` on both compile-time and runtime errors. |
| `-plat word` | translator | Target platform for translation (`LINUX`, `WINDOWS`, `FREEBSD`, `NETBSD`, `OPENBSD`, `OSX`). |
| `-strict` | all | Enables all warnings, overriding source-level `with`/`without warning` directives (except `without warning strict`). |
| `-test` | all | Parses and validates code only, printing errors/warnings to `STDERR` without creating `ex.err`. Suppresses "Press Enter"; exits `0` on success, `1` on error. Combine with `--json` for CI and LSP checks. |
| `-trace-lines n` | all | Maximum lines written to `ctrace.out` under `trace(3)` (default: `500`). |
| `-version`, `-v` | all | Displays the Euphoria MT version string. |
| `-w name` | all | Resets or adds (`+name`) enabled warnings. See [Top-Level Statements](../language/top_level.md#with--without-warning). |
| `-wf file_name` | all | Writes warnings to `file_name` instead of `STDERR` (created only if warnings occur). |
| `-x name` | all | Disables specific warnings (opposite of `-w`). |

> [!TIP]
> **IDE & CI diagnostics:** Run `eui -test --json myprog.ex` for zero-side-effect, machine-readable syntax checking without generating an `ex.err` file.

Scalar (non-repeatable) switches such as `-con`, `-arch`, and `-gcc` follow **last-occurrence-wins** semantics: flags on the command line override defaults from `eu.cfg`, and repeating a scalar flag uses its last value.

## Diagnostic Environment Variables

Both the interpreter (`eui`) and translated executables (`euc`) honor these environment variables at runtime:

| Variable | Effect |
| :--- | :--- |
| `EX_ERR_JSON=1` | Enables UTF-8 JSON Lines diagnostics on `STDERR` (equivalent to `--json`). |
| `EX_NO_EXERR=1` | Suppresses writing `ex.err` on errors (equivalent to `--no-exerr`). |

```bash
EX_ERR_JSON=1 EX_NO_EXERR=1 eui -batch myprog.ex
```

## Include File Search Order

When resolving a relative `include` path, Euphoria MT searches in this order:

1. The directory containing the current source file.
2. The directory containing the main entry-point file.
3. Paths added with `-i` (from the command line and `eu.cfg` files, with relative `-i` paths inside `eu.cfg` resolved relative to that `eu.cfg` file's directory).
4. Paths listed in the `EUINC` environment variable (if set).
5. `<eu_root>/include` (resolved automatically relative to the executable, or via `EUDIR` if overridden).
