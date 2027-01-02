#!/usr/bin/env python3
"""
build_docs.py — Unified first-party documentation generator for Euphoria MT 1.0.0.

Zero external Python dependencies (stdlib only).

Builds from:
  - `docs/docs.json` (structured manifest)
  - `docs/**/*.md` (guides, language ref, intro, tools, releases)
  - `include/**/*.e` (`--**` / `--****` Markdown docstrings & `-- <built-in>`)
  - `demo/**/*.ex` (featured multithreading demos & core demos)
  - Optional `docs/ext/*/*.md` (Bundle extensions)

Outputs:
  - 3-column navigable HTML site (`docs.euphoriamt.org` + offline `file://`)
  - `js/search-index.js` (unified search working online and offline)
  - `docs-index.json` (structured catalog for `eumt-lsp` & tooling)
  - `llms.txt` & `llms-full.txt` (AI assistant exports)
  - `print.html` + optional PDF (`--pdf`)
  - `sitemap.xml` & `robots.txt`

Also provides:
  - `--lint-file <files...>` (fast shard validator)
  - `--strict` (fail on residual Creole markers or malformed docblocks)
  - `--check-links` (verify internal links & `**See Also:**` references)
  - `--check-undocumented` (report public routines missing `--**` docstrings)
  - `--test-examples` (syntax-check complete runnable `euphoria` examples via `eui`)
"""

from __future__ import annotations

import argparse
import html
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any

# ---------------------------------------------------------------------------
# Constants & Syntax Highlighting Tables
# ---------------------------------------------------------------------------

EU_KEYWORDS = {
    "and", "as", "break", "by", "case", "constant", "continue", "do", "else",
    "elsedef", "elsif", "elsifdef", "end", "entry", "enum", "exit", "export",
    "fallthru", "for", "function", "global", "goto", "if", "ifdef", "include",
    "label", "loop", "namespace", "not", "or", "override", "procedure", "public",
    "return", "retry", "switch", "then", "to", "type", "until", "while", "with",
    "without", "xor",
}

EU_TYPES = {"atom", "integer", "object", "sequence"}

EU_BUILTINS = {
    "abort", "and_bits", "append", "arctan", "c_func", "c_proc", "call",
    "call_func", "call_proc", "clear_screen", "close", "command_line",
    "compare", "cos", "date", "delete", "delete_routine", "equal", "find",
    "find_from", "floor", "get_key", "getc", "getenv", "gets", "hash", "head",
    "include_paths", "insert", "length", "log", "machine_func", "machine_proc",
    "match", "match_from", "mem_copy", "mem_set", "not_bits", "open",
    "option_switches", "or_bits", "peek", "peek2s", "peek2u", "peek4s",
    "peek4u", "peek8s", "peek8u", "peek_longs", "peek_longu", "peek_pointer",
    "peek_string", "peeks", "platform", "poke", "poke2", "poke4", "poke8",
    "poke_long", "poke_pointer", "position", "power", "prepend", "print",
    "printf", "profile", "puts", "rand", "remainder", "remove", "repeat",
    "replace", "routine_id", "sin", "sizeof", "splice", "sprintf", "sqrt",
    "system", "system_exec", "tail", "tan", "task_clock_start",
    "task_clock_stop", "task_create", "task_list", "task_schedule",
    "task_self", "task_status", "task_suspend", "task_yield", "time", "trace",
    "warning", "xor_bits",
}

C_KEYWORDS = {
    "auto", "break", "case", "char", "const", "continue", "default", "do",
    "double", "else", "enum", "extern", "float", "for", "goto", "if", "inline",
    "int", "long", "register", "restrict", "return", "short", "signed",
    "sizeof", "static", "struct", "switch", "typedef", "union", "unsigned",
    "void", "volatile", "while", "#include", "#define", "#ifdef", "#ifndef",
    "#else", "#endif", "#if", "intptr_t", "uintptr_t", "size_t", "object",
}

SH_KEYWORDS = {
    "if", "then", "else", "elif", "fi", "for", "in", "do", "done", "while",
    "case", "esac", "export", "cd", "sudo", "apt", "apt-get", "git", "make",
    "eui", "euc", "eub", "eubind", "eushroud", "eutest", "eucoverage", "eudis",
    "eudist", "python3", "tar", "unzip", "zip", "curl", "wget", "echo", "cp",
    "rm", "mkdir", "chmod", "ls", "cat", "grep",
}

CREOLE_CHECK_RES: list[tuple[str, re.Pattern[str]]] = [
    ("creole <eucode> tag", re.compile(r"</?eucode>")),
    ("creole [[...]] link", re.compile(r"\[\[[^\]]+\]\]")),
    ("creole inline ##code##", re.compile(r"##[^\s#][^#\n]*?##")),
    ("creole <<LEVELTOC/TOC/INDEX>>", re.compile(r"<<(?:LEVELTOC|TOC|INDEX)\b[^>]*>>")),
    ("creole %%output= directive", re.compile(r"(?m)^(?:\s*--\s*)?:?%%output=")),
    ("creole ~-- escape", re.compile(r"~--")),
]

ALERT_META = {
    "NOTE": ("note", "Note"),
    "TIP": ("tip", "Tip"),
    "IMPORTANT": ("important", "Important"),
    "WARNING": ("warning", "Warning"),
    "CAUTION": ("caution", "Caution"),
}

TS_LABELS = {
    "thread-safe": "Thread-Safe",
    "isolated-per-thread": "Isolated Per-Thread",
    "serialized": "Serialized / External Lock",
    "deprecated": "Deprecated",
    "single-thread": "Single-Thread",
}

BRAND_SVG = """<svg viewBox="0 0 64 64" fill="none" xmlns="http://www.w3.org/2000/svg" aria-hidden="true">
<defs>
<linearGradient id="emt-b" x1="4" y1="4" x2="60" y2="60" gradientUnits="userSpaceOnUse"><stop offset="0%" stop-color="#22D3EE"/><stop offset="100%" stop-color="#6366F1"/></linearGradient>
<linearGradient id="emt-f" x1="14" y1="44" x2="54" y2="18" gradientUnits="userSpaceOnUse"><stop offset="0%" stop-color="#6366F1"/><stop offset="50%" stop-color="#06B6D4"/><stop offset="100%" stop-color="#67E8F9"/></linearGradient>
<linearGradient id="emt-t" x1="10" y1="49" x2="26" y2="36" gradientUnits="userSpaceOnUse"><stop offset="0%" stop-color="#818CF8"/><stop offset="100%" stop-color="#06B6D4"/></linearGradient>
</defs>
<rect x="2" y="2" width="60" height="60" rx="16" fill="#0F172A" stroke="url(#emt-b)" stroke-width="2"/>
<path d="M9 21 Q16 19.5 22 22.5" stroke="#22D3EE" stroke-width="2.2" stroke-linecap="round" opacity="0.85"/>
<circle cx="8.5" cy="21" r="1.5" fill="#67E8F9"/>
<path d="M7 28 Q15 26.5 20.5 29.5" stroke="#6366F1" stroke-width="2.2" stroke-linecap="round" opacity="0.9"/>
<circle cx="6.8" cy="28" r="1.5" fill="#818CF8"/>
<path d="M51 10.5 L52 13 L54.5 14 L52 15 L51 17.5 L50 15 L47.5 14 L50 13 Z" fill="#67E8F9" opacity="0.9"/>
<path d="M24 36 C16 36, 11 40.5, 10 45.8 C9.5 48.5, 12.2 50.2, 15.2 48.5 C19.2 46.2, 22.5 43, 26.5 40.5 Z" fill="url(#emt-t)"/>
<path d="M22 38 C22 29.5, 30.5 23.5, 40.5 25.5 C44.8 26.5, 45.5 32.5, 41.5 36.8 C36.5 41.2, 28 42.2, 22 38 Z" fill="url(#emt-f)"/>
<path d="M26.5 38.8 C31.5 40.5, 37.2 39.2, 40.6 36.2 C38 34.6, 32 35.2, 26.5 38.8 Z" fill="#CFFAFE" opacity="0.85"/>
<path d="M25.5 37.8 C23.5 43, 23.5 48, 26 49.5 C28.5 50.5, 30.5 46.5, 30.5 41 Z" fill="url(#emt-f)"/>
<path d="M39 32.5 C44.2 33.5, 49.2 35.5, 50.8 38 C51.8 39.8, 49.5 41.2, 46.8 39.8 C43.5 38.2, 40.2 36.8, 38 35.8 Z" fill="#22D3EE"/>
<path d="M38.5 20.5 C37 15.8, 40.2 13.2, 43.2 15.2 C44.8 16.3, 44.2 18.8, 42.5 20 Z" fill="#22D3EE"/>
<path d="M37 25 C37 18.2, 43.2 15.8, 49.2 17.8 C53.8 19.3, 56.2 22.5, 55.6 25.5 C55 28.6, 51 30.6, 46 31 C40.8 31.4, 37 29.2, 37 25 Z" fill="url(#emt-f)"/>
<ellipse cx="55.2" cy="24.2" rx="1.8" ry="1.4" fill="#0B0F19"/>
<circle cx="47.5" cy="23.2" r="3" fill="#0B0F19"/>
<circle cx="48.5" cy="22.1" r="1.15" fill="#FFFFFF"/>
<ellipse cx="45.8" cy="27.2" rx="2.1" ry="1.1" fill="#F472B6" opacity="0.45"/>
<path d="M51 27.1 Q52.8 28.4 54.2 26.7" stroke="#0B0F19" stroke-width="1.15" stroke-linecap="round" fill="none"/>
</svg>"""

FAVICON_DATA_URI = (
    "data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 64 64'%3E"
    "%3Crect x='2' y='2' width='60' height='60' rx='16' fill='%230F172A' stroke='%2322D3EE' stroke-width='3'/%3E"
    "%3Ccircle cx='32' cy='32' r='16' fill='%2306B6D4'/%3E%3C/svg%3E"
)

# ---------------------------------------------------------------------------
# Utilities
# ---------------------------------------------------------------------------


def slugify(text: str) -> str:
    s = re.sub(r"<[^>]+>", "", text)
    s = s.replace("`", "").strip().lower()
    s = re.sub(r"[^a-z0-9 _-]+", "", s)
    s = re.sub(r"\s+", "-", s)
    return s.strip("-") or "section"


def sym_anchor(name: str) -> str:
    if name == "?":
        return "q_print"
    s = re.sub(r"[^a-zA-Z0-9_]+", "_", name).strip("_").lower()
    return s or "sym"


def first_summary_line(doc: str, max_len: int = 160) -> str:
    for line in doc.splitlines():
        s = line.strip()
        if not s or s.startswith(">") or s.startswith("#") or s.startswith("```"):
            continue
        s = re.sub(r"\*\*([^*]+)\*\*", r"\1", s)
        s = re.sub(r"`([^`]+)`", r"\1", s)
        s = re.sub(r"\[([^\]]+)\]\([^)]+\)", r"\1", s)
        if len(s) > max_len:
            return s[: max_len - 1].rstrip() + "…"
        return s
    return ""


def strip_md_to_plain(md: str) -> str:
    s = re.sub(r"```.*?```", " ", md, flags=re.S)
    s = re.sub(r"\[([^\]]+)\]\([^)]+\)", r"\1", s)
    s = re.sub(r"[`*_>#~|]", " ", s)
    s = re.sub(r"\s+", " ", s)
    return s.strip()


def esc(s: str) -> str:
    return html.escape(s, quote=True)


# ---------------------------------------------------------------------------
# Build-Time Syntax Highlighter
# ---------------------------------------------------------------------------

_EU_TOK_RE = re.compile(
    r'(?P<bcmt>/\*.*?\*/)'
    r'|(?P<lcmt>--[^\n]*)'
    r'|(?P<tstr>"""[\s\S]*?""")'
    r'|(?P<rstr>`[^`]*`)'
    r'|(?P<dstr>"(?:\\.|[^"\\])*")'
    r"|(?P<cstr>'(?:\\.|[^'\\])*')"
    r'|(?P<hex>#[0-9A-Fa-f_]+)'
    r'|(?P<num>\b\d+(?:\.\d+)?(?:[eE][+-]?\d+)?\b)'
    r'|(?P<id>\b[A-Za-z_][A-Za-z0-9_]*\b)',
    re.DOTALL,
)

_C_TOK_RE = re.compile(
    r'(?P<bcmt>/\*[\s\S]*?\*/)'
    r'|(?P<lcmt>//[^\n]*)'
    r'|(?P<str>"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\')'
    r'|(?P<pp>#[a-z]+)'
    r'|(?P<num>\b(?:0x[0-9A-Fa-f]+|\d+(?:\.\d+)?[uUlLfF]*)\b)'
    r'|(?P<id>\b[A-Za-z_][A-Za-z0-9_]*\b)'
)

_SH_TOK_RE = re.compile(
    r'(?P<cmt>#[^\n]*)'
    r'|(?P<str>"(?:\\.|[^"\\])*"|\'[^\']*\')'
    r'|(?P<var>\$\{?[A-Za-z_][A-Za-z0-9_]*\}?)'
    r'|(?P<id>\b[A-Za-z_][A-Za-z0-9_-]*\b)'
)

_JSON_TOK_RE = re.compile(
    r'(?P<key>"(?:\\.|[^"\\])*"\s*(?=:))'
    r'|(?P<str>"(?:\\.|[^"\\])*")'
    r'|(?P<num>-?\b\d+(?:\.\d+)?(?:[eE][+-]?\d+)?\b)'
    r'|(?P<kw>\b(?:true|false|null)\b)'
)


