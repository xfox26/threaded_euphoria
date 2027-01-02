# Language Server & IDE (`eumt-lsp`)

**`eumt-lsp`** is the official Language Server Protocol (**LSP 3.17**) server
and editor integration suite for **Euphoria MT 1.0.0** (with fallback support
for OpenEuphoria 4.2).

- **Repository:** <https://github.com/xfox26/eumt-lsp>
- **License:** MIT
- **Platforms:** Linux x64 and Windows x64
- **Implementation:** Multi-threaded native Euphoria MT binary (`< 1 MB`)

---

## 1. Key Features

### Editor Intelligence (`eumt-lsp`)

- **Hover (`textDocument/hover`):** Displays formatted `euphoriamt` signatures,
  source filename, and `--**` Markdown docstrings.
- **Autocomplete (`textDocument/completion`):** Triggered on `:`, `.`, or
  identifier prefixes; covers keywords, built-ins, active-routine locals,
  current-file symbols, imported modules (1 level of `public include`
  re-exports), and `ns:` namespace filtering (exported symbols only).
- **Signature Help (`textDocument/signatureHelp`):** Triggered on `(` and `,`;
  tracks nested `()`, `[]`, `{}`, strings, and comments to highlight the exact
  `activeParameter`.
- **Navigation:** Go to Definition (`F12`) for symbols, `include` paths, and
  `.eup` `<%@ include %>` directives; Find References; Document Outline
  (`documentSymbol`).
- **Live Diagnostics:** Runs `eui -batch -test -no-exerr -json -c <eu.cfg> <file>`
  on a background OS thread and publishes structured diagnostics without
  cluttering your workspace with `ex.err`.
- **Native `.eup` Templates (`eu-web`):** Masks HTML and delimiters via
  `web_tokenize_eup()` while preserving every line ending and byte length,
  giving 1:1 `(line, character)` coordinates inside `<% %>`, `<%= %>`,
  `<%== %>`, and `<%@ include "..." %>`.

### VS Code Extension (`editors/vscode/`)

Works in **VS Code**, **VSCodium**, **Cursor**, and **Antigravity**:

- TextMate grammars for `source.euphoriamt` (`.e`, `.ex`, `.exw`, `.exu`,
  `.eu`) verified against `eui --dump-builtins`, plus `text.html.eup` (`.eup`).
- Quick runner (`F5` / `Ctrl+Shift+R`) with automatic `ex.err` capture,
  *Problems* panel integration, and click/auto-jump to error line and file.
- Built-in snippets: `proc`, `func`, `type`, `try`, `thread`, `chan`, `eup`,
  `eup=`, `eup==`, `eupinc`.

---

## 2. Architecture Highlights

- **Thread-safe by design:** Uses `std/io.e:set_binary_mode()` for binary
  JSON-RPC 2.0 `stdio` framing (`Content-Length` in bytes, `\r\n\r\n`), pure
  Euphoria sequences across threads (zero `std/map.e` handles crossing thread
  boundaries), and `std/thread.e` mutexes guarding `stdout` and logs.
- **Zero-config native libraries:** Loads `eu-json` (`libeujson.so` on Linux,
  `eujson.dll` on Windows) lazily from `<exe_dir>/lib/`.

---

## 3. Installation & Editor Setup

### VS Code / VSCodium / Cursor / Antigravity

1. Download the platform `.vsix` from
   <https://github.com/xfox26/eumt-lsp/releases/latest>:
   - **Linux x64 (or WSL):** `eumt-vscode-linux-x64.vsix`
   - **Windows x64:** `eumt-vscode-win32-x64.vsix`
2. Install via **Extensions** → `...` → **Install from VSIX...**, or via CLI:

```bash
code --install-extension eumt-vscode-linux-x64.vsix
```

3. Ensure `eui` and `euc` are on `PATH` (or configure `eumt.executablePath` /
   `eumt.compilerPath`).

#### Key VS Code Settings

| Setting | Default | Description |
| :--- | :--- | :--- |
| `eumt.executablePath` | `"eui"` | Path to `eui` interpreter |
| `eumt.compilerPath` | `"euc"` | Path to `euc` translator |
| `eumt.lspPath` | `""` | Custom `eumt-lsp` path (empty uses bundled `bin/`) |
| `eumt.euCfgPath` | `""` | Optional explicit `eu.cfg` path |
| `eumt.autoOpenExErr` | `true` | Automatically open error file & line on `ex.err` |
| `eumt.cleanExErrBeforeRun` | `true` | Delete stale `ex.err` before running `eui` |
| `eumt.diagnosticsOnSave` | `true` | Run live diagnostics on save |

### Neovim, Zed, Helix & Other LSP Clients

Run the standalone `eumt-lsp` binary over `stdio` (keep `lib/libeujson.so` or
`lib/eujson.dll` next to the binary in `<exe_dir>/lib/`):

```text
eumt-lsp --stdio [--log <path>] [--cfg <eu.cfg>] [--eui <path-to-eui>] [--version]
```

#### Neovim (`nvim-lspconfig` / built-in `vim.lsp.config`)

```lua
vim.lsp.config("eumt", {
  cmd = { "eumt-lsp", "--stdio" },
  filetypes = { "euphoria", "eup" },
  root_markers = { "eu.cfg", ".git" },
})
vim.lsp.enable("eumt")
```

#### Zed (`settings.json`)

```json
{
  "lsp": {
    "eumt-lsp": {
      "binary": { "path": "eumt-lsp", "arguments": ["--stdio"] }
    }
  }
}
```

#### Helix (`languages.toml`)

```toml
[language-server.eumt-lsp]
command = "eumt-lsp"
args = ["--stdio"]

[[language]]
name = "euphoria"
scope = "source.euphoriamt"
file-types = ["e", "ex", "exw", "exu", "eu"]
language-servers = ["eumt-lsp"]
```

---

## 4. Writing `--**` Docstrings for `eumt-lsp`

`eumt-lsp` parses the exact same Markdown docstring format used by
[`tools/build_docs.py`](docs_generator.md):

- Use `--****` for module headers and `## Section` dividers (separate from
  routine docblocks with a blank line).
- Place `--**` **immediately above** each declaration with **zero blank lines**
  between the last `--**` line and the `public` / `export` / `global` line.
- Use standard GFM (`**Parameters:**`, `**Returns:**`, `**Example:**`,
  `> [!WARNING]`, backticked identifiers).

> [!IMPORTANT]
> Leaving a blank line between a `--**` block and a declaration breaks docstring
> attachment in `eumt-lsp` and is flagged by `python3 tools/build_docs.py --lint-file`.

```euphoria
--**
-- Double an integer value.
--
-- **Parameters:**
-- - `x` (`integer`): Input number.
--
-- **Returns:**
-- `integer` — Value multiplied by `2`.
public function double_it(integer x)
    return x * 2
end function
```

## See Also

- [Documentation Generator](docs_generator.md)
- [Unit Testing (`eutest`)](eutest.md)
- [Migrating from OpenEuphoria 4.x](../guides/migration_from_oe4.md)
