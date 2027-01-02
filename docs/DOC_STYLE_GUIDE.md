# Euphoria MT Documentation Style Guide (`--**` Markdown)

This guide defines the canonical documentation format for **Euphoria MT** (`docs/`, `include/**/*.e`, and `demo/`), unified with official Bundle extensions (`eu-ecosystem`) and **`eumt-lsp`**.

---

## 1. Format Policy

- **100% GitHub Flavored Markdown (GFM)** + GitHub Alerts (`> [!NOTE]`, `> [!TIP]`, `> [!IMPORTANT]`, `> [!WARNING]`, `> [!CAUTION]`).
- **Zero Creole markup:** do not use legacy Creole double-hash inline code, XML-style code block tags, double-bracket wiki links, double-slash italics, tilde-dash escapes, `LEVELTOC` directives, `output=` directives, or `= Heading` syntax.
- **100% English** for all files under `docs/`, `include/`, and `demo/`.

---

## 2. Source Docstrings (`include/**/*.e`)

### 2.1 Module Header (`--****`)

Place one module header at the top of each `.e`/`.ew` file, separated by a blank line from `namespace` / `include`:

```euphoria
--****
-- # Native Multithreading
--
-- Native 1:1 OS multithreading with isolated per-thread heaps and globals.
--
-- - **Namespace:** `thread`
-- - **Include:** `include std/thread.e`
-- - **Thread-Safety:** Thread-safe (all primitives synchronize safely across OS threads)
-- - **Platforms:** Linux (`pthreads`), Windows (Win32 `SRWLOCK` / `CONDITION_VARIABLE`)

namespace thread
```

### 2.2 Section Dividers (`--****`)

Use `--****` followed by a `## Section Name` heading to group related constants and routines, followed by a blank line before the next `--**` block:

```euphoria
--****
-- ## Thread Lifecycle and Control
```

> [!NOTE]
> `eumt-lsp` treats `--****` as a section boundary; always separate section headers from routine docblocks with a blank line.

### 2.3 Declaration Docblocks (`--**`)

Place `--**` **immediately above** every `public`, `export`, or `global` `function`, `procedure`, `type`, `constant`, `enum`, or variable — with **ZERO blank lines** between the last comment line and the declaration!

> [!IMPORTANT]
> Zero blank lines ensures `eumt-lsp` attaches every docstring to its symbol for Hover, Completion, and Signature Help.

Standard docblock structure:

```euphoria
--**
-- Create a native OS worker thread running `rid` with `args`.
--
-- Each worker receives an isolated heap and a deep-copied snapshot of the
-- spawning thread's initialized module globals, so standard library modules
-- work safely inside workers without data races.
--
-- **Parameters:**
-- - `rid` (`integer`): `routine_id` of a Euphoria function or procedure.
-- - `args` (`sequence`, default `{}`): Arguments forwarded to `rid`.
-- - `auto_start` (`integer`, default `0`): `0` to start suspended (like `task_create()`),
--   or `1` to start executing immediately.
--
-- **Returns:**
-- `atom` — Positive thread ID assigned to the new worker thread.
--
-- > [!WARNING]
-- > Never pass thread-local handles from `std/map.e`, `std/stack.e`, or `std/eumem.e`
-- > into `args` or return them from a worker. Use pure Euphoria sequences, channels,
-- > or `std/syncmap.e` instead.
--
-- **Example:**
-- ```euphoria
-- include std/thread.e
--
-- function square(integer x)
--     return x * x
-- end function
--
-- atom tid = thread_create(routine_id("square"), {9}, 1)
-- sequence res = thread_join(tid) -- {JOIN_OK, 81}
-- ```
--
-- **See Also:**
-- `thread_start()`, `thread_join()`, `pool_create()`, `std/try.e`, `std/parallel.e`
public function thread_create(integer rid, sequence args = {}, integer auto_start = 0)
```

### 2.4 Built-In Declarations (`-- <built-in>`)

Built-in routines and primitive types stay documented in their thematic `include/std/*.e` (or `include/euphoria/info.e`) file using:

```euphoria
--**
-- Append `x` as the new last element of sequence `target`.
--
-- **Parameters:**
-- - `target` (`sequence`): Sequence to append to.
-- - `x` (`object`): Element (atom or sequence) to append.
--
-- **Returns:**
-- `sequence` — Sequence with length `length(target) + 1`.
--
-- **Example:**
-- ```euphoria
-- sequence s = append({1, 2}, 3) -- {1, 2, 3}
-- ```
--
-- **See Also:**
-- `prepend()`, `concat`, `insert()`, `splice()`
-- <built-in> function append(sequence target, object x)
```