def highlight_code(code: str, lang: str) -> str:
    lang_l = (lang or "").strip().lower().split()[0] if lang else ""
    if lang_l in ("euphoria", "euphoriamt", "eu", "eucode"):
        def _sub(m: re.Match[str]) -> str:
            k = m.lastgroup
            val = html.escape(m.group(0), quote=False)
            if k in ("bcmt", "lcmt"):
                return f'<span class="tok-cmt">{val}</span>'
            if k in ("tstr", "rstr", "dstr", "cstr"):
                return f'<span class="tok-str">{val}</span>'
            if k in ("hex", "num"):
                return f'<span class="tok-num">{val}</span>'
            if val in EU_KEYWORDS:
                return f'<span class="tok-kw">{val}</span>'
            if val in EU_TYPES:
                return f'<span class="tok-type">{val}</span>'
            if val in EU_BUILTINS:
                return f'<span class="tok-bi">{val}</span>'
            return val
        return _EU_TOK_RE.sub(_sub, code)
    if lang_l in ("c", "h", "cpp"):
        def _sub(m: re.Match[str]) -> str:
            k = m.lastgroup
            val = html.escape(m.group(0), quote=False)
            if k in ("bcmt", "lcmt"):
                return f'<span class="tok-cmt">{val}</span>'
            if k == "str":
                return f'<span class="tok-str">{val}</span>'
            if k == "num":
                return f'<span class="tok-num">{val}</span>'
            if k == "pp" or val in C_KEYWORDS:
                return f'<span class="tok-kw">{val}</span>'
            return val
        return _C_TOK_RE.sub(_sub, code)
    if lang_l in ("bash", "sh", "shell", "zsh"):
        def _sub(m: re.Match[str]) -> str:
            k = m.lastgroup
            val = html.escape(m.group(0), quote=False)
            if k == "cmt":
                return f'<span class="tok-cmt">{val}</span>'
            if k == "str":
                return f'<span class="tok-str">{val}</span>'
            if k == "var":
                return f'<span class="tok-bi">{val}</span>'
            if val in SH_KEYWORDS:
                return f'<span class="tok-kw">{val}</span>'
            return val
        return _SH_TOK_RE.sub(_sub, code)
    if lang_l == "json":
        def _sub(m: re.Match[str]) -> str:
            k = m.lastgroup
            val = html.escape(m.group(0), quote=False)
            if k == "key":
                return f'<span class="tok-bi">{val}</span>'
            if k == "str":
                return f'<span class="tok-str">{val}</span>'
            if k == "num":
                return f'<span class="tok-num">{val}</span>'
            if k == "kw":
                return f'<span class="tok-kw">{val}</span>'
            return val
        return _JSON_TOK_RE.sub(_sub, code)
    return html.escape(code, quote=False)


def render_code_block(code: str, lang: str = "", extra_cls: str = "") -> str:
    label = (lang.strip().split()[0] if lang and lang.strip() else "text").lower()
    disp = "euphoria" if label in ("euphoriamt", "eu", "eucode") else label
    cls = f'code-block {extra_cls}'.strip()
    hi = highlight_code(code.rstrip("\n"), disp)
    lang_cls = f' class="language-{esc(disp)}"' if disp else ""
    return (
        f'<div class="{cls}">'
        f'<div class="code-header"><span>{esc(disp)}</span>'
        f'<button type="button" class="copy-btn" onclick="euCopyCode(this)">Copy</button></div>'
        f'<pre><code{lang_cls}>{hi}</code></pre></div>'
    )


# ---------------------------------------------------------------------------
# Markdown Renderer (GFM + Alerts + Auto Cross-Linking + TOC Extraction)
# ---------------------------------------------------------------------------

_INLINE_CODE_RE = re.compile(r"`([^`]+)`")
_LINK_RE = re.compile(r"\[([^\]]+)\]\(([^)]+)\)")
_IMG_RE = re.compile(r"!\[([^\]]*)\]\(([^)]+)\)")
_AUTOLINK_RE = re.compile(r"<(https?://[^>]+)>")
_BOLD_RE = re.compile(r"\*\*([^*]+)\*\*")
_ITALIC_RE = re.compile(r"(?<!\*)\*([^*\n]+)\*(?!\*)")
_STRIKE_RE = re.compile(r"~~([^~]+)~~")


class LinkResolver:
    def __init__(self) -> None:
        self.sym_map: dict[str, str] = {}          # exact name -> "page.html#anchor"
        self.ns_sym_map: dict[str, str] = {}       # "ns:name" -> "page.html#anchor"
        self.mod_map: dict[str, str] = {}          # "std/thread.e" -> "std_thread.html"
        self.page_ids: set[str] = set()
        self.source_to_page: dict[str, str] = {}   # "docs/guides/threading.md" -> "threading.html"
        self.broken_links: list[tuple[str, str]] = []
        self.anchors_by_page: dict[str, set[str]] = {}

    def register_page(self, page_id: str, source_rel: str = "") -> None:
        self.page_ids.add(page_id)
        if source_rel:
            self.source_to_page[source_rel.replace("\\", "/")] = f"{page_id}.html"
            self.source_to_page[Path(source_rel).name] = f"{page_id}.html"

    def register_module(self, include_name: str, page_id: str, namespace: str) -> None:
        norm = include_name.replace("\\", "/")
        self.mod_map[norm] = f"{page_id}.html"
        self.mod_map[f"include/{norm}"] = f"{page_id}.html"
        if namespace:
            self.mod_map[namespace] = f"{page_id}.html"

    def register_symbol(self, name: str, page_id: str, anchor: str, namespace: str = "", is_builtin: bool = False) -> None:
        target = f"{page_id}.html#{anchor}"
        self.anchors_by_page.setdefault(f"{page_id}.html", set()).add(anchor)
        if namespace:
            self.ns_sym_map.setdefault(f"{namespace}:{name}", target)
        if is_builtin:
            self.sym_map[name] = target
            self.ns_sym_map[f"eu:{name}"] = target
        else:
            self.sym_map.setdefault(name, target)

    def resolve_code_ref(self, token: str, current_page_id: str = "", current_ns: str = "") -> str | None:
        t = token.strip()
        if not t:
            return None
        # Module reference: std/thread.e, euphoria/info.e
        if t.endswith((".e", ".ew")) and "/" in t:
            return self.mod_map.get(t) or self.mod_map.get(t.removeprefix("include/"))
        # Strip trailing () for routine references
        clean = t[:-2] if t.endswith("()") else t
        if clean == "?":
            return self.sym_map.get("?")
        if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*(?::[A-Za-z_][A-Za-z0-9_]*)?", clean):
            return None
        # ns:sym
        if ":" in clean:
            return self.ns_sym_map.get(clean)
        # Prefer same-module symbol
        if current_ns and f"{current_ns}:{clean}" in self.ns_sym_map:
            return self.ns_sym_map[f"{current_ns}:{clean}"]
        if current_page_id:
            tgt = self.sym_map.get(clean)
            if tgt and tgt.startswith(f"{current_page_id}.html#"):
                return tgt
        return self.sym_map.get(clean)

    def rewrite_href(self, href: str, current_source_rel: str = "", current_page_id: str = "", check: bool = False) -> str:
        if href.startswith(("http://", "https://", "mailto:", "data:", "#")):
            return href
        if "#" in href:
            path_part, frag = href.split("#", 1)
            frag_suffix = "#" + frag
        else:
            path_part, frag_suffix = href, ""

        # Direct HTML target
        if path_part.endswith(".html"):
            if check and path_part not in self.anchors_by_page and path_part[:-5] not in self.page_ids and not path_part.startswith("ext/"):
                self.broken_links.append((current_source_rel or current_page_id, href))
            return href

        # Resolve relative .md path against current_source_rel
        if path_part.endswith(".md"):
            if current_source_rel:
                base_dir = Path(current_source_rel).parent
                norm = os.path.normpath(str(base_dir / path_part)).replace("\\", "/")
                if norm in self.source_to_page:
                    return self.source_to_page[norm] + frag_suffix
            bn = Path(path_part).name
            if bn in self.source_to_page:
                return self.source_to_page[bn] + frag_suffix
            if bn.lower() == "readme.md":
                return path_part[:-9] + "index.html" + frag_suffix
            stem = path_part[:-3].lower() + ".html"
            if check:
                self.broken_links.append((current_source_rel or current_page_id, href))
            return stem + frag_suffix

        return href


def render_inline(
    text: str,
    resolver: LinkResolver | None = None,
    current_page_id: str = "",
    current_ns: str = "",
    current_source_rel: str = "",
    autolink_code: bool = False,
    check_links: bool = False,
) -> str:
    slots: list[str] = []

    def stash(html_snip: str) -> str:
        idx = len(slots)
        slots.append(html_snip)
        return f"\x00S{idx}\x00"

    # Protect autolinks <https://...>
    def _auto_sub(m: re.Match[str]) -> str:
        u = m.group(1)
        return stash(f'<a href="{esc(u)}">{html.escape(u, quote=False)}</a>')

    s = _AUTOLINK_RE.sub(_auto_sub, text)

    # Protect inline code `...` (with optional symbol auto-linking)
    def _code_sub(m: re.Match[str]) -> str:
        raw = m.group(1)
        code_html = f"<code>{html.escape(raw, quote=False)}</code>"
        if autolink_code and resolver is not None:
            href = resolver.resolve_code_ref(raw, current_page_id, current_ns)
            if href:
                return stash(f'<a href="{esc(href)}">{code_html}</a>')
            # Always link explicit std/*.e / euphoria/*.e even outside See Also
        elif resolver is not None and raw.endswith((".e", ".ew")) and ("std/" in raw or "euphoria/" in raw):
            href = resolver.resolve_code_ref(raw, current_page_id, current_ns)
            if href:
                return stash(f'<a href="{esc(href)}">{code_html}</a>')
        return stash(code_html)

    s = _INLINE_CODE_RE.sub(_code_sub, s)

    # Protect images ![alt](src)
    def _img_sub(m: re.Match[str]) -> str:
        alt, src = m.group(1), m.group(2)
        return stash(f'<img src="{esc(src)}" alt="{esc(alt)}" />')

    s = _IMG_RE.sub(_img_sub, s)

    # Protect links [label](href)
    def _link_sub(m: re.Match[str]) -> str:
        lbl, href = m.group(1), m.group(2).strip()
        if resolver is not None:
            href = resolver.rewrite_href(href, current_source_rel, current_page_id, check=check_links)
        lbl_html = render_inline(lbl, resolver, current_page_id, current_ns, current_source_rel, False, False)
        return stash(f'<a href="{esc(href)}">{lbl_html}</a>')

    s = _LINK_RE.sub(_link_sub, s)

    # Escape remaining plain text
    s = html.escape(s, quote=False)

    # Emphasis & strike
    s = _BOLD_RE.sub(r"<strong>\1</strong>", s)
    s = _ITALIC_RE.sub(r"<em>\1</em>", s)
    s = _STRIKE_RE.sub(r"<del>\1</del>", s)

    for idx, snip in enumerate(slots):
        s = s.replace(f"\x00S{idx}\x00", snip)
    return s


