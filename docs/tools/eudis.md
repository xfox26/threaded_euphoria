# Disassembler (`eudis`)

## Introduction

**`eudis`** (`source/dis.ex`) parses a Euphoria program using the real
frontend and writes a human-readable disassembly of the Intermediate Language
(IL) bytecode and symbol table. It is primarily useful for runtime development,
compiler diagnostics, and understanding how Euphoria MT compiles specific
constructs.

```bash
eudis myapp.ex
# saved to [/path/to/myapp.ex.dis]
```

By default, `eudis` generates five companion files alongside `myapp.ex`:

| Suffix | Contents |
| :--- | :--- |
| `.dis` | Main IL disassembly (raw and symbolic instructions) |
| `.sym` | Full symbol table dump |
| `.hash` | Symbol hashing statistics |
| `.line` | Line table mapping (populated when tracing is enabled) |
| `.fwd` | Forward-reference counts by symbol and file |

---

## HTML Dependency Output

`eudis --html` generates Doxygen-like HTML structure pages showing include
graphs and routine call graphs (into `eudox/` by default, overridable with
`--dir`). Graph rendering requires [Graphviz](https://graphviz.org/) and can be
slow on large codebases; disable graphs with `-g` or `--no-dep`.

---

## Command-Line Switches

In addition to standard `-i` and `-c` flags:

| Option | Description |
| :--- | :--- |
| `-b` | Parse as if binding (`eubind`) |
| `-t` | Parse as if translating (`euc`) |
| `--dir <dir>` | Output directory for HTML files (default: `eudox`) |
| `-f` | Include a specific file in HTML output |
| `--file-list` | Include the list of parsed files inside `.dis` |
| `-g` | Suppress call graphs in HTML output |
| `--html` | Emit HTML dependency documentation |
| `--no-dep` | Suppress file and routine dependency graphs |
| `--std` | Include standard library symbols (hidden by default) |

## See Also

- [Shrouding and Binding](../guides/binding.md)
- [Runtime Internals](../language/internals.md)