Note that `-- <built-in> ...` MUST appear immediately below its `--**` docblock (with zero blank lines). For the special `?` print shorthand, keep the signature `-- <built-in> procedure ?(object x)` (the generator assigns anchor `#q_print`).

### 2.5 Inline Constant / Enum Docs

For multi-line `constant` / `enum` blocks, attach `--**` immediately above each member (or use a trailing `-- comment` for short one-liners):

```euphoria
public constant
	--** Default crash policy: capture worker errors without aborting the process.
	THREAD_CRASH_ISOLATE = 0,
	--** Strict crash policy: abort the entire process if any worker fails.
	THREAD_CRASH_ABORT   = 1
```

---

## 3. Callouts for Sensitive Points

Use GitHub Alert syntax for high-signal caveats:

| Alert | When to Use |
| :--- | :--- |
| `> [!WARNING]` | Crash risks, UAF/double-free, data races, NUL-byte truncation in `%s`, `C_SIZE_T` 32-bit on Win64, `'+'` `cdecl` on Win32, deprecated APIs (`std/socket.e`), pipe deadlocks (`std/pipeio.e`), non-transferable thread handles (`std/map.e`). |
| `> [!CAUTION]` | Destructive operations, security risks, or irreversible memory corruption if misused. |
| `> [!IMPORTANT]` | Non-obvious contracts (e.g., 1-based indexing, `find()` vs `match()`, `euc` release error-trap differences, MSVCRT vs UCRT). |
| `> [!TIP]` | Modern idioms, performance advice, or higher-level alternatives (`std/parallel.e`, `shared_freeze()`, `std/try.e`). |
| `> [!NOTE]` | Cross-platform differences (Linux/Windows/ARM), COW semantics, x87 80-bit vs ARM 64-bit precision. |

---

## 4. Cross-Links & Code Blocks

- **Inside `--**` docstrings:** use backticked references in `**See Also:**` (e.g., `` `thread_join()`, `syncmap:new()`, `std/map.e`, `JOIN_OK` ``).
  - Clean in `eumt-lsp` Hover/Completion.
  - Auto-linked to `<a href="...">` and verified by `tools/build_docs.py --check-links`.
- **Inside standalone `docs/**/*.md`:** use standard relative Markdown links (e.g., `[Threading Guide](../guides/threading.md)`, `[std/thread.e](../std_thread.html)` or `[std_thread.html](../std_thread.html)` — note the generator resolves `docs/.../*.md` → flat `<slug>.html` via `docs/docs.json`).
- **Code fences:** always specify a language tag (` ```euphoria `, ` ```c `, ` ```bash `, ` ```json `, ` ```ini `, ` ```text `).
- **Modern Euphoria MT style:**
  - Prefer direct return-value discard (`foo()`) instead of legacy `{} = foo()`.
  - Use `ifdef EUMT` / `EUMT_1` / `EUMT_1_0` / `EUMT_1_0_0` instead of `EU4_2`.
  - Never use deprecated `exw` / `exu` / `EUDIR` / `euinc.conf` / Open Watcom / DOS32 instructions unless explicitly in a historical or migration note.

---

## 5. Thread-Safety Badges (`docs/docs.json`)

Every stdlib module carries one of these verified badges in `docs/docs.json`:

- `thread-safe` — Safe to use concurrently across OS threads (synchronized or pure stateless).
- `isolated-per-thread` — Safe in workers when each thread uses its own handles/state; do **not** pass handles across threads (e.g., `std/map.e`, `std/stack.e`, `std/eumem.e`).
- `serialized` — Requires external synchronization (mutex / dedicated owner thread) for concurrent access to the same resource (e.g., `std/eds.e`, `std/console.e`).
- `deprecated` — Legacy module kept for compatibility; migrate to modern replacement (e.g., `std/socket.e` → `std/net/socket.e`).
- `single-thread` — Process-global / interactive UI / debugger facility intended for a single thread.

---

## 6. Verification Checklist

Run these tools before committing doc changes:

```bash
# Lint a single file or shard (zero residual Creole, blank-line check, fence balance)
python3 tools/build_docs.py --lint-file include/std/thread.e

# Prove zero executable code changed in include/
python3 tools/verify_code_unchanged.py --base HEAD

# Full strict docs build + link & example checks
python3 tools/build_docs.py --out source/build-linux-x64/html --strict --check-links --check-undocumented
```