def markdown_to_html(
    md_text: str,
    resolver: LinkResolver | None = None,
    current_page_id: str = "",
    current_ns: str = "",
    current_source_rel: str = "",
    check_links: bool = False,
    toc: list[tuple[int, str, str]] | None = None,
    used_ids: set[str] | None = None,
    heading_offset: int = 0,
    autolink_all_code: bool = False,
) -> str:
    lines = md_text.splitlines()
    out: list[str] = []
    i = 0
    n = len(lines)
    if used_ids is None:
        used_ids = set()
    in_see_also = False

    def unique_id(base: str) -> str:
        cid = base
        c = 2
        while cid in used_ids:
            cid = f"{base}-{c}"
            c += 1
        used_ids.add(cid)
        return cid

    def parse_list(start_idx: int) -> tuple[str, int]:
        # Recursive simple indented list parser supporting mixed ul/ol
        items: list[str] = []
        first_line = lines[start_idx]
        base_indent = len(first_line) - len(first_line.lstrip(" "))
        is_ol = bool(re.match(r"^\s*\d+\.\s+", first_line))
        tag = "ol" if is_ol else "ul"
        idx = start_idx
        while idx < n:
            ln = lines[idx]
            if not ln.strip():
                # Peek next non-blank line
                j = idx + 1
                while j < n and not lines[j].strip():
                    j += 1
                if j < n:
                    nxt_indent = len(lines[j]) - len(lines[j].lstrip(" "))
                    if nxt_indent >= base_indent and (
                        (is_ol and re.match(r"^\s*\d+\.\s+", lines[j]))
                        or (not is_ol and re.match(r"^\s*[-*+]\s+", lines[j]))
                    ):
                        idx = j
                        continue
                break
            indent = len(ln) - len(ln.lstrip(" "))
            if indent < base_indent:
                break
            m = re.match(r"^\s*(?:[-*+]|\d+\.)\s+(.*)$", ln)
            if not m or indent > base_indent:
                break
            m_is_ol = bool(re.match(r"^\s*\d+\.\s+", ln))
            if m_is_ol != is_ol:
                break
            item_parts = [m.group(1)]
            idx += 1
            sub_blocks: list[str] = []
            while idx < n:
                ln2 = lines[idx]
                st2 = ln2.strip()
                if not st2:
                    break
                ind2 = len(ln2) - len(ln2.lstrip(" "))
                if ind2 > base_indent and re.match(r"^\s*(?:[-*+]|\d+\.)\s+", ln2):
                    sub_html, idx = parse_list(idx)
                    sub_blocks.append(sub_html)
                    continue
                if ind2 > base_indent:
                    item_parts.append(st2)
                    idx += 1
                    continue
                if re.match(r"^\s*(?:[-*+]|\d+\.)\s+", ln2):
                    break
                if st2.startswith(("#", "```", ">", "|")):
                    break
                item_parts.append(st2)
                idx += 1
            rendered_item = render_inline(
                " ".join(item_parts), resolver, current_page_id, current_ns, current_source_rel,
                autolink_code=autolink_all_code or in_see_also, check_links=check_links,
            )
            if sub_blocks:
                rendered_item += "".join(sub_blocks)
            items.append(f"<li>{rendered_item}</li>")
        return f"<{tag}>" + "".join(items) + f"</{tag}>", idx

    while i < n:
        line = lines[i]
        stripped = line.strip()

        # Fenced code block
        if stripped.startswith("```"):
            lang = stripped[3:].strip()
            code_lines: list[str] = []
            i += 1
            while i < n and not lines[i].strip().startswith("```"):
                code_lines.append(lines[i])
                i += 1
            if i < n:
                i += 1
            out.append(render_code_block("\n".join(code_lines), lang))
            continue

        if not stripped:
            i += 1
            continue

        # Horizontal rule
        if re.fullmatch(r"[-*_]{3,}", stripped):
            in_see_also = False
            out.append("<hr />")
            i += 1
            continue

        # Heading
        hm = re.match(r"^(#{1,6})\s+(.*)$", stripped)
        if hm:
            lvl = min(6, max(1, len(hm.group(1)) + heading_offset))
            htext = hm.group(2).strip()
            in_see_also = htext.lower().startswith("see also")
            hid = unique_id(slugify(htext))
            h_inner = render_inline(htext, resolver, current_page_id, current_ns, current_source_rel, False, check_links)
            out.append(f'<h{lvl} id="{hid}">{h_inner}<a class="anchor-link" href="#{hid}" aria-label="Permalink">#</a></h{lvl}>')
            if toc is not None and lvl in (2, 3):
                toc.append((lvl, strip_md_to_plain(htext), hid))
            i += 1
            continue

        # Blockquote or GitHub Alert (> [!WARNING])
        if stripped.startswith(">"):
            q_lines: list[str] = []
            while i < n and lines[i].strip().startswith(">"):
                ql = lines[i].strip()[1:]
                if ql.startswith(" "):
                    ql = ql[1:]
                q_lines.append(ql)
                i += 1
            am = re.match(r"^\[!(NOTE|TIP|IMPORTANT|WARNING|CAUTION)\]\s*(.*)$", q_lines[0].strip(), re.I) if q_lines else None
            if am:
                ak = am.group(1).upper()
                cls_name, title = ALERT_META[ak]
                rest_first = am.group(2).strip()
                body_lines = ([rest_first] if rest_first else []) + q_lines[1:]
                body_html = markdown_to_html(
                    "\n".join(body_lines), resolver, current_page_id, current_ns, current_source_rel,
                    check_links=check_links, toc=None, used_ids=used_ids, heading_offset=0,
                    autolink_all_code=autolink_all_code,
                )
                out.append(f'<div class="callout callout-{cls_name}"><div class="callout-title">{title}</div>{body_html}</div>')
            else:
                body_html = markdown_to_html(
                    "\n".join(q_lines), resolver, current_page_id, current_ns, current_source_rel,
                    check_links=check_links, toc=None, used_ids=used_ids, heading_offset=0,
                    autolink_all_code=autolink_all_code,
                )
                out.append(f"<blockquote>{body_html}</blockquote>")
            continue

        # GFM Table
        if "|" in stripped and i + 1 < n and re.match(r"^\s*\|?[\s:\-|]+\|[\s:\-|]*$", lines[i + 1]):
            def split_row(r: str) -> list[str]:
                rs = r.strip()
                if rs.startswith("|"):
                    rs = rs[1:]
                if rs.endswith("|"):
                    rs = rs[:-1]
                return [c.strip() for c in rs.split("|")]

            head_cells = split_row(stripped)
            i += 2
            rows_html: list[str] = []
            while i < n and lines[i].strip().startswith("|") or (i < n and "|" in lines[i].strip() and not lines[i].strip().startswith(("#", "```", ">"))):
                rc = split_row(lines[i])
                rows_html.append(
                    "<tr>" + "".join(
                        f"<td>{render_inline(c, resolver, current_page_id, current_ns, current_source_rel, False, check_links)}</td>"
                        for c in rc
                    ) + "</tr>"
                )
                i += 1
            thead = "<tr>" + "".join(
                f"<th>{render_inline(c, resolver, current_page_id, current_ns, current_source_rel, False, check_links)}</th>"
                for c in head_cells
            ) + "</tr>"
            out.append(f'<div class="table-wrap"><table><thead>{thead}</thead><tbody>{"".join(rows_html)}</tbody></table></div>')
            continue

        # List
        if re.match(r"^\s*(?:[-*+]|\d+\.)\s+", line):
            l_html, i = parse_list(i)
            out.append(l_html)
            continue

        # Paragraph
        p_lines = [stripped]
        i += 1
        while i < n:
            nxt = lines[i].strip()
            if not nxt or nxt.startswith(("#", "```", ">")) or re.match(r"^[-*_]{3,}$", nxt) or re.match(r"^(?:[-*+]|\d+\.)\s+", nxt):
                break
            if "|" in nxt and i + 1 < n and re.match(r"^\s*\|?[\s:\-|]+\|[\s:\-|]*$", lines[i + 1]):
                break
            p_lines.append(nxt)
            i += 1
        joined = " ".join(p_lines)
        is_sa_para = bool(re.match(r"^\*\*See Also:?\*\*", joined, re.I))
        if is_sa_para:
            in_see_also = True
        p_html = render_inline(
            joined, resolver, current_page_id, current_ns, current_source_rel,
            autolink_code=autolink_all_code or is_sa_para or in_see_also,
            check_links=check_links,
        )
        out.append(f"<p>{p_html}</p>")
        if not is_sa_para and in_see_also:
            in_see_also = False

    return "\n".join(out)


# ---------------------------------------------------------------------------
# Euphoria Source Parser (for include/**/*.e and demo/**/*.ex)
# ---------------------------------------------------------------------------

_RT_START_RE = re.compile(
    r"^\s*(?:override\s+)?(public|export|global)\s+(function|procedure|type)\s+([A-Za-z_][A-Za-z0-9_]*)\s*\((.*)$"
)
_CONST_RE = re.compile(
    r"^\s*(?:override\s+)?(public|export|global)\s+(constant|enum)(?:\s+by\s+[^\s,]+)?\b(.*)$"
)
_VAR_RE = re.compile(
    r"^\s*(?:override\s+)?(public|export|global)\s+(atom|integer|sequence|object)\s+([A-Za-z_][A-Za-z0-9_]*)\s*(?:=\s*(.*))?$"
)
_BUILTIN_RE = re.compile(
    r"^\s*--\s*<built-in>\s+(function|procedure|type)\s+([A-Za-z_?][A-Za-z0-9_]*)\s*(.*)$"
)
_CONST_ITEM_RE = re.compile(r"^\s*([A-Za-z_][A-Za-z0-9_]*)\s*(?:=\s*(.*?))?\s*,?\s*$")
_NS_RE = re.compile(r"^\s*namespace\s+([A-Za-z_][A-Za-z0-9_]*)\b")


def _strip_doc_line(raw: str) -> str:
    s = raw.strip()
    if s.startswith("--****"):
        s = s[6:]
    elif s.startswith("--**"):
        s = s[4:]
    elif s.startswith("--"):
        s = s[2:]
    if s.startswith(" "):
        s = s[1:]
    return s.rstrip()


def _clean_doc_block(lines: list[str]) -> str:
    cleaned = [_strip_doc_line(x) for x in lines]
    while cleaned and cleaned[0] == "":
        cleaned.pop(0)
    while cleaned and cleaned[-1] == "":
        cleaned.pop()
    return "\n".join(cleaned)


def _split_inline_comment(line: str) -> tuple[str, str]:
    in_str = False
    q = ""
    esc_flag = False
    for idx in range(len(line) - 1):
        ch = line[idx]
        if in_str:
            if esc_flag:
                esc_flag = False
            elif ch == "\\":
                esc_flag = True
            elif ch == q:
                in_str = False
            continue
        if ch in ('"', "'", "`"):
            in_str = True
            q = ch
        elif ch == "-" and line[idx + 1] == "-":
            return line[:idx].rstrip(), line[idx + 2 :].strip()
    return line.rstrip(), ""


def _clean_const_val(val: str | None) -> str:
    if not val:
        return ""
    v = val.strip().rstrip(",").strip()
    if len(v) > 42 or "_bind_" in v or "define_c_" in v or "open_dll" in v:
        return ""
    return v


