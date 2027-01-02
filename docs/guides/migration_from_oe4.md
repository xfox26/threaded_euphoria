# Migrating from OpenEuphoria 4.x to Euphoria MT 1.0.0

**Euphoria MT 1.0.0** is an independent, natively multithreaded descendant of
OpenEuphoria. It preserves familiar Euphoria syntax and semantics while
modernizing concurrency, networking, CLI tooling, and documentation.

> [!NOTE]
> Euphoria MT does **not** guarantee unmodified execution of every legacy
> Euphoria program. Its goal is minimal migration friction while prioritizing
> native multithreading, correctness, performance, and security.

---

## 1. Version & `ifdef` Symbols

Replace legacy `EU4_2` checks with Euphoria MT SemVer symbols:

| Legacy OpenEuphoria 4.x | Euphoria MT 1.0.0 |
| :--- | :--- |
| `ifdef EU4_2 then` | `ifdef EUMT then` |
| Version major check | `ifdef EUMT_1 then` |
| Version major.minor check | `ifdef EUMT_1_0 then` |
| Exact version check | `ifdef EUMT_1_0_0 then` |

In `euphoria/info.e`:

- `version_major()` returns `1`
- `version_minor()` returns `0`
- `version_patch()` returns `0`
- `version_tag()` returns `"v1.0.0"`

```euphoria
ifdef EUMT then
    include std/thread.e
elsedef
    crash("This program requires Euphoria MT 1.0.0 or newer.")
end ifdef
```

---

## 2. Direct Return-Value Discard

In Euphoria MT, you can call a **function** as a standalone statement to
discard its return value directly — the old dummy-assignment idiom is no longer
required:

```euphoria
-- Legacy OpenEuphoria 4.x
{} = printf_or_custom_func()
object ignored = chan_send(ch, value)

-- Euphoria MT 1.0.0
custom_func()
chan_send(ch, value)
```

> [!TIP]
> You can still assign the return value when you need to inspect status codes
> (for example, `CHAN_CLOSED` from `chan_send()` or `{JOIN_OK, value}` from
> `thread_join()`).

---

## 3. Standard Library Upgrades

| Legacy Module | Modern Replacement | Why Migrate |
| :--- | :--- | :--- |
| `std/socket.e` (`namespace sockets`) | **`std/net/socket.e`** (`namespace socket`) | Thread-safe dual-stack IPv4/IPv6 sockets with `M_SOCK_GETADDRINFO` |
| `std/map.e` (when shared across threads) | **`std/syncmap.e`** (`namespace syncmap`) | Sharded thread-safe map aligned with `std/map.e` names (`include std/syncmap.e as map`) |
| `std/pipeio.e` (manual bidirectional pipes) | **`std/process.e`** | Deadlock-free `process_run()` using two reader threads + `cancel_token` |
| Platform-specific `fcntl`/`_setmode` calls | **`std/io.e:set_binary_mode()`** | Portable binary-safe `STDIN`/`STDOUT` mode for RPC/LSP/pipes |

> [!WARNING]
> `std/socket.e` is marked **deprecated** in Euphoria MT 1.0.0. Migrate new and
> maintained code to `std/net/socket.e`.

```euphoria
-- Low-friction map migration for concurrent code
include std/syncmap.e as map

atom cache = map:new()
map:put(cache, "answer", 42)
integer v = map:get(cache, "answer", 0)
```

---

## 4. Modern CLI Tooling & `eu.cfg`

Euphoria MT adds IDE/CI-friendly switches to `eui` and `euc`:

| Flag | Tool(s) | Purpose |
| :--- | :--- | :--- |
| `-json` / `--json` | `eui`, `euc` | Emit structured UTF-8 JSON Lines diagnostics on `stderr` |
| `-no-exerr` / `--no-exerr` | `eui`, `euc` | Suppress creating `ex.err` (automatic with `eui -test`) |
| `-dump-builtins` / `--dump-builtins` | `eui`, `euc` | Dump deterministic JSON metadata of keywords, types, and built-ins (`"product": "Euphoria MT"`) |
| `-batch` | `eui`, `euc` | Never wait for `"Press Enter"` on error (essential for CI and Windows automation) |

Additional improvements:

- **Idempotent `euc` flags:** passing `-con`, `-arch`, or `-gcc` on the command
  line cleanly overrides or deduplicates defaults from `eu.cfg` (last wins).
- **Relative `-i` in `eu.cfg`:** relative include paths inside `eu.cfg` resolve
  portably relative to the `eu.cfg` file location rather than relying on
  hardcoded absolute paths or `EUDIR`.
- **Zero-config portable archives:** extract and run `eui`/`euc`/`eubind` with
  no `EUDIR` or setup script required.

---

## 5. Compiler & Platform Changes (Windows MSVCRT vs. UCRT)

**Open Watcom**, **DOS32**, and **Windows 95/98/ME** are no longer supported.
All platforms use **GCC** (Linux) or **MinGW-w64 GCC** (Windows).

> [!WARNING]
> **Windows CRT requirement (`MSVCRT`):** Prebuilt `windows-x64` and
> `windows-x86` `bin/eu.a` runtime archives in Euphoria MT 1.0.0 target
> **MSVCRT** (not **UCRT**). Linking with a UCRT MinGW-w64 toolchain (such as
> MSYS2 `ucrt64` or newer GCC 15+ UCRT distributions) fails with undefined
> references to `_setjmp` and `__imp___argc`. Use an **MSVCRT** MinGW-w64
> toolchain (for example, MSYS2 `mingw64` or Debian `gcc-mingw-w64-x86-64`).

Supported platforms: `linux-x64`, `linux-x86`, `linux-arm64`, `linux-arm`
(`armhf`), `windows-x64`, and `windows-x86`.

---

## 6. Documentation Tooling Migration

Legacy **Creole** markup (double-hash inline code, XML-style code tags,
double-bracket links, triple-brace verbatim blocks, and double-backslash line
breaks), **`eudoc`**, and **`creole`** have been replaced by **100% GitHub
Flavored Markdown (`--**` docstrings)** built by the zero-dependency Python
generator [`tools/build_docs.py`](../tools/docs_generator.md):

- Module headers use `--****` with `# Title` and metadata bullets.
- Declarations use `--**` immediately above the declaration (**zero blank lines**).
- Warnings/tips use GFM alerts (`> [!WARNING]`, `> [!TIP]`, `> [!NOTE]`).
- Built-ins stay documented with `-- <built-in> ...` immediately below `--**`.

See [Documentation Generator](../tools/docs_generator.md) and
[`docs/DOC_STYLE_GUIDE.md`](../DOC_STYLE_GUIDE.md).

---

## 7. Quick Migration Checklist

1. Replace `ifdef EU4_2` with `ifdef EUMT` (or `EUMT_1_0_0`).
2. Replace `std/socket.e` (`sockets:`) with `std/net/socket.e` (`socket:`).
3. Replace shared `std/map.e` usage across threads with `std/syncmap.e`.
4. Replace manual `std/pipeio.e` subprocess wrappers with `std/process.e`.
5. Use `std/io.e:set_binary_mode()` for binary `STDIN`/`STDOUT` on Windows.
6. Remove hardcoded `EUDIR` assumptions and Open Watcom (`-wat` / `wmake`) scripts.
7. On Windows, ensure your MinGW-w64 GCC targets **MSVCRT** (not UCRT).
8. Remove legacy `{} = func()` discards where readability improves.
9. Run `eui -batch -test -strict your_app.ex` and check for warnings.
10. Convert legacy Creole doc comments to `--**` Markdown for `eumt-lsp` and `tools/build_docs.py`.
