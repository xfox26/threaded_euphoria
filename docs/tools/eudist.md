# Distribution Helper (`eudist`)

## Introduction

**`eudist`** gathers a Euphoria program and every include file it depends on
into a single clean directory — handy for distributing source bundles or
packaging minimal reproductions for bug reports.

```bash
eudist -d dist_out myapp.ex
```

---

## Command-Line Switches

In addition to standard `-i` and `-c` flags:

| Option | Description |
| :--- | :--- |
| `--clear` | Clear the output directory before copying files |
| `-d <dir>` | Output directory (default: `eudist`) |
| `-e <file>`, `--exclude-file <file>` | Exclude a specific file from copying |
| `-ed <dir>`, `--exclude-directory <dir>` | Exclude a directory |
| `-edr <dir>`, `--exclude-directory-recursively <dir>` | Exclude a directory and all subdirectories |
| `-v`, `--verbose` | Enable verbose output |

## See Also

- [Shrouding and Binding](../guides/binding.md)
- [Euphoria to C Translator](../guides/translator.md)