def parse_euphoria_module(path: Path) -> dict[str, Any]:
    lines = path.read_text(encoding="utf-8", errors="replace").splitlines()
    namespace = ""
    module_doc = ""
    items: list[dict[str, Any]] = []  # ordered: sections, routines, builtins, const_groups, vars
    seen_routines: dict[str, dict[str, Any]] = {}
    seen_consts: dict[str, dict[str, Any]] = {}
    current_section = "General"
    const_group: dict[str, Any] | None = None

    def flush_const_group() -> None:
        nonlocal const_group
        if const_group and const_group["entries"]:
            items.append(const_group)
        const_group = None

    def add_const(name: str, kind: str, doc: str, val: str, line_no: int) -> None:
        nonlocal const_group
        if name in seen_consts:
            ex = seen_consts[name]
            if val and not ex["value"]:
                ex["value"] = val
            elif val and val != ex["value"] and val not in ex["value"].split(" / "):
                ex["value"] = f"{ex['value']} / {val}"
            if doc and not ex["doc"]:
                ex["doc"] = doc
            return
        entry = {"name": name, "kind": kind, "doc": doc, "value": val, "line": line_no}
        seen_consts[name] = entry
        if const_group is None or const_group["section"] != current_section:
            flush_const_group()
            const_group = {"type": "const_group", "section": current_section, "entries": []}
        const_group["entries"].append(entry)

    saw_code = False
    i = 0
    n = len(lines)
    doc_buf: list[str] = []
    in_doc = False
    in_section = False

    while i < n:
        line = lines[i]
        stripped = line.strip()

        # Section / module header (--****) OR built-in docblock (--****\n-- [Signature:]\n-- <built-in> ...)
        if stripped.startswith("--****"):
            flush_const_group()
            # Collect ALL contiguous comment lines (stopping at another --**** or --**)
            sec_lines: list[str] = []
            rest0 = stripped[6:].strip()
            if rest0:
                sec_lines.append("-- " + rest0)
            j = i + 1
            bi_match = None
            while j < n and lines[j].strip().startswith("--") and not lines[j].strip().startswith("--****") and not lines[j].strip().startswith("--**"):
                m_bi_inner = _BUILTIN_RE.match(lines[j])
                if m_bi_inner and bi_match is None:
                    bi_match = m_bi_inner
                else:
                    sec_lines.append(lines[j])
                j += 1
            if bi_match is not None:
                saw_code = True
                bkind, bname, brest = bi_match.group(1), bi_match.group(2), bi_match.group(3).strip()
                sig = f"<built-in> {bkind} {bname}" + (f" {brest}" if brest and not brest.startswith("(") else brest)
                # Strip redundant "Signature:" / "Description:" / "@[q_print|]" header noise
                cleaned_bi_lines = []
                for sl in sec_lines:
                    sb = _strip_doc_line(sl)
                    if sb.strip() in ("Signature:", "**Signature:**", "Description:", "**Description:**"):
                        continue
                    if re.match(r"^@\[[^\]]+\]$", sb.strip()):
                        continue
                    cleaned_bi_lines.append(sb)
                while cleaned_bi_lines and not cleaned_bi_lines[0].strip():
                    cleaned_bi_lines.pop(0)
                while cleaned_bi_lines and not cleaned_bi_lines[-1].strip():
                    cleaned_bi_lines.pop()
                # Replace any earlier @nodoc@ shim or non-builtin duplicate
                rec = {
                    "type": "routine",
                    "kind": bkind,
                    "visibility": "built-in",
                    "is_builtin": True,
                    "name": bname,
                    "signature": sig,
                    "doc": "\n".join(cleaned_bi_lines),
                    "section": current_section,
                    "line": i + 1,
                    "anchor": sym_anchor(bname),
                }
                if bname in seen_routines and not seen_routines[bname]["is_builtin"]:
                    # Replace non-builtin @nodoc@ entry in items
                    old = seen_routines[bname]
                    if old in items:
                        items.remove(old)
                seen_routines[bname] = rec
                items.append(rec)
                doc_buf = []
                in_doc = False
                i = j
                continue
            if not sec_lines:
                i = j
                continue
            text_block = _clean_doc_block(sec_lines)
            if not saw_code and not module_doc and not text_block.startswith("## "):
                module_doc = text_block
            else:
                first_ln = text_block.splitlines()[0] if text_block else ""
                hm = re.match(r"^(#{1,4})\s+(.*)$", first_ln)
                if hm:
                    stitle = hm.group(2).strip()
                    sbody = "\n".join(text_block.splitlines()[1:]).strip()
                    current_section = stitle
                    items.append({"type": "section", "title": stitle, "doc": sbody, "level": len(hm.group(1))})
                elif text_block:
                    items.append({"type": "note", "doc": text_block})
            doc_buf = []
            in_doc = False
            i = j
            continue

        # Declaration docblock (--**)
        if stripped.startswith("--**"):
            in_doc = True
            doc_buf.append(line)
            i += 1
            continue

        if in_doc:
            m_bi = _BUILTIN_RE.match(line)
            if m_bi:
                saw_code = True
                flush_const_group()
                bkind, bname, brest = m_bi.group(1), m_bi.group(2), m_bi.group(3).strip()
                sig = f"<built-in> {bkind} {bname}" + (f" {brest}" if brest and not brest.startswith("(") else brest)
                if bname not in seen_routines:
                    rec = {
                        "type": "routine",
                        "kind": bkind,
                        "visibility": "built-in",
                        "is_builtin": True,
                        "name": bname,
                        "signature": sig,
                        "doc": _clean_doc_block(doc_buf),
                        "section": current_section,
                        "line": i + 1,
                        "anchor": sym_anchor(bname),
                    }
                    seen_routines[bname] = rec
                    items.append(rec)
                doc_buf = []
                in_doc = False
                i += 1
                continue
            if stripped.startswith("--"):
                doc_buf.append(line)
                i += 1
                continue
            if stripped == "":
                # Keep doc_buf briefly across single blank line for module_doc check
                if not saw_code and not module_doc and doc_buf:
                    module_doc = _clean_doc_block(doc_buf)
                    doc_buf = []
                in_doc = False
                i += 1
                continue
            in_doc = False

        # Standalone -- <built-in> without preceding --**
        m_bi = _BUILTIN_RE.match(line)
        if m_bi:
            saw_code = True
            flush_const_group()
            bkind, bname, brest = m_bi.group(1), m_bi.group(2), m_bi.group(3).strip()
            sig = f"<built-in> {bkind} {bname}" + (f" {brest}" if brest and not brest.startswith("(") else brest)
            if bname not in seen_routines:
                rec = {
                    "type": "routine",
                    "kind": bkind,
                    "visibility": "built-in",
                    "is_builtin": True,
                    "name": bname,
                    "signature": sig,
                    "doc": _clean_doc_block(doc_buf),
                    "section": current_section,
                    "line": i + 1,
                    "anchor": sym_anchor(bname),
                }
                seen_routines[bname] = rec
                items.append(rec)
            doc_buf = []
            i += 1
            continue

        # Namespace declaration
        m_ns = _NS_RE.match(line)
        if m_ns and not namespace:
            if not module_doc and doc_buf and not saw_code:
                module_doc = _clean_doc_block(doc_buf)
                doc_buf = []
            namespace = m_ns.group(1)
            saw_code = True
            i += 1
            continue

        if not saw_code and stripped.startswith(("include ", "public include ", "with ", "without ")):
            saw_code = True
            doc_buf = []
            i += 1
            continue

        # Public/export/global routine
        m_rt = _RT_START_RE.match(line)
        if m_rt:
            saw_code = True
            flush_const_group()
            vis, rkind, rname, rest = m_rt.group(1), m_rt.group(2), m_rt.group(3), m_rt.group(4)
            depth = 1 + rest.count("(") - rest.count(")")
            parts = [rest]
            j = i
            while depth > 0 and j + 1 < n:
                j += 1
                nxt = lines[j].split("--")[0].strip()
                depth += nxt.count("(") - nxt.count(")")
                parts.append(nxt)
            joined = " ".join(p.strip() for p in parts)
            cidx = joined.rfind(")")
            params = re.sub(r"\s+", " ", joined[:cidx].strip() if cidx >= 0 else joined.strip())
            sig = f"{vis} {rkind} {rname}({params})"
            doc = _clean_doc_block(doc_buf)
            if "@nodoc@" in doc:
                doc_buf = []
                i = j + 1
                continue
            if rname in seen_routines:
                if doc and not seen_routines[rname]["doc"]:
                    seen_routines[rname]["doc"] = doc
            else:
                rec = {
                    "type": "routine",
                    "kind": rkind,
                    "visibility": vis,
                    "is_builtin": False,
                    "name": rname,
                    "signature": sig,
                    "doc": doc,
                    "section": current_section,
                    "line": i + 1,
                    "anchor": sym_anchor(rname),
                }
                seen_routines[rname] = rec
                items.append(rec)
            doc_buf = []
            i = j + 1
            continue

        # Public/export/global constant/enum
        m_c = _CONST_RE.match(line)
        if m_c:
            saw_code = True
            ckind, tail = m_c.group(2), m_c.group(3).strip()
            block_doc = _clean_doc_block(doc_buf)
            doc_buf = []
            if tail and not tail.startswith("--"):
                code_part, icmt = _split_inline_comment(tail)
                cm = _CONST_ITEM_RE.match(code_part)
                if cm:
                    add_const(cm.group(1), ckind, block_doc or icmt, _clean_const_val(cm.group(2)), i + 1)
                if not code_part.rstrip().endswith(","):
                    i += 1
                    continue
            j = i + 1
            item_doc: list[str] = []
            while j < n:
                l2 = lines[j].strip()
                if not l2:
                    j += 1
                    continue
                if l2.startswith("--"):
                    if l2.startswith("--****"):
                        break
                    item_doc.append(lines[j])
                    j += 1
                    continue
                if l2 == "$":
                    j += 1
                    break
                if l2.startswith(("ifdef ", "elsedef", "elsifdef ", "end ifdef")):
                    j += 1
                    continue
                code_part, icmt = _split_inline_comment(l2)
                cm = _CONST_ITEM_RE.match(code_part)
                if cm:
                    cdoc = _clean_doc_block(item_doc) or icmt or block_doc
                    add_const(cm.group(1), ckind, cdoc, _clean_const_val(cm.group(2)), j + 1)
                    item_doc = []
                    if not code_part.rstrip().endswith(","):
                        if j + 1 < n:
                            nxt_s = lines[j + 1].strip()
                            if not nxt_s.startswith("--") and nxt_s != "$":
                                j += 1
                                break
                    j += 1
                    continue
                break
            i = j
            continue

        # Public variable
        m_v = _VAR_RE.match(line)
        if m_v:
            saw_code = True
            vis, vtype, vname, vval = m_v.group(1), m_v.group(2), m_v.group(3), m_v.group(4)
            add_const(vname, f"variable ({vtype})", _clean_doc_block(doc_buf), _clean_const_val(vval), i + 1)
            doc_buf = []
            i += 1
            continue

        if stripped and not stripped.startswith(("ifdef ", "elsedef", "elsifdef ", "end ifdef")):
            saw_code = True
            if not stripped.startswith("--"):
                doc_buf = []

        i += 1

    flush_const_group()
    return {
        "path": str(path),
        "namespace": namespace,
        "module_doc": module_doc,
        "items": items,
        "routines": [x for x in items if x["type"] == "routine" and not x["is_builtin"]],
        "builtins": [x for x in items if x["type"] == "routine" and x["is_builtin"]],
        "constants": [e for x in items if x["type"] == "const_group" for e in x["entries"]],
    }


def extract_demo_doc(path: Path) -> tuple[str, str, str]:
    """Return (title, markdown_overview, source_code) for a demo .ex/.exw file."""
    text = path.read_text(encoding="utf-8", errors="replace")
    lines = text.splitlines()
    header_lines: list[str] = []
    i = 0
    while i < len(lines) and (lines[i].strip().startswith("--") or (not lines[i].strip() and header_lines)):
        if not lines[i].strip() and header_lines:
            # Stop at blank line if next line is not a comment
            if i + 1 >= len(lines) or not lines[i + 1].strip().startswith("--"):
                break
        if lines[i].strip().startswith("--"):
            s = _strip_doc_line(lines[i])
            if not lines[i].strip().startswith("--****"):
                header_lines.append(s)
        i += 1
    md = "\n".join(header_lines).strip()
    title = path.name
    for ln in md.splitlines():
        st = ln.strip().lstrip("#").strip()
        if st:
            title = st[:80]
            break
    return title, md, text


# ---------------------------------------------------------------------------
# Linter & Example Tester
# ---------------------------------------------------------------------------

def lint_file(path: Path) -> list[str]:
    issues: list[str] = []
    text = path.read_text(encoding="utf-8", errors="replace")
    lines = text.splitlines()
    is_eu = path.suffix in (".e", ".ew")

    if is_eu:
        in_fence = False
        doc_start = -1
        for idx, line in enumerate(lines):
            st = line.strip()
            if st.startswith("--") and not st.startswith("--****"):
                body = _strip_doc_line(line)
                if body.strip().startswith("```"):
                    in_fence = not in_fence
                if not in_fence:
                    for desc, rx in CREOLE_CHECK_RES:
                        if rx.search(body):
                            # Ignore `##` inside markdown heading check (headings start with #)
                            if "inline ##code##" in desc and body.lstrip().startswith("## "):
                                continue
                            issues.append(f"{path}:{idx+1}: {desc}: {body[:80]}")
                if st.startswith("--**"):
                    doc_start = idx
                # Check blank line gap between --** docblock and public declaration
                if doc_start >= 0 and idx + 2 < len(lines) and lines[idx + 1].strip() == "":
                    nxt2 = lines[idx + 2]
                    if _RT_START_RE.match(nxt2):
                        issues.append(f"{path}:{idx+3}: blank line between --** docblock and declaration (breaks eumt-lsp hover)")
                        doc_start = -1
            elif st == "":
                continue
            else:
                if in_fence:
                    issues.append(f"{path}:{idx+1}: unclosed fenced code block inside doc comment")
                    in_fence = False
                doc_start = -1
        if in_fence:
            issues.append(f"{path}: unclosed fenced code block at EOF")
    else:
        in_fence = False
        for idx, line in enumerate(lines):
            st = line.strip()
            if st.startswith("```"):
                in_fence = not in_fence
                continue
            if not in_fence:
                for desc, rx in CREOLE_CHECK_RES:
                    if rx.search(line):
                        if "inline ##code##" in desc and st.startswith("## "):
                            continue
                        issues.append(f"{path}:{idx+1}: {desc}: {st[:80]}")
        if in_fence:
            issues.append(f"{path}: unclosed fenced code block at EOF")
    return issues


def test_runnable_examples(root: Path, md_blobs: list[tuple[str, str]]) -> list[str]:
    eui_bin = root / "source" / "build-linux-x64" / "eui"
    if not eui_bin.is_file():
        which = shutil.which("eui")
        if which:
            eui_bin = Path(which)
        else:
            return ["SKIP: eui binary not found for --test-examples"]

    failures: list[str] = []
    tested = 0
    fence_re = re.compile(r"```euphoria[^\n]*\n([\s\S]*?)```")
    inc_dir = root / "include"

    with tempfile.TemporaryDirectory(prefix="emt_docex_") as tmpdir:
        tmp = Path(tmpdir)
        for label, md in md_blobs:
            for idx, m in enumerate(fence_re.finditer(md)):
                code = m.group(1)
                # Only syntax-check self-contained examples that explicitly include std/ or euphoria/
                if not re.search(r"^\s*include\s+(?:std|euphoria)/", code, re.M):
                    continue
                if "..." in code or "<" in code and ">" in code and re.search(r"<[a-z_]+>", code):
                    continue
                if "win32/" in code or "user32.dll" in code or "kernel32.dll" in code:
                    continue
                tested += 1
                ex_path = tmp / f"ex_{tested}.ex"
                ex_path.write_text(code, encoding="utf-8")
                res = subprocess.run(
                    [str(eui_bin), "-batch", "-test", "-no-exerr", "-i", str(inc_dir), str(ex_path)],
                    cwd=str(tmp),
                    capture_output=True,
                    text=True,
                    stdin=subprocess.DEVNULL,
                )
                if res.returncode != 0:
                    err = (res.stderr or res.stdout).strip().splitlines()[:3]
                    failures.append(f"{label} (example #{idx+1}): {' | '.join(err)}")
    print(f"Examples syntax-checked via eui -test: {tested} ({len(failures)} failure(s))")
    return failures


# ---------------------------------------------------------------------------
# HTML Shell Rendering (3-Column Responsive Portal + Search Modal)
# ---------------------------------------------------------------------------

SHELL_JS = """(function(){
function syncBtn(){var b=document.getElementById('emt-theme-btn');if(!b)return;var d=document.documentElement.dataset.theme==='dark';b.textContent=d?'Light':'Dark';b.setAttribute('aria-pressed',d?'true':'false');}
window.euToggleTheme=function(){var n=document.documentElement.dataset.theme==='dark'?'light':'dark';document.documentElement.dataset.theme=n;try{localStorage.setItem('emt-docs-theme',n);}catch(e){}syncBtn();};
window.euToggleSidebar=function(){var s=document.getElementById('sidebar');if(s)s.classList.toggle('open');};
window.euCopyCode=function(btn){var pre=btn.closest('.code-block').querySelector('pre code');if(!pre)return;var txt=pre.textContent;function ok(){btn.textContent='Copied';setTimeout(function(){btn.textContent='Copy';},1200);}if(navigator.clipboard&&navigator.clipboard.writeText){navigator.clipboard.writeText(txt).then(ok,function(){});}else{var ta=document.createElement('textarea');ta.value=txt;document.body.appendChild(ta);ta.select();try{document.execCommand('copy');ok();}catch(e){}document.body.removeChild(ta);}};
syncBtn();

// Search modal
var modal=document.getElementById('search-modal');
var input=document.getElementById('search-input');
var list=document.getElementById('search-results');
var base=window.EMT_REL_BASE||'';
function esc(s){return String(s).replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;').replace(/"/g,'&quot;');}
window.euOpenSearch=function(){if(!modal)return;modal.classList.add('open');if(input){input.focus();input.select();render('');}};
window.euCloseSearch=function(){if(modal)modal.classList.remove('open');};
function render(q){
  if(!list)return;
  var data=window.EMT_SEARCH_INDEX||[];
  q=(q||'').trim().toLowerCase();
  if(!q){list.innerHTML='<div class="search-empty">Type to search modules, routines, built-ins, guides, and extensions…</div>';return;}
  var scored=[];
  for(var i=0;i<data.length;i++){
    var it=data[i],t=(it.t||'').toLowerCase(),d=(it.d||'').toLowerCase(),k=(it.k||'').toLowerCase();
    var sc=0;
    if(t===q)sc=100;
    else if(t.indexOf(q)===0)sc=80;
    else if(t.indexOf(q)!==-1)sc=55;
    else if(k.indexOf(q)!==-1)sc=35;
    else if(d.indexOf(q)!==-1)sc=20;
    if(sc>0)scored.push({s:sc,it:it});
  }
  scored.sort(function(a,b){return b.s-a.s||(a.it.t||'').localeCompare(b.it.t||'');});
  if(!scored.length){list.innerHTML='<div class="search-empty">No matches for <strong>'+esc(q)+'</strong>.</div>';return;}
  var lim=Math.min(scored.length,25),h='';
  for(var j=0;j<lim;j++){
    var r=scored[j].it;
    h+='<a class="search-item" href="'+esc(base+r.u)+'"><div class="search-item-main"><div class="search-item-title">'+esc(r.t)+'</div><div class="search-item-desc">'+esc(r.d||'')+'</div></div><span class="search-item-cat">'+esc(r.c||r.k||'')+'</span></a>';
  }
  list.innerHTML=h;
}
if(input)input.addEventListener('input',function(){render(input.value);});
if(modal)modal.addEventListener('click',function(e){if(e.target===modal)window.euCloseSearch();});
document.addEventListener('keydown',function(e){
  if((e.ctrlKey||e.metaKey)&&e.key.toLowerCase()==='k'){e.preventDefault();window.euOpenSearch();}
  else if(e.key==='/'&&document.activeElement.tagName!=='INPUT'&&document.activeElement.tagName!=='TEXTAREA'){e.preventDefault();window.euOpenSearch();}
  else if(e.key==='Escape'){window.euCloseSearch();var s=document.getElementById('sidebar');if(s)s.classList.remove('open');}
});

// Right TOC scroll-spy
var tocLinks=document.querySelectorAll('.page-toc a');
if(tocLinks.length&&'IntersectionObserver' in window){
  var map={};
  tocLinks.forEach(function(a){var id=a.getAttribute('href').slice(1);map[id]=a;});
  var obs=new IntersectionObserver(function(entries){
    entries.forEach(function(en){
      if(en.isIntersecting){
        tocLinks.forEach(function(a){a.classList.remove('active');});
        if(map[en.target.id])map[en.target.id].classList.add('active');
      }
    });
  },{rootMargin:'-80px 0px -70% 0px'});
  Object.keys(map).forEach(function(id){var el=document.getElementById(id);if(el)obs.observe(el);});
}
})();"""


