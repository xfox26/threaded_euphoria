# Documentation Generator (`tools/build_docs.py`)

**`tools/build_docs.py`** is Euphoria MT's zero-dependency, first-party
documentation generator written in Python 3 (stdlib only). It replaces legacy
`eudoc` and `creole` with a single pipeline driven by **`docs/docs.json`** and
**100% GitHub Flavored Markdown (`--**` docstrings)**.

---

## 1. Outputs Produced

| Output | Purpose |
| :--- | :--- |
| **Offline HTML Portal** (`*.html`, `css/`, `js/`) | Responsive portal matching `euphoriamt.org` with Light (default) / Dark theme toggle, client-side search (`js/search-index.js`), syntax highlighting, and thread-safety badges |
| **PDF Manual** (`--pdf`) | Optional printable manual (`euphoriamt-1.0.0-manual.pdf`) rendered from the print HTML view |
| **`docs-index.json`** | Machine-readable index of pages, modules, symbols, and metadata for tooling & search |
| **`llms.txt`** | Concise LLM-friendly sitemap and module summary for AI assistants and agents |

---

## 2. Command-Line Usage

```bash
# Build full HTML documentation portal
python3 tools/build_docs.py --out source/build-linux-x64/html

# Build HTML + PDF manual
python3 tools/build_docs.py --out source/build-linux-x64/html \
    --pdf source/build-linux-x64/euphoriamt-1.0.0-manual.pdf

# Strict CI verification (residual Creole, links, undocumented publics, runnable examples)
python3 tools/build_docs.py --out source/build-linux-x64/html \
    --strict --check-links --check-undocumented --test-examples

# Fast lint mode for specific files (used while editing docs/docstrings)
python3 tools/build_docs.py --lint-file docs/guides/threading.md include/std/thread.e
```

### Flags Reference

| Flag | Description |
| :--- | :--- |
| `--root <dir>` | Repository root directory (default: repo root) |
| `--manifest <path>` | Path to `docs.json` manifest (default: `docs/docs.json`) |
| `--out <dir>` | Output directory for generated HTML, assets, `docs-index.json`, and `llms.txt` |
| `--pdf <path>` | Optional output path for the generated PDF manual |
| `--strict` | Fail on residual Creole markup or docblock errors |
| `--check-links` | Validate internal page and symbol links |
| `--check-undocumented` | Report undocumented `public` / `export` / `global` routines |
| `--test-examples` | Syntax-check runnable Euphoria examples using `eui -test` |
| `--lint-file <files...>` | Fast lint mode checking only the listed files |

---

## 3. Bundle Extension Integration (`tools/build_bundle_docs.py`)

When packaging an **Euphoria MT Bundle** (core + official extensions such as
`eu-json`, `eu-sqlite`, `eu-audio`, `EULibCurl`, `paho.mqtt.euphoria`,
`eu-lvgl`, `eu-web`, `eu-image`, `eu-crypto`), **`tools/build_bundle_docs.py`**
reuses `build_docs.py`'s renderer and seamlessly merges extension documentation
under `docs/ext/` into the base portal:

```bash
python3 tools/build_bundle_docs.py --root /path/to/extracted/bundle
```

It automatically:

- Injects navigation, footer, and sidebar links (`Bundle Extensions`) into core HTML pages.
- Merges extension entries into `js/search-index.js`.
- Appends extension records into `docs-index.json`.
- Adds a `## Bundle Extensions` section to `llms.txt`.

---

## 4. Docstring & Safety Helpers

- **Zero-code-change verification:** After editing `--**` comments inside
  `include/**/*.e`, verify no executable code changed:

```bash
python3 tools/verify_code_unchanged.py --base HEAD
```

- **Style specification:** Follow [`docs/DOC_STYLE_GUIDE.md`](../DOC_STYLE_GUIDE.md)
  for `--****` headers, `--**` docblocks (zero blank lines before declarations),
  `-- <built-in>` markers, GFM alert callouts, and `docs/docs.json`
  thread-safety badges.

> [!TIP]
> The exact same `--**` Markdown docstrings power hover, completion, and
> signature help inside [`eumt-lsp`](eumt_lsp.md).

## See Also

- [Language Server & IDE (`eumt-lsp`)](eumt_lsp.md)
- [Migrating from OpenEuphoria 4.x](../guides/migration_from_oe4.md)
