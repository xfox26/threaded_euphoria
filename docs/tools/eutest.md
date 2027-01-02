# Unit Testing (`eutest`)

## Introduction

**`eutest`** is Euphoria MT's unit test runner. Test files typically live as
`t_*.e`, include `std/unittest.e`, run assertions, and conclude with
`test_report()`. Counter-tests expecting specific failures use error control
files (`control.err`).

---

## Synopsis

### Running Tests

```text
eutest [-D NO_INET] [-D NO_INET_TESTS]
       [-verbose] [-log] [-i <include-path>] [-cc gcc]
       [-exe <interpreter>] [-ec <translator>] [-lib <runtime-lib>]
       [coverage flags...] [test files...]
```

### Reporting from a Saved Log

```text
eutest -process-log [-html]
```

If no test files are given on the command line, `eutest` scans the current
directory for `t_*.e`.

---

## Options Reference

| Option | Description |
| :--- | :--- |
| `-exe <path>` | Interpreter executable to test (e.g., `eui` or `eui.exe`) |
| `-ec <path>` | Also translate and execute each test via `euc` |
| `-lib <path>` | Custom runtime archive passed to `euc` |
| `-cc gcc` | Select compiler backend for translation tests (`gcc` / MinGW-w64) |
| `-i <dir>` | Add include path passed to both interpreter and translator |
| `-verbose` | Print detailed progress for each test file |
| `-log` | Record results to a log file for `-process-log` |
| `-process-log` | Summarize a previously recorded log (ASCII by default) |
| `-html` | Emit `-process-log` output as HTML |
| `-D NO_INET` / `-D NO_INET_TESTS` | Skip tests requiring internet connectivity (pass both to skip all network tests) |
| `-D REC` | Record `control.err` files from a known-good interpreter run |

> [!TIP]
> On Windows or in automated CI pipelines, ensure `eui.exe` runs with `-batch`
> (and `</dev/null` under WSL2 interop) so unexpected errors never hang on
> `"Press Enter"`.

---

## Writing a Unit Test

Minimal `t_example.e`:

```euphoria
include std/unittest.e

test_equal("basic addition", 4, 2 + 2)
test_report()
```

See the API reference for [`std/unittest.e`](../std_unittest.html) for all
assertion helpers.

---

## Error Control Files (`control.err`)

Files named `t_c_*.e` — or any test with a matching `control.err` — are
**counter-tests** expected to fail with a specific error message. `eutest`
checks these locations in order:

1. `t_foo.d/interpreter/<OSNAME>/control.err`
2. `t_foo.d/<OSNAME>/control.err`
3. `t_foo.d/control.err`

Where `<OSNAME>` is `UNIX` or `Win32`.

If the runtime failure matches `control.err`, the counter-test passes; if it
succeeds unexpectedly or fails with a different message, `eutest` reports a
failure.

---

## Test Coverage Integration

`eutest` forwards coverage switches directly to `eui`:

```bash
eutest -coverage include/std -coverage-db unit-test.edb -coverage-erase \
       -coverage-pp eucoverage
```

- `-coverage <file|dir>` — instrument source file or directory.
- `-coverage-db <file>` — EDS coverage database path (default: `eui-cvg.edb`).
- `-coverage-erase` — reset database instead of accumulating counts.
- `-coverage-exclude <pattern>` — regex of files to omit.
- `-coverage-pp <path>` — run post-processor (such as `eucoverage`) automatically after tests finish.

See [**Code Coverage (`eucoverage`)**](eucoverage.md) for full details and
HTML report options.

## See Also

- [Code Coverage (`eucoverage`)](eucoverage.md)
- [API Reference: `std/unittest.e`](../std_unittest.html)
- [Language Server & IDE (`eumt-lsp`)](eumt_lsp.md)