def render_sidebar_html(manifest: dict[str, Any], active_id: str, rel_base: str = "") -> str:
    parts: list[str] = []
    for sec in manifest["sections"]:
        sid = sec["id"]
        stitle = sec["title"]
        is_open = False
        inner: list[str] = []

        if "pages" in sec:
            for p in sec["pages"]:
                if p["id"] == active_id:
                    is_open = True
                cls = ' class="active"' if p["id"] == active_id else ""
                inner.append(f'<li><a href="{rel_base}{p["id"]}.html"{cls}>{esc(p["title"])}</a></li>')
        elif sid == "api":
            if active_id in ("apiref", "builtins", "key_index"):
                is_open = True
            inner.append(f'<li><a href="{rel_base}apiref.html"{" class=\"active\"" if active_id=="apiref" else ""}>API Overview</a></li>')
            inner.append(f'<li><a href="{rel_base}builtins.html"{" class=\"active\"" if active_id=="builtins" else ""}>Built-In Routines</a></li>')
            for cat in sec["categories"]:
                inner.append(f'<li class="sb-sub">{esc(cat["title"])}</li>')
                for mod in cat["modules"]:
                    if mod["id"] == active_id:
                        is_open = True
                    cls = ' class="active"' if mod["id"] == active_id else ""
                    dot = ""
                    if mod.get("thread_safety") == "deprecated":
                        dot = '<span class="sb-dot sb-dot-dep" title="Deprecated"></span>'
                    elif mod.get("thread_safety") == "thread-safe":
                        dot = '<span class="sb-dot sb-dot-safe" title="Thread-Safe"></span>'
                    inner.append(f'<li><a href="{rel_base}{mod["id"]}.html"{cls}><span>{esc(mod["title"])}</span>{dot}</a></li>')
        elif sid == "demos":
            if active_id == "demos" or active_id.startswith("demo_"):
                is_open = True
            inner.append(f'<li><a href="{rel_base}demos.html"{" class=\"active\"" if active_id=="demos" else ""}>All Bundled Demos</a></li>')
        elif sid == "releases":
            if active_id == "relnotes" or active_id.startswith("release_"):
                is_open = True
            inner.append(f'<li><a href="{rel_base}relnotes.html"{" class=\"active\"" if active_id=="relnotes" else ""}>All Release Notes</a></li>')
            for cur in sec.get("current", []):
                if cur["id"] == active_id:
                    is_open = True
                cls = ' class="active"' if cur["id"] == active_id else ""
                inner.append(f'<li><a href="{rel_base}{cur["id"]}.html"{cls}>{esc(cur["title"])}</a></li>')

        open_attr = " open" if (is_open or sid in ("intro", "guides")) else ""
        parts.append(f'<details{open_attr}><summary>{esc(stitle)}</summary><ul>{"".join(inner)}</ul></details>')
    parts.append("<!-- BUNDLE_EXT_SIDEBAR -->")
    return "\n".join(parts)


def render_html_page(
    *,
    title: str,
    version: str,
    body_html: str,
    sidebar_html: str,
    toc: list[tuple[int, str, str]],
    breadcrumbs: list[tuple[str, str | None]],
    prev_page: tuple[str, str] | None = None,
    next_page: tuple[str, str] | None = None,
    rel_base: str = "",
    canonical_url: str = "",
    description: str = "",
    pdf_filename: str = "euphoriamt-1.0.0-manual.pdf",
) -> str:
    bc_html = " / ".join(
        f'<a href="{esc(u)}">{esc(lbl)}</a>' if u else f"<span>{esc(lbl)}</span>"
        for lbl, u in breadcrumbs
    )
    toc_html = ""
    if toc:
        items = "".join(
            f'<li class="toc-l{lvl}"><a href="#{esc(hid)}">{esc(txt)}</a></li>'
            for lvl, txt, hid in toc
        )
        toc_html = f'<aside class="page-toc" aria-label="On this page"><div class="page-toc-title">On this page</div><ul>{items}</ul></aside>'
    else:
        toc_html = '<aside class="page-toc" aria-hidden="true"></aside>'

    pn_html = ""
    if prev_page or next_page:
        pl = (
            f'<a class="pn-prev" href="{esc(prev_page[1])}"><span class="pn-label">&larr; Previous</span><span class="pn-title">{esc(prev_page[0])}</span></a>'
            if prev_page else "<span></span>"
        )
        nl = (
            f'<a class="pn-next" href="{esc(next_page[1])}"><span class="pn-label">Next &rarr;</span><span class="pn-title">{esc(next_page[0])}</span></a>'
            if next_page else "<span></span>"
        )
        pn_html = f'<nav class="page-nav" aria-label="Page pagination">{pl}{nl}</nav>'

    meta_tags = ""
    if description:
        meta_tags += f'\t<meta name="description" content="{esc(description[:160])}" />\n'
        meta_tags += f'\t<meta property="og:description" content="{esc(description[:160])}" />\n'
    if canonical_url:
        meta_tags += f'\t<link rel="canonical" href="{esc(canonical_url)}" />\n'
        meta_tags += f'\t<meta property="og:url" content="{esc(canonical_url)}" />\n'
    meta_tags += f'\t<meta property="og:title" content="{esc(title)} — Euphoria MT {esc(version)} Docs" />\n'

    return f"""<!DOCTYPE html>
<html lang="en" data-theme="light">
<head>
\t<meta charset="utf-8" />
\t<meta name="viewport" content="width=device-width, initial-scale=1" />
\t<meta name="theme-color" content="#0B0F19" />
\t<title>{esc(title)} — Euphoria MT {esc(version)} Docs</title>
{meta_tags}\t<link rel="icon" type="image/svg+xml" href="{FAVICON_DATA_URI}" />
\t<script>
\t(function(){{try{{var t=localStorage.getItem('emt-docs-theme');document.documentElement.dataset.theme=(t==='dark')?'dark':'light';}}catch(e){{document.documentElement.dataset.theme='light';}}}})();
\twindow.EMT_REL_BASE='{rel_base}';
\t</script>
\t<link rel="stylesheet" href="{rel_base}style.css" />
\t<script src="{rel_base}js/search-index.js" defer></script>
\t<script src="{rel_base}js/docs.js" defer></script>
</head>
<body>
\t<div class="eco-bar">
\t\t<div class="eco-bar-inner">
\t\t\t<div class="eco-links">
\t\t\t\t<a href="https://euphoriamt.org">Euphoria MT</a>
\t\t\t\t<a class="eco-active" href="{rel_base}index.html"><span class="eco-dot" aria-hidden="true"></span>Docs</a>
\t\t\t\t<a href="https://archive.euphoriamt.org">Archive</a>
\t\t\t</div>
\t\t\t<div class="eco-meta">docs.euphoriamt.org</div>
\t\t</div>
\t</div>
\t<div class="brand-ribbon" aria-hidden="true"></div>

\t<header class="site-header">
\t\t<div class="site-header-inner">
\t\t\t<div class="header-left">
\t\t\t\t<button type="button" class="sidebar-toggle" onclick="euToggleSidebar()" aria-label="Toggle navigation">&#9776;</button>
\t\t\t\t<a class="brand-link" href="{rel_base}index.html">
\t\t\t\t\t<span class="brand-mark">{BRAND_SVG}</span>
\t\t\t\t\t<span><span class="brand-title">Euphoria <span class="brand-mt">MT</span></span><br/><span class="brand-ver">v{esc(version)} Docs</span></span>
\t\t\t\t</a>
\t\t\t</div>
\t\t\t<div class="header-right">
\t\t\t\t<nav class="quick-nav" aria-label="Quick navigation">
\t\t\t\t\t<a href="{rel_base}index.html">Home</a>
\t\t\t\t\t<a href="{rel_base}threading.html">Threading</a>
\t\t\t\t\t<a href="{rel_base}apiref.html">API</a>
\t\t\t\t\t<a href="{rel_base}builtins.html">Built-ins</a>
\t\t\t\t\t<a href="{rel_base}key_index.html">Index</a>
\t\t\t\t\t<a href="{rel_base}{esc(pdf_filename)}">PDF</a>
\t\t\t\t\t<!-- BUNDLE_EXT_NAV -->
\t\t\t\t</nav>
\t\t\t\t<button type="button" class="search-trigger" onclick="euOpenSearch()" aria-label="Search docs">Search <kbd>Ctrl+K</kbd></button>
\t\t\t\t<button type="button" class="theme-toggle" id="emt-theme-btn" onclick="euToggleTheme()" aria-label="Toggle Light/Dark theme">Dark</button>
\t\t\t</div>
\t\t</div>
\t</header>

\t<div class="layout">
\t\t<aside class="sidebar" id="sidebar" aria-label="Documentation navigation">
{sidebar_html}
\t\t</aside>

\t\t<main class="content-wrap">
\t\t\t<article class="article">
\t\t\t\t<div class="breadcrumbs">{bc_html}</div>
{body_html}
\t\t\t</article>
{pn_html}
\t\t</main>

\t\t{toc_html}
\t</div>

\t<footer class="site-footer">
\t\t<div class="site-footer-inner">
\t\t\t<div><strong>Euphoria <span class="brand-mt">MT</span></strong> v{esc(version)} &bull; Built on the OpenEuphoria legacy</div>
\t\t\t<div class="footer-links">
\t\t\t\t<a href="https://euphoriamt.org">euphoriamt.org</a><span class="footer-sep">|</span>
\t\t\t\t<a href="https://github.com/xfox26/EuphoriaMT">GitHub</a><span class="footer-sep">|</span>
\t\t\t\t<a href="{rel_base}llms.txt">llms.txt</a><span class="footer-sep">|</span>
\t\t\t\t<a href="{rel_base}docs-index.json">docs-index.json</a><span class="footer-sep">|</span>
\t\t\t\t<a href="{rel_base}print.html">Print View</a><span class="footer-sep">|</span>
\t\t\t\t<a href="{rel_base}key_index.html">Index</a>
\t\t\t\t<!-- BUNDLE_EXT_FOOTER -->
\t\t\t</div>
\t\t</div>
\t</footer>

\t<div class="search-modal" id="search-modal" role="dialog" aria-modal="true" aria-label="Search documentation">
\t\t<div class="search-dialog">
\t\t\t<div class="search-input-row">
\t\t\t\t<span>&#128269;</span>
\t\t\t\t<input id="search-input" type="search" autocomplete="off" placeholder="Search thread_create, find, std/map, json_decode, guides…" />
\t\t\t\t<button type="button" class="copy-btn" onclick="euCloseSearch()">Esc</button>
\t\t\t</div>
\t\t\t<div class="search-results-list" id="search-results"></div>
\t\t</div>
\t</div>
</body>
</html>
"""


# ---------------------------------------------------------------------------
# PDF Rendering (Auto-Detect WeasyPrint / Chrome / WSL2 Chrome)
# ---------------------------------------------------------------------------

