# Code Coverage (`eucoverage`)

**`eucoverage`** is the HTML coverage report post-processor for Euphoria MT.
It reads an **EDS** (`.edb`) coverage database produced by `eui -coverage`
(directly or via [`eutest`](eutest.md)) and generates browsable HTML reports
showing executed vs. unexecuted lines per file and per routine.

---

## 1. Two-Step Workflow

1. **Collect coverage data** using `eui` (or `eutest`) with `-coverage`:

```bash
# Single script
eui -batch -coverage mylib.e -coverage-db mylib-cvg.edb -coverage-erase tests/t_mylib.e

# Entire test suite via eutest
eutest -coverage include/std -coverage-db unit-test.edb -coverage-erase -coverage-pp eucoverage
```

2. **Generate HTML reports** with `eucoverage`:

```bash
eucoverage -o coverage-html unit-test.edb
```

> [!TIP]
> You can also run the repository target directly inside your build directory:
> `make coverage` (Linux / MinGW-w64 cross-build).

---

## 2. Interpreter Coverage Flags (`eui` / `eutest`)

| Flag | Description |
| :--- | :--- |
| `-coverage <file\|dir>` | Instrument a file or recurse into a directory (`.e`, `.ew`, `.eu`, `.ex`, `.exw`, `.exu`). May be passed multiple times. |
| `-coverage-db <file>` | Path to the EDS coverage database (default: `eui-cvg.edb`). |
| `-coverage-erase` | Start a fresh database instead of accumulating counts across runs. |
| `-coverage-exclude <pattern>` | Regular expression matching files to exclude from coverage collection. |
| `-coverage-pp <path>` | (`eutest` only) Post-processor executable run automatically with the database path after tests finish. |

---

## 3. `eucoverage` Command-Line Options

```text
eucoverage [-o <dir>] [-s <css-file>] [-v] <coverage-db.edb>
```

| Option | Description |
| :--- | :--- |
| `-o <dir>` | Output directory for HTML reports. Defaults to a subdirectory named after the database basename (without `.edb`). |
| `-s <css-file>` | Link a custom CSS stylesheet instead of the built-in default styles. |
| `-v` | Verbose output while processing files and routines. |

---

## 4. Reading the HTML Report

- **Index page:** lists every instrumented file with total vs. executed
  routines and lines, sorted descending by **unexecuted lines** so coverage gaps
  appear first.
- **Per-file pages:** show a routine-level breakdown followed by the annotated
  source listing with line numbers and hit counts:
  - **Green** (`exec`): line executed at least once.
  - **Red** (`noexec`): executable line never reached.
  - **Cream / Neutral** (`nocode`): non-executable line (blanks, comments,
    declarations, `end` clauses).

## See Also

- [Unit Testing (`eutest`)](eutest.md)
- [Debugging and Profiling](../guides/debugging.md)
