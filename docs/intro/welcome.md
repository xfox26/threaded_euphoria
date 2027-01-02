# Welcome to Euphoria MT

Welcome to **Euphoria MT 1.0.0** — a fast, simple, dynamic, and natively multithreaded programming language evolved from [OpenEuphoria](https://openeuphoria.org).

Euphoria MT combines a tiny, consistent language design with an optimizing C translator and true 1:1 OS-level parallel multithreading across Linux and Windows.

## Why Euphoria MT?

- **Simple & Flexible:** A remarkably compact syntax built around just two fundamental data types (`atom` and `sequence`) and two helper types (`integer` and `object`).
- **Dynamic & Safe:** Sequences grow and shrink automatically with copy-on-write (COW) value semantics. Runtime checks catch out-of-bounds subscripts, uninitialized variables, and type errors with clear English diagnostics and full stack tracebacks.
- **Native Multithreading:** True 1:1 OS threads (`pthreads` on Linux, Win32 `SRWLOCK` / `CONDITION_VARIABLE` on Windows) with isolated per-thread heaps and module globals, mailboxes, Go-style channels with `chan_select()`, mutexes, condition variables, zero-copy frozen sequences, reusable thread pools, and isolated error handling via `std/try.e`. See the [Native Multithreading Guide](../guides/threading.md).
- **Fast Interpreter & Optimizing Translator:** Run scripts directly with `eui`, or compile them into fast standalone native executables and shared libraries with the Euphoria-to-C Translator (`euc`).
- **Hybrid Concurrency:** Combine OS threads with Euphoria's classic cooperative multitasking (`task_*` API) inside any thread.
- **Portable Across 6 Official Platforms:** Prebuilt zero-config archives ship for `linux-x64`, `linux-x86`, `linux-arm64`, `linux-arm`, `windows-x64`, and `windows-x86`.
- **Generic by Design:** Routines naturally operate on any combination of numbers, strings, and nested sequences without boilerplate templates or class hierarchies.
- **Free & Open Source:** Licensed under a permissive MIT-style license for personal and commercial use with royalty-free standalone executables. See [Licensing](licensing.md).

## A First Taste: Merge Sort

The example below sorts integers, floats, or strings with a single generic routine:

```euphoria
include std/console.e

function merge_sort(sequence x)
    integer n = length(x)
    if n <= 1 then
        return x
    end if

    integer mid = floor(n / 2)
    sequence a = merge_sort(x[1..mid])
    sequence b = merge_sort(x[mid + 1..n])

    sequence merged = {}
    while length(a) > 0 and length(b) > 0 do
        if compare(a[1], b[1]) < 0 then
            merged = append(merged, a[1])
            a = a[2..$]
        else
            merged = append(merged, b[1])
            b = b[2..$]
        end if
    end while

    return merged & a & b
end function

procedure print_sorted_list()
    sequence original_list = {19, 10, 23, 41, 84, 55, 98, 67, 76, 32}
    sequence sorted_list = merge_sort(original_list)
    for i = 1 to length(sorted_list) do
        display("Number [] was at position [:2], now at [:2]",
            {sorted_list[i], find(sorted_list[i], original_list), i})
    end for
end procedure

print_sorted_list()
```

## Core Concepts: Atoms and Sequences

Euphoria uses just two foundational types and two convenient aliases/subtypes:

- **`atom`** — A single numeric value (either an integer or an IEEE 754 floating-point number).
- **`sequence`** — An ordered, 1-based list of zero or more `object` elements (atoms or nested sequences).
- **`object`** — A variant type that can hold either an `atom` or a `sequence`.
- **`integer`** — A fast subtype of `atom` holding signed integers within the platform's immediate word range (31-bit signed on 32-bit platforms, 63-bit signed on 64-bit platforms).

This minimal model eliminates the sharp edges of fixed arrays, raw pointers, and separate string/list/tuple hierarchies while supporting optional static and user-defined runtime type checking.

## Toolchain Overview

Euphoria MT ships with an integrated suite of tools:

| Tool | Purpose |
| :--- | :--- |
| `eui` / `euiw` | Execute programs directly from source (edit-run workflow). On Windows, `euiw` runs without a console window for GUI apps. |
| `euc` | Translate Euphoria source to C and compile fast standalone executables or shared libraries (`.so` / `.dll`) using GCC / MinGW-w64. |
| `eubind` / `eushroud` | Package programs into bound standalone executables or compact `.il` intermediate bytecode files. |
| `eutest` / `eucoverage` | Built-in unit testing and code coverage tools. See [Unit Testing](../tools/eutest.md) and [Code Coverage](../tools/eucoverage.md). |
| `eumt-lsp` | Language Server Protocol support for modern editors and IDEs. See [Language Server & IDE](../tools/eumt_lsp.md). |
| `edx` | Lightweight, syntax-colored terminal editor written in Euphoria. |

## Supported Platforms

Euphoria MT 1.0.0 provides prebuilt zero-config portable archives for **6 official platforms** — no mandatory installer or `EUDIR` environment variable is required:

- **Linux:** `linux-x64`, `linux-x86`, `linux-arm64`, and `linux-arm` (system GCC needed only for `euc`).
- **Windows:** `windows-x64` and `windows-x86` (MinGW-w64 GCC targeting `msvcrt` with `win32` threads needed only for `euc`).

> [!NOTE]
> Legacy platforms (**DOS**, **Windows 95/98/ME**, and **Open Watcom**) are no longer supported in Euphoria MT.

## Compatibility Policy

Euphoria MT 1.0.0 is an independent evolution of OpenEuphoria. Legacy OpenEuphoria 4.x programs are not guaranteed to run unmodified, though migration friction is kept low. See [Migrating from OpenEuphoria 4.x](../guides/migration_from_oe4.md) for a step-by-step checklist.

For conditional compilation, use the predefined symbols `EUMT`, `EUMT_1`, `EUMT_1_0`, and `EUMT_1_0_0` (replacing legacy `EU4_2`).

## Manual Conventions

- On Windows, `eui.exe` opens a console window while `euiw.exe` runs without a console for GUI applications. Throughout this manual, `eui` refers to the interpreter on any platform.
- `WINDOWS` refers to supported Microsoft Windows versions; `LINUX` and `UNIX` refer to Linux and Unix-like operating systems.
- Windows accepts both `\` and `/` as path separators inside Euphoria source code, though leading `/` arguments on the Windows command line are parsed as CLI switches (see [Using Euphoria MT](using.md)).
- Keywords, types, and code snippets appear in `monospace`, and complete listings are syntax-highlighted:

```euphoria
for i = 1 to 10 do
    ? i
end for
-- line comment
```

## Discover Euphoria MT

- **Website:** [euphoriamt.org](https://euphoriamt.org)
- **Documentation:** [docs.euphoriamt.org](https://docs.euphoriamt.org)
- **Package & Community Archive:** [archive.euphoriamt.org](https://archive.euphoriamt.org)
- **Source Code & Releases:** [github.com/xfox26/EuphoriaMT](https://github.com/xfox26/EuphoriaMT)

> [!TIP]
> New to Euphoria MT? Continue to [Installing Euphoria MT](installing.md), then walk through [Using Euphoria MT](using.md) and the progressive demos in `demo/threads/`.

## Disclaimer

Euphoria MT is provided "as is" without warranty of any kind. In no event shall the authors or contributors be held liable for any damages arising from the use of, or inability to use, this software.