def render_pdf(print_html: Path, pdf_out: Path) -> bool:
    pdf_out.parent.mkdir(parents=True, exist_ok=True)

    # 1. WeasyPrint CLI
    wp_bin = shutil.which("weasyprint")
    if wp_bin:
        print(f"Rendering PDF via weasyprint -> {pdf_out}")
        res = subprocess.run([wp_bin, str(print_html), str(pdf_out)], capture_output=True, text=True)
        if res.returncode == 0 and pdf_out.is_file() and pdf_out.stat().st_size > 1000:
            return True
        print(f"WARNING: weasyprint failed: {res.stderr[:300]}")

    # 2. WeasyPrint Python module
    try:
        import weasyprint  # type: ignore
        print(f"Rendering PDF via python weasyprint -> {pdf_out}")
        weasyprint.HTML(filename=str(print_html)).write_pdf(str(pdf_out))
        if pdf_out.is_file() and pdf_out.stat().st_size > 1000:
            return True
    except Exception:
        pass

    # 3. Linux Chromium / Google Chrome
    for cand in ("google-chrome", "google-chrome-stable", "chromium", "chromium-browser"):
        cbin = shutil.which(cand)
        if cbin:
            print(f"Rendering PDF via {cand} -> {pdf_out}")
            res = subprocess.run(
                [cbin, "--headless=new", "--disable-gpu", "--no-sandbox",
                 "--no-pdf-header-footer", f"--print-to-pdf={pdf_out}", f"file://{print_html.resolve()}"],
                capture_output=True, text=True, timeout=180,
            )
            if res.returncode == 0 and pdf_out.is_file() and pdf_out.stat().st_size > 1000:
                return True

    # 4. WSL2 Windows Chrome / Edge interop
    win_browsers = [
        "/mnt/c/Program Files/Google/Chrome/Application/chrome.exe",
        "/mnt/c/Program Files (x86)/Microsoft/Edge/Application/msedge.exe",
    ]
    for wb in win_browsers:
        if not Path(wb).is_file():
            continue
        if not shutil.which("wslpath"):
            continue
        print(f"Rendering PDF via WSL2 interop ({Path(wb).name}) -> {pdf_out}")
        # Stage HTML + CSS onto Windows-accessible TEMP to avoid \\wsl.localhost quirks
        wtmp_res = subprocess.run(
            ["cmd.exe", "/c", "echo %TEMP%"],
            cwd="/mnt/c",
            capture_output=True,
            text=True,
            errors="replace",
            stdin=subprocess.DEVNULL,
        )
        win_tmp_raw = wtmp_res.stdout.strip().splitlines()[-1].strip() if wtmp_res.stdout.strip() else ""
        if not win_tmp_raw:
            continue
        lx_tmp_res = subprocess.run(["wslpath", "-u", win_tmp_raw], capture_output=True, text=True, errors="replace")
        lx_tmp = Path(lx_tmp_res.stdout.strip()) / "emt_docs_pdf_stage"
        if lx_tmp.exists():
            shutil.rmtree(lx_tmp, ignore_errors=True)
        lx_tmp.mkdir(parents=True, exist_ok=True)
        try:
            shutil.copy2(print_html, lx_tmp / "print.html")
            css_src = print_html.parent / "style.css"
            if css_src.is_file():
                shutil.copy2(css_src, lx_tmp / "style.css")
            win_in = subprocess.run(["wslpath", "-w", str(lx_tmp / "print.html")], capture_output=True, text=True, errors="replace", check=True).stdout.strip()
            win_out = subprocess.run(["wslpath", "-w", str(lx_tmp / "manual.pdf")], capture_output=True, text=True, errors="replace", check=True).stdout.strip()
            file_url = "file:///" + win_in.replace("\\", "/")
            res = subprocess.run(
                [wb, "--headless=new", "--disable-gpu", "--no-pdf-header-footer",
                 f"--print-to-pdf={win_out}", file_url],
                cwd="/mnt/c",
                capture_output=True,
                text=True,
                errors="replace",
                stdin=subprocess.DEVNULL,
                timeout=180,
            )
            staged_pdf = lx_tmp / "manual.pdf"
            if staged_pdf.is_file() and staged_pdf.stat().st_size > 1000:
                shutil.copy2(staged_pdf, pdf_out)
                return True
            print(f"WARNING: {Path(wb).name} exit={res.returncode} stderr={res.stderr[:200]}")
        finally:
            shutil.rmtree(lx_tmp, ignore_errors=True)

    return False


# ---------------------------------------------------------------------------
# Full Site Builder
# ---------------------------------------------------------------------------

def build_site(
    root: Path,
    manifest_path: Path,
    out_dir: Path,
    pdf_path: Path | None,
    strict: bool,
    check_links: bool,
    check_undoc: bool,
    test_examples: bool,
) -> int:
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    version = manifest["version"]
    base_url = manifest["base_url"].rstrip("/") + "/"
    pdf_filename = manifest.get("pdf_filename", f"euphoriamt-{version}-manual.pdf")

    out_dir.mkdir(parents=True, exist_ok=True)
    (out_dir / "js").mkdir(parents=True, exist_ok=True)
    shutil.copy2(root / "docs" / "style.css", out_dir / "style.css")
    (out_dir / "js" / "docs.js").write_text(SHELL_JS, encoding="utf-8")

    resolver = LinkResolver()
    resolver.register_page("index")
    resolver.register_page("apiref")
    resolver.register_page("builtins")
    resolver.register_page("key_index")
    resolver.register_page("demos")
    resolver.register_page("relnotes")

    # Pre-parse all manifest pages & modules to populate global symbol registry
    md_pages_data: list[tuple[dict[str, Any], str, str]] = []  # (page_meta, section_title, md_text)
    api_modules_data: list[tuple[dict[str, Any], str, dict[str, Any]]] = []
    all_builtins: list[dict[str, Any]] = []
    all_index_syms: list[tuple[str, str, str, str]] = []  # (name, page_id, anchor, module_label)
    undoc_routines: list[str] = []
    lint_errors: list[str] = []
    md_blobs_for_examples: list[tuple[str, str]] = []
    ordered_nav: list[tuple[str, str]] = []  # (title, url)

    for sec in manifest["sections"]:
        if "pages" in sec:
            for p in sec["pages"]:
                src = root / p["source"]
                if not src.is_file():
                    print(f"WARNING: Missing source {src}", file=sys.stderr)
                    continue
                if strict:
                    lint_errors.extend(lint_file(src))
                md = src.read_text(encoding="utf-8", errors="replace")
                md_pages_data.append((p, sec["title"], md))
                md_blobs_for_examples.append((p["source"], md))
                resolver.register_page(p["id"], p["source"])
                ordered_nav.append((p["title"], f"{p['id']}.html"))
        elif sec["id"] == "api":
            ordered_nav.append(("API Reference", "apiref.html"))
            ordered_nav.append(("Built-In Routines", "builtins.html"))
            for cat in sec["categories"]:
                for mod in cat["modules"]:
                    src = root / mod["source"]
                    if not src.is_file():
                        print(f"WARNING: Missing module {src}", file=sys.stderr)
                        continue
                    if strict:
                        lint_errors.extend(lint_file(src))
                    parsed = parse_euphoria_module(src)
                    resolver.register_page(mod["id"], mod["source"])
                    resolver.register_module(mod["include"], mod["id"], parsed["namespace"])
                    api_modules_data.append((mod, cat["title"], parsed))
                    ordered_nav.append((mod["title"], f"{mod['id']}.html"))
                    for r in parsed["routines"]:
                        resolver.register_symbol(r["name"], mod["id"], r["anchor"], parsed["namespace"], False)
                        all_index_syms.append((r["name"], mod["id"], r["anchor"], mod["title"]))
                        md_blobs_for_examples.append((f"{mod['source']}:{r['name']}", r["doc"]))
                        if not r["doc"].strip():
                            undoc_routines.append(f"{mod['source']}:{r['line']} {r['name']}")
                    for bi in parsed["builtins"]:
                        resolver.register_symbol(bi["name"], "builtins", bi["anchor"], "eu", True)
                        all_index_syms.append((bi["name"], "builtins", bi["anchor"], f"built-in ({mod['title']})"))
                        bi_rec = dict(bi)
                        bi_rec["module"] = mod["title"]
                        bi_rec["module_id"] = mod["id"]
                        all_builtins.append(bi_rec)
                        md_blobs_for_examples.append((f"{mod['source']}:<built-in> {bi['name']}", bi["doc"]))
                    for c in parsed["constants"]:
                        anc = sym_anchor(c["name"])
                        resolver.register_symbol(c["name"], mod["id"], anc, parsed["namespace"], False)
                        all_index_syms.append((c["name"], mod["id"], anc, mod["title"]))
        elif sec["id"] == "releases":
            for cur in sec.get("current", []):
                src = root / cur["source"]
                if not src.is_file():
                    continue
                if strict:
                    lint_errors.extend(lint_file(src))
                md = src.read_text(encoding="utf-8", errors="replace")
                md_pages_data.append((cur, sec["title"], md))
                resolver.register_page(cur["id"], cur["source"])
                ordered_nav.append((cur["title"], f"{cur['id']}.html"))

    # Deduplicate builtins by name (keep richest doc)
    bi_by_name: dict[str, dict[str, Any]] = {}
    for bi in all_builtins:
        nm = bi["name"]
        if nm not in bi_by_name or len(bi["doc"]) > len(bi_by_name[nm]["doc"]):
            bi_by_name[nm] = bi
    unique_builtins = sorted(bi_by_name.values(), key=lambda x: x["name"].lower())

    def nav_neighbors(page_url: str) -> tuple[tuple[str, str] | None, tuple[str, str] | None]:
        for idx, (_, u) in enumerate(ordered_nav):
            if u == page_url:
                prv = ordered_nav[idx - 1] if idx > 0 else None
                nxt = ordered_nav[idx + 1] if idx + 1 < len(ordered_nav) else None
                return prv, nxt
        return None, None

    search_entries: list[dict[str, str]] = []
    sitemap_urls: list[str] = [f"{base_url}index.html"]
    print_sections: list[str] = []
    llms_full_parts: list[str] = [f"# Euphoria MT {version} Documentation\n\nOfficial reference from {base_url}\n"]
    docs_index: dict[str, Any] = {
        "schema_version": 1,
        "project": "Euphoria MT",
        "version": version,
        "base_url": base_url,
        "guides": [],
        "modules": [],
        "builtins": [],
        "extensions": [],
    }

    # --- Render Markdown pages (Intro, Language, Guides, Tools, Current Release) ---
    for p, sec_title, md in md_pages_data:
        pid = p["id"]
        toc: list[tuple[int, str, str]] = []
        body = markdown_to_html(
            md, resolver, current_page_id=pid, current_source_rel=p["source"],
            check_links=check_links, toc=toc,
        )
        # Ensure h1 exists
        if "<h1" not in body:
            body = f'<h1>{esc(p["title"])}</h1>\n' + body
        prv, nxt = nav_neighbors(f"{pid}.html")
        desc = first_summary_line(md)
        page_html = render_html_page(
            title=p["title"],
            version=version,
            body_html=body,
            sidebar_html=render_sidebar_html(manifest, pid),
            toc=toc,
            breadcrumbs=[("Home", "index.html"), (sec_title, None), (p["title"], None)],
            prev_page=prv, next_page=nxt,
            canonical_url=f"{base_url}{pid}.html",
            description=desc,
            pdf_filename=pdf_filename,
        )
        (out_dir / f"{pid}.html").write_text(page_html, encoding="utf-8")
        sitemap_urls.append(f"{base_url}{pid}.html")
        search_entries.append({
            "t": p["title"], "k": "guide", "c": sec_title,
            "d": desc, "u": f"{pid}.html",
        })
        docs_index["guides"].append({
            "id": pid, "title": p["title"], "section": sec_title,
            "source": p["source"], "url": f"{pid}.html", "summary": desc,
        })
        if p.get("pdf", False):
            print_sections.append(f'<section class="print-chapter-break" id="print-{pid}">{body}</section>')
            llms_full_parts.append(f"\n---\n\n# {p['title']}\n\n{md.strip()}\n")

    # --- Render API Module pages ---
    api_overview_rows: list[str] = []
    for mod, cat_title, parsed in api_modules_data:
        mid = mod["id"]
        ns = parsed["namespace"]
        ts = mod.get("thread_safety", "isolated-per-thread")
        ts_lbl = TS_LABELS.get(ts, ts)
        used_ids: set[str] = set()
        toc: list[tuple[int, str, str]] = []
        parts: list[str] = [f'<h1 id="top">{esc(mod["title"])}</h1>']

        meta_pills = [f'<span class="meta-pill">include {esc(mod["include"])}</span>']
        if ns:
            meta_pills.append(f'<span class="meta-pill">namespace {esc(ns)}</span>')
        meta_pills.append(f'<span class="badge-ts badge-ts-{esc(ts)}">{esc(ts_lbl)}</span>')
        parts.append(f'<div class="module-meta">{"".join(meta_pills)}</div>')

        mod_desc = first_summary_line(parsed["module_doc"])
        if parsed["module_doc"]:
            # Strip leading # Heading from module_doc to avoid duplicate H1
            mdoc_lines = parsed["module_doc"].splitlines()
            if mdoc_lines and mdoc_lines[0].startswith("# "):
                mdoc_lines = mdoc_lines[1:]
            parts.append(markdown_to_html(
                "\n".join(mdoc_lines).strip(), resolver, current_page_id=mid, current_ns=ns,
                current_source_rel=mod["source"], check_links=check_links, toc=toc, used_ids=used_ids,
            ))

        llms_mod = [f"\n---\n\n# Module `{mod['include']}` (namespace `{ns}`, {ts_lbl})\n"]
        if mod_desc:
            llms_mod.append(mod_desc + "\n")

        mod_json_routines: list[dict[str, Any]] = []
        mod_json_constants: list[dict[str, Any]] = []

        for item in parsed["items"]:
            itype = item["type"]
            if itype == "section":
                shid = slugify(item["title"])
                if shid in used_ids:
                    shid += "-sec"
                used_ids.add(shid)
                parts.append(f'<h2 id="{shid}">{esc(item["title"])}<a class="anchor-link" href="#{shid}">#</a></h2>')
                toc.append((2, item["title"], shid))
                if item.get("doc"):
                    parts.append(markdown_to_html(
                        item["doc"], resolver, current_page_id=mid, current_ns=ns,
                        current_source_rel=mod["source"], check_links=check_links, used_ids=used_ids,
                    ))
            elif itype == "note":
                parts.append(markdown_to_html(
                    item["doc"], resolver, current_page_id=mid, current_ns=ns,
                    current_source_rel=mod["source"], check_links=check_links, used_ids=used_ids,
                ))
            elif itype == "const_group":
                entries = item["entries"]
                has_val = any(e["value"] for e in entries)
                rows_html = []
                for e in entries:
                    anc = sym_anchor(e["name"])
                    used_ids.add(anc)
                    d_html = render_inline(e["doc"], resolver, mid, ns, mod["source"], False, check_links) if e["doc"] else "—"
                    if has_val:
                        v_html = f'<code>{html.escape(e["value"], quote=False)}</code>' if e["value"] else "—"
                        rows_html.append(f'<tr id="{anc}"><td><code>{esc(e["name"])}</code></td><td>{v_html}</td><td>{d_html}</td></tr>')
                    else:
                        rows_html.append(f'<tr id="{anc}"><td><code>{esc(e["name"])}</code></td><td>{d_html}</td></tr>')
                    search_entries.append({
                        "t": e["name"], "k": "constant", "c": mod["title"],
                        "d": first_summary_line(e["doc"]), "u": f"{mid}.html#{anc}",
                    })
                    mod_json_constants.append({
                        "name": e["name"], "kind": e["kind"], "value": e["value"],
                        "summary": first_summary_line(e["doc"]), "url": f"{mid}.html#{anc}",
                    })
                th = "<th>Name</th><th>Value</th><th>Description</th>" if has_val else "<th>Name</th><th>Description</th>"
                parts.append(f'<div class="table-wrap"><table><thead><tr>{th}</tr></thead><tbody>{"".join(rows_html)}</tbody></table></div>')
            elif itype == "routine":
                anc = item["anchor"]
                rkind = item["kind"]
                is_bi = item["is_builtin"]
                if is_bi:
                    # Link to canonical built-in entry on builtins.html and show card inline
                    k_cls = "sym-kind sym-kind-builtin"
                    k_lbl = f"built-in {rkind}"
                else:
                    k_cls = f"sym-kind sym-kind-{rkind}"
                    k_lbl = rkind
                used_ids.add(anc)
                doc_html = markdown_to_html(
                    item["doc"], resolver, current_page_id=mid, current_ns=ns,
                    current_source_rel=mod["source"], check_links=check_links, used_ids=used_ids,
                ) if item["doc"] else '<p><em>No documentation provided yet.</em></p>'
                sig_html = render_code_block(item["signature"], "euphoria", "sym-sig")
                card_id = f"{anc}-mod" if is_bi else anc
                if is_bi:
                    toc_txt = f"{item['name']} (built-in)"
                    bi_badge_link = f'<a class="meta-pill" href="builtins.html#{anc}">Built-ins index</a>'
                else:
                    toc_txt = item["name"]
                    bi_badge_link = ""
                parts.append(
                    f'<section class="sym-card" id="{card_id}">'
                    f'<div class="sym-head"><h3 class="sym-name">{esc(item["name"])}</h3>'
                    f'<span class="{k_cls}">{esc(k_lbl)}</span>{bi_badge_link}'
                    f'<a class="anchor-link" href="#{card_id}">#</a></div>'
                    f'{sig_html}{doc_html}</section>'
                )
                toc.append((3, toc_txt, card_id))
                r_sum = first_summary_line(item["doc"])
                if not is_bi:
                    search_entries.append({
                        "t": item["name"], "k": rkind, "c": mod["title"],
                        "d": r_sum, "u": f"{mid}.html#{anc}",
                    })
                    mod_json_routines.append({
                        "name": item["name"], "kind": rkind, "signature": item["signature"],
                        "summary": r_sum, "doc": item["doc"], "url": f"{mid}.html#{anc}",
                    })
                    llms_mod.append(f"### `{item['signature']}`\n{r_sum}\n")

        body = "\n".join(parts)
        prv, nxt = nav_neighbors(f"{mid}.html")
        page_html = render_html_page(
            title=mod["title"],
            version=version,
            body_html=body,
            sidebar_html=render_sidebar_html(manifest, mid),
            toc=toc,
            breadcrumbs=[("Home", "index.html"), ("API Reference", "apiref.html"), (cat_title, None), (mod["title"], None)],
            prev_page=prv, next_page=nxt,
            canonical_url=f"{base_url}{mid}.html",
            description=mod_desc or f"API reference for {mod['include']}",
            pdf_filename=pdf_filename,
        )
        (out_dir / f"{mid}.html").write_text(page_html, encoding="utf-8")
        sitemap_urls.append(f"{base_url}{mid}.html")
        api_overview_rows.append(
            f'<tr><td><a href="{mid}.html"><code>{esc(mod["include"])}</code></a></td>'
            f'<td>{esc(cat_title)}</td>'
            f'<td><span class="badge-ts badge-ts-{esc(ts)}">{esc(ts_lbl)}</span></td>'
            f'<td>{len(parsed["routines"])} routines / {len(parsed["constants"])} consts</td>'
            f'<td>{esc(mod_desc)}</td></tr>'
        )
        docs_index["modules"].append({
            "id": mid, "title": mod["title"], "include": mod["include"],
            "namespace": ns, "category": cat_title, "thread_safety": ts,
            "url": f"{mid}.html", "summary": mod_desc,
            "routines": mod_json_routines, "constants": mod_json_constants,
        })
        if mod.get("pdf", False):
            print_sections.append(f'<section class="print-chapter-break" id="print-{mid}">{body}</section>')
            llms_full_parts.append("\n".join(llms_mod))

    # --- Render builtins.html ---
    bi_grid_rows: list[str] = []
    bi_cards: list[str] = []
    bi_toc: list[tuple[int, str, str]] = []
    for bi in unique_builtins:
        anc = bi["anchor"]
        r_sum = first_summary_line(bi["doc"])
        bi_grid_rows.append(
            f'<tr><td><a href="#{anc}"><code>{esc(bi["name"])}</code></a></td>'
            f'<td>{esc(bi["kind"])}</td>'
            f'<td><a href="{bi["module_id"]}.html">{esc(bi["module"])}</a></td>'
            f'<td>{esc(r_sum)}</td></tr>'
        )
        doc_html = markdown_to_html(bi["doc"], resolver, current_page_id="builtins", current_ns="eu", check_links=check_links) if bi["doc"] else ""
        bi_cards.append(
            f'<section class="sym-card" id="{anc}">'
            f'<div class="sym-head"><h3 class="sym-name">{esc(bi["name"])}</h3>'
            f'<span class="sym-kind sym-kind-builtin">built-in {esc(bi["kind"])}</span>'
            f'<a class="meta-pill" href="{bi["module_id"]}.html">{esc(bi["module"])}</a>'
            f'<a class="anchor-link" href="#{anc}">#</a></div>'
            f'{render_code_block(bi["signature"], "euphoria", "sym-sig")}{doc_html}</section>'
        )
        bi_toc.append((3, bi["name"], anc))
        search_entries.append({
            "t": bi["name"], "k": "built-in", "c": "eu",
            "d": r_sum, "u": f"builtins.html#{anc}",
        })
        docs_index["builtins"].append({
            "name": bi["name"], "kind": bi["kind"], "signature": bi["signature"],
            "summary": r_sum, "doc": bi["doc"], "module": bi["module"], "url": f"builtins.html#{anc}",
        })
    bi_body = (
        "<h1>Built-In Routines &amp; Types</h1>"
        f"<p>All <strong>{len(unique_builtins)}</strong> built-in routines and primitive types belong to the <code>eu</code> namespace and require no <code>include</code> statement.</p>"
        '<div class="table-wrap"><table><thead><tr><th>Name</th><th>Kind</th><th>Topic Module</th><th>Summary</th></tr></thead>'
        f'<tbody>{"".join(bi_grid_rows)}</tbody></table></div>'
        '<h2>Detailed Reference</h2>' + "\n".join(bi_cards)
    )
    (out_dir / "builtins.html").write_text(
        render_html_page(
            title="Built-In Routines", version=version, body_html=bi_body,
            sidebar_html=render_sidebar_html(manifest, "builtins"), toc=bi_toc,
            breadcrumbs=[("Home", "index.html"), ("API Reference", "apiref.html"), ("Built-In Routines", None)],
            prev_page=("API Reference", "apiref.html"), next_page=nav_neighbors("builtins.html")[1],
            canonical_url=f"{base_url}builtins.html",
            description="Complete reference for all Euphoria MT built-in routines and types.",
            pdf_filename=pdf_filename,
        ),
        encoding="utf-8",
    )
    sitemap_urls.append(f"{base_url}builtins.html")
    print_sections.append(f'<section class="print-chapter-break" id="print-builtins">{bi_body}</section>')

    # --- Render apiref.html ---
    api_body = (
        "<h1>Standard Library API Reference</h1>"
        f"<p>Euphoria MT {esc(version)} ships <strong>{len(api_modules_data)}</strong> documented standard modules and <strong>{len(unique_builtins)}</strong> built-in routines. "
        'See also <a href="builtins.html">Built-In Routines</a> and the <a href="threading.html">Native Multithreading Guide</a>.</p>'
        '<div class="callout callout-tip"><div class="callout-title">Thread-Safety Legend</div>'
        '<p><span class="badge-ts badge-ts-thread-safe">Thread-Safe</span> Safe concurrently across OS threads &nbsp; '
        '<span class="badge-ts badge-ts-isolated-per-thread">Isolated Per-Thread</span> Do not pass handles across threads &nbsp; '
        '<span class="badge-ts badge-ts-serialized">Serialized</span> External lock required &nbsp; '
        '<span class="badge-ts badge-ts-deprecated">Deprecated</span> Legacy API</p></div>'
        '<div class="table-wrap"><table><thead><tr><th>Module</th><th>Category</th><th>Thread-Safety</th><th>Exports</th><th>Summary</th></tr></thead>'
        f'<tbody>{"".join(api_overview_rows)}</tbody></table></div>'
    )
    (out_dir / "apiref.html").write_text(
        render_html_page(
            title="API Reference", version=version, body_html=api_body,
            sidebar_html=render_sidebar_html(manifest, "apiref"), toc=[],
            breadcrumbs=[("Home", "index.html"), ("API Reference", None)],
            prev_page=nav_neighbors("apiref.html")[0], next_page=("Built-In Routines", "builtins.html"),
            canonical_url=f"{base_url}apiref.html",
            description="Euphoria MT standard library API overview with thread-safety badges.",
            pdf_filename=pdf_filename,
        ),
        encoding="utf-8",
    )
    sitemap_urls.append(f"{base_url}apiref.html")

    # --- Render demos.html & individual featured demo pages ---
    demos_sec = next((s for s in manifest["sections"] if s["id"] == "demos"), None)
    demo_cards_html: list[str] = []
    if demos_sec:
        for grp in demos_sec.get("featured_dirs", []) + demos_sec.get("other_dirs", []):
            ddir = root / grp["dir"]
            if not ddir.is_dir():
                continue
            files = sorted(p for p in ddir.iterdir() if p.is_file() and p.suffix in (".ex", ".exw", ".exu"))
            if not files:
                continue
            rows: list[str] = []
            for df in files:
                title, md_ov, src_code = extract_demo_doc(df)
                did = "demo_" + slugify(f"{grp['dir']}_{df.stem}").replace("-", "_")
                rel_src = str(df.relative_to(root)).replace("\\", "/")
                d_body = (
                    f"<h1>{esc(df.name)}</h1>"
                    f'<div class="module-meta"><span class="meta-pill">{esc(rel_src)}</span></div>'
                    + (markdown_to_html(md_ov, resolver, current_page_id=did) if md_ov else "")
                    + "<h2>Source Code</h2>"
                    + render_code_block(src_code, "euphoria")
                )
                (out_dir / f"{did}.html").write_text(
                    render_html_page(
                        title=df.name, version=version, body_html=d_body,
                        sidebar_html=render_sidebar_html(manifest, did), toc=[],
                        breadcrumbs=[("Home", "index.html"), ("Demos", "demos.html"), (df.name, None)],
                        canonical_url=f"{base_url}{did}.html",
                        description=title, pdf_filename=pdf_filename,
                    ),
                    encoding="utf-8",
                )
                rows.append(f'<tr><td><a href="{did}.html"><code>{esc(rel_src)}</code></a></td><td>{esc(title)}</td></tr>')
                search_entries.append({"t": df.name, "k": "demo", "c": grp["title"], "d": title, "u": f"{did}.html"})
            demo_cards_html.append(
                f'<h2>{esc(grp["title"])}</h2>'
                '<div class="table-wrap"><table><thead><tr><th>File</th><th>Description</th></tr></thead>'
                f'<tbody>{"".join(rows)}</tbody></table></div>'
            )
    demos_body = "<h1>Bundled Demos</h1><p>Runnable examples included in the <code>demo/</code> directory.</p>" + "\n".join(demo_cards_html)
    (out_dir / "demos.html").write_text(
        render_html_page(
            title="Bundled Demos", version=version, body_html=demos_body,
            sidebar_html=render_sidebar_html(manifest, "demos"), toc=[],
            breadcrumbs=[("Home", "index.html"), ("Demos", None)],
            canonical_url=f"{base_url}demos.html", pdf_filename=pdf_filename,
        ),
        encoding="utf-8",
    )
    sitemap_urls.append(f"{base_url}demos.html")

    # --- Render relnotes.html (Current MT 1.0.0 + collapsible historical archive) ---
    hist_items: list[str] = []
    rel_dir = root / "docs" / "release"
    if rel_dir.is_dir():
        for rf in sorted(rel_dir.glob("*.txt"), reverse=True):
            txt = rf.read_text(encoding="utf-8", errors="replace").strip()
            rid = "release_" + slugify(rf.stem).replace("-", "_")
            rtitle = f"OpenEuphoria {rf.stem}"
            (out_dir / f"{rid}.html").write_text(
                render_html_page(
                    title=rtitle, version=version,
                    body_html=f'<h1>{esc(rtitle)}</h1><div class="callout callout-note"><div class="callout-title">Historical Release Note</div><p>Archived from OpenEuphoria history.</p></div>' + render_code_block(txt, "text"),
                    sidebar_html=render_sidebar_html(manifest, rid), toc=[],
                    breadcrumbs=[("Home", "index.html"), ("Release Notes", "relnotes.html"), (rtitle, None)],
                    canonical_url=f"{base_url}{rid}.html", pdf_filename=pdf_filename,
                ),
                encoding="utf-8",
            )
            hist_items.append(f'<li><a href="{rid}.html">{esc(rtitle)}</a></li>')
    rel_body = (
        "<h1>Release Notes</h1>"
        f'<h2>Current Release</h2><ul><li><a href="release_mt_1_0_0.html"><strong>Euphoria MT {esc(version)}</strong></a></li></ul>'
        '<details><summary><strong>Historical OpenEuphoria Releases (1.0.0 – 4.2.0)</strong></summary>'
        f'<ul>{"".join(hist_items)}</ul></details>'
    )
    (out_dir / "relnotes.html").write_text(
        render_html_page(
            title="Release Notes", version=version, body_html=rel_body,
            sidebar_html=render_sidebar_html(manifest, "relnotes"), toc=[],
            breadcrumbs=[("Home", "index.html"), ("Release Notes", None)],
            canonical_url=f"{base_url}relnotes.html", pdf_filename=pdf_filename,
        ),
        encoding="utf-8",
    )
    sitemap_urls.append(f"{base_url}relnotes.html")

    # --- Render key_index.html (Alphabetical symbol index) ---
    by_letter: dict[str, list[tuple[str, str, str, str]]] = {}
    for sym_t in sorted(all_index_syms, key=lambda x: x[0].lower()):
        ch = sym_t[0][0].upper()
        if not ch.isalpha():
            ch = "#"
        by_letter.setdefault(ch, []).append(sym_t)
    letters = sorted(by_letter.keys())
    letter_nav = "".join(f'<a href="#idx-{esc(ch)}">{esc(ch)}</a>' for ch in letters)
    idx_sections = []
    for ch in letters:
        ents = "".join(
            f'<div class="idx-entry"><a href="{pid}.html#{anc}"><code>{esc(nm)}</code></a>'
            f'<span class="idx-mod">{esc(mlbl)}</span></div>'
            for nm, pid, anc, mlbl in by_letter[ch]
        )
        idx_sections.append(f'<h2 id="idx-{esc(ch)}">{esc(ch)}</h2><div class="idx-grid">{ents}</div>')
    idx_body = (
        "<h1>Alphabetical Symbol Index</h1>"
        f"<p><strong>{len(all_index_syms)}</strong> routines, constants, enums, variables, and built-ins.</p>"
        f'<div class="idx-letters">{letter_nav}</div>' + "\n".join(idx_sections)
    )
    (out_dir / "key_index.html").write_text(
        render_html_page(
            title="Symbol Index", version=version, body_html=idx_body,
            sidebar_html=render_sidebar_html(manifest, "key_index"), toc=[],
            breadcrumbs=[("Home", "index.html"), ("Symbol Index", None)],
            canonical_url=f"{base_url}key_index.html", pdf_filename=pdf_filename,
        ),
        encoding="utf-8",
    )
    sitemap_urls.append(f"{base_url}key_index.html")

    # --- Render index.html (Landing Portal) ---
    index_body = f"""
<div class="hero">
  <h1>Euphoria <span class="brand-mt">MT</span> {esc(version)} Documentation</h1>
  <p>Fast, simple, safe, compiled programming with <strong>true 1:1 OS multithreading</strong>, isolated per-thread heaps, Go-style channels &amp; <code>chan_select</code>, and seamless Linux/Windows portability.</p>
  <div class="hero-actions">
    <a class="btn btn-primary" href="threading.html">Multithreading Guide</a>
    <a class="btn" href="apiref.html">API Reference</a>
    <a class="btn" href="builtins.html">Built-Ins ({len(unique_builtins)})</a>
    <a class="btn" href="{esc(pdf_filename)}">Download PDF</a>
  </div>
</div>

<h2>Explore the Documentation</h2>
<div class="card-grid">
  <a class="card" href="welcome.html"><h3>Getting Started</h3><p>Language overview, zero-config installation on 6 platforms, and running your first program.</p></a>
  <a class="card" href="threading.html"><h3>Native Multithreading</h3><p>Mailboxes, channels, <code>chan_select</code>, mutexes, condition variables, pools, and frozen sequences.</p></a>
  <a class="card" href="migration_from_oe4.html"><h3>Migrating from OE 4.x</h3><p><code>ifdef EUMT</code>, direct return discard, modern sockets, and MSVCRT notes.</p></a>
  <a class="card" href="eumt_lsp.html"><h3>IDE &amp; eumt-lsp</h3><p>Official Language Server Protocol support for VS Code, Neovim, Zed, and Helix.</p></a>
  <a class="card" href="std_thread.html"><h3>std/thread.e</h3><p>Core concurrency primitives, thread pools, and cancellation tokens.</p></a>
  <a class="card" href="demos.html"><h3>Bundled Demos</h3><p>Progressive runnable examples in <code>demo/threads/</code> and across the standard library.</p></a>
</div>

<h2>Quick Links</h2>
<ul>
  <li><a href="installing.html">Installing Euphoria MT</a> &middot; <a href="using.html">Using eui &amp; euc</a> &middot; <a href="translator.html">C Translator Guide</a></li>
  <li><a href="lang_def.html">Language Definition</a> &middot; <a href="syntax.html">Formal Syntax</a> &middot; <a href="internals.html">Runtime Internals</a></li>
  <li><a href="key_index.html">Alphabetical Symbol Index</a> &middot; <a href="relnotes.html">Release Notes</a> &middot; <a href="llms.txt">llms.txt (AI context)</a></li>
  <li><a href="docs-index.json">docs-index.json</a> &middot; <a href="print.html">Single-Page Print View</a></li>
</ul>
"""
    (out_dir / "index.html").write_text(
        render_html_page(
            title="Home", version=version, body_html=index_body,
            sidebar_html=render_sidebar_html(manifest, "index"), toc=[],
            breadcrumbs=[("Home", None)],
            next_page=("Welcome to Euphoria MT", "welcome.html"),
            canonical_url=f"{base_url}index.html",
            description=f"Official documentation for Euphoria MT {version}.",
            pdf_filename=pdf_filename,
        ),
        encoding="utf-8",
    )

    # --- Write js/search-index.js, docs-index.json, llms.txt, llms-full.txt, sitemap.xml, robots.txt ---
    (out_dir / "js" / "search-index.js").write_text(
        "window.EMT_SEARCH_INDEX=" + json.dumps(search_entries, ensure_ascii=False, separators=(",", ":")) + ";\n",
        encoding="utf-8",
    )
    (out_dir / "docs-index.json").write_text(
        json.dumps(docs_index, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )

    llms_lines = [
        f"# Euphoria MT {version}",
        "",
        "> Official documentation for Euphoria MT — a fast, simple, compiled language with true 1:1 OS multithreading, isolated per-thread heaps, Go-style channels, and cross-platform Linux/Windows support.",
        "",
        "## Core Guides",
    ]
    for g in docs_index["guides"]:
        llms_lines.append(f"- [{g['title']}]({base_url}{g['url']}): {g['summary']}")
    llms_lines.append("")
    llms_lines.append("## Standard Library Modules")
    for m in docs_index["modules"]:
        llms_lines.append(f"- [{m['include']}]({base_url}{m['url']}) (`{m['thread_safety']}`): {m['summary']}")
    llms_lines.append("")
    llms_lines.append("## Exports")
    llms_lines.append(f"- [Full Documentation (Markdown)]({base_url}llms-full.txt)")
    llms_lines.append(f"- [Structured JSON Index]({base_url}docs-index.json)")
    llms_lines.append(f"- [Built-In Routines]({base_url}builtins.html)")
    llms_lines.append(f"- [PDF Manual]({base_url}{pdf_filename})")
    (out_dir / "llms.txt").write_text("\n".join(llms_lines) + "\n", encoding="utf-8")
    (out_dir / "llms-full.txt").write_text("\n".join(llms_full_parts), encoding="utf-8")

    sm_xml = ['<?xml version="1.0" encoding="UTF-8"?>', '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">']
    for u in sorted(set(sitemap_urls)):
        sm_xml.append(f"  <url><loc>{esc(u)}</loc></url>")
    sm_xml.append("</urlset>\n")
    (out_dir / "sitemap.xml").write_text("\n".join(sm_xml), encoding="utf-8")
    (out_dir / "robots.txt").write_text(f"User-agent: *\nAllow: /\nSitemap: {base_url}sitemap.xml\n", encoding="utf-8")

    # --- Write print.html & optional PDF ---
    print_html_doc = f"""<!DOCTYPE html>
<html lang="en" data-theme="light">
<head>
  <meta charset="utf-8" />
  <title>Euphoria MT {esc(version)} Manual</title>
  <link rel="stylesheet" href="style.css" />
</head>
<body>
  <article class="article">
    <section class="print-cover">
      <div style="width:96px;height:96px;margin:0 auto 20px auto;">{BRAND_SVG}</div>
      <h1>Euphoria <span class="brand-mt">MT</span> {esc(version)}</h1>
      <p style="font-size:16pt;color:#475569;">Official Language Manual &amp; Standard Library Reference</p>
      <p style="margin-top:40px;color:#64748b;">docs.euphoriamt.org &bull; euphoriamt.org &bull; github.com/xfox26/EuphoriaMT</p>
    </section>
    {"".join(print_sections)}
  </article>
</body>
</html>
"""
    print_html_path = out_dir / "print.html"
    print_html_path.write_text(print_html_doc, encoding="utf-8")

    if pdf_path is not None:
        ok = render_pdf(print_html_path, pdf_path)
        if not ok:
            print("ERROR: Failed to render PDF (no working engine found).", file=sys.stderr)
            return 2
        header = pdf_path.read_bytes()[:5]
        if header != b"%PDF-":
            print(f"ERROR: Generated PDF {pdf_path} lacks %PDF- header!", file=sys.stderr)
            return 2
        print(f"PDF generated: {pdf_path} ({pdf_path.stat().st_size:,} bytes)")

    # --- Reporting ---
    print(f"Built Euphoria MT {version} docs in {out_dir}")
    print(f"  Pages: {len(md_pages_data)} md + {len(api_modules_data)} stdlib modules + builtins ({len(unique_builtins)}) + index + demos + releases")
    print(f"  Search entries: {len(search_entries)}")

    rc = 0
    if strict and lint_errors:
        print(f"\nSTRICT LINT ERRORS ({len(lint_errors)}):", file=sys.stderr)
        for err in lint_errors[:40]:
            print(f"  {err}", file=sys.stderr)
        if len(lint_errors) > 40:
            print(f"  ... and {len(lint_errors) - 40} more", file=sys.stderr)
        rc = 1

    if check_links and resolver.broken_links:
        print(f"\nBROKEN LINKS ({len(resolver.broken_links)}):", file=sys.stderr)
        for src_p, href in resolver.broken_links[:40]:
            print(f"  {src_p} -> {href}", file=sys.stderr)
        rc = 1

    if check_undoc and undoc_routines:
        print(f"\nUNDOCUMENTED PUBLIC ROUTINES ({len(undoc_routines)}):")
        for u in undoc_routines[:30]:
            print(f"  {u}")
        if len(undoc_routines) > 30:
            print(f"  ... and {len(undoc_routines) - 30} more")

    if test_examples:
        ex_fails = test_runnable_examples(root, md_blobs_for_examples)
        real_fails = [f for f in ex_fails if not f.startswith("SKIP:")]
        if real_fails:
            print(f"\nEXAMPLE SYNTAX FAILURES ({len(real_fails)}):", file=sys.stderr)
            for f in real_fails[:30]:
                print(f"  {f}", file=sys.stderr)
            rc = 1

    return rc


def main() -> int:
    ap = argparse.ArgumentParser(description="Build unified Euphoria MT documentation.")
    ap.add_argument("--root", default=".", help="Repository root directory")
    ap.add_argument("--manifest", default="docs/docs.json", help="Path to docs.json manifest")
    ap.add_argument("--out", default="source/build-linux-x64/html", help="Output HTML directory")
    ap.add_argument("--pdf", default=None, help="Optional output PDF file path")
    ap.add_argument("--strict", action="store_true", help="Fail on residual Creole or docblock errors")
    ap.add_argument("--check-links", action="store_true", help="Validate internal links")
    ap.add_argument("--check-undocumented", action="store_true", help="Report undocumented public routines")
    ap.add_argument("--test-examples", action="store_true", help="Syntax-check runnable examples via eui -test")
    ap.add_argument("--lint-file", nargs="+", default=None, help="Fast lint mode for specific files")
    args = ap.parse_args()

    if args.lint_file:
        all_issues: list[str] = []
        for fp in args.lint_file:
            p = Path(fp)
            if not p.is_file():
                all_issues.append(f"{fp}: file not found")
                continue
            all_issues.extend(lint_file(p))
        if all_issues:
            print(f"LINT FAIL ({len(all_issues)} issue(s)):")
            for x in all_issues:
                print(f"  {x}")
            return 1
        print(f"LINT OK ({len(args.lint_file)} file(s), 0 issues)")
        return 0

    root = Path(args.root).resolve()
    manifest_path = Path(args.manifest) if Path(args.manifest).is_absolute() else root / args.manifest
    out_dir = Path(args.out) if Path(args.out).is_absolute() else root / args.out
    pdf_path = (Path(args.pdf) if Path(args.pdf).is_absolute() else root / args.pdf) if args.pdf else None

    return build_site(
        root=root,
        manifest_path=manifest_path,
        out_dir=out_dir,
        pdf_path=pdf_path,
        strict=args.strict,
        check_links=args.check_links,
        check_undoc=args.check_undocumented,
        test_examples=args.test_examples,
    )


if __name__ == "__main__":
    raise SystemExit(main())
