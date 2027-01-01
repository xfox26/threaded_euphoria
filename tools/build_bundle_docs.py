#!/usr/bin/env python3
"""
build_bundle_docs.py — Build unified offline HTML documentation for the
Euphoria MT Bundle using the exact same layout and style.css as the
base manual (`docs/offline-template.html` + `docs/style.css`), with
Light (default) / Dark theme toggle aligned with euphoriamt.org.

Zero external Python dependencies (stdlib only).

Usage:
    python3 build_bundle_docs.py --root /path/to/extracted/bundle
"""

from __future__ import annotations

import argparse
import html
import re
from pathlib import Path

INLINE_CODE_RE = re.compile(r"`([^`]+)`")
LINK_RE = re.compile(r"\[([^\]]+)\]\(([^)]+)\)")
BOLD_RE = re.compile(r"\*\*([^*]+)\*\*")
ITALIC_RE = re.compile(r"(?<!\*)\*([^*]+)\*(?!\*)")


def format_inline(text: str) -> str:
    escaped = html.escape(text, quote=False)
    # Protect inline code first using placeholders
    code_slots: list[str] = []

    def _code_sub(m: re.Match) -> str:
        idx = len(code_slots)
        code_slots.append(f"<code>{m.group(1)}</code>")
        return f"\x00CODE{idx}\x00"

    s = INLINE_CODE_RE.sub(_code_sub, escaped)
    s = BOLD_RE.sub(r"<strong>\1</strong>", s)
    s = ITALIC_RE.sub(r"<em>\1</em>", s)

    def _link_sub(m: re.Match) -> str:
        label, href = m.group(1), m.group(2)
        if "#" in href:
            path_part, frag = href.split("#", 1)
            frag_suffix = "#" + frag
        else:
            path_part, frag_suffix = href, ""
        if path_part.endswith(".md"):
            if path_part.lower().endswith("readme.md"):
                path_part = path_part[:-9] + "index.html"
            else:
                path_part = path_part[:-3].lower() + ".html"
            href = path_part + frag_suffix
        return f'<a href="{html.escape(href, quote=True)}">{label}</a>'

    s = LINK_RE.sub(_link_sub, s)
    for idx, snippet in enumerate(code_slots):
        s = s.replace(f"\x00CODE{idx}\x00", snippet)
    return s


def slugify(text: str) -> str:
    """Match GitHub Flavored Markdown heading anchors (used by gen_ext_docs.py)."""
    s = text.replace("`", "").strip().lower()
    s = re.sub(r"[^a-z0-9 _-]+", "", s)
    s = re.sub(r"\s+", "-", s)
    return s.strip("-") or "section"


def markdown_to_html(md_text: str) -> str:
    lines = md_text.splitlines()
    out: list[str] = []
    i = 0
    in_code = False
    code_lang = ""
    code_lines: list[str] = []
    in_ul = False
    in_ol = False

    def close_lists() -> None:
        nonlocal in_ul, in_ol
        if in_ul:
            out.append("</ul>")
            in_ul = False
        if in_ol:
            out.append("</ol>")
            in_ol = False

    while i < len(lines):
        line = lines[i]
        stripped = line.strip()

        # Fenced code block
        if stripped.startswith("```"):
            if not in_code:
                close_lists()
                in_code = True
                code_lang = stripped[3:].strip()
                code_lines = []
            else:
                cls = f' class="language-{html.escape(code_lang)}"' if code_lang else ""
                out.append(f"<pre><code{cls}>{html.escape(chr(10).join(code_lines))}</code></pre>")
                in_code = False
                code_lang = ""
                code_lines = []
            i += 1
            continue

        if in_code:
            code_lines.append(line)
            i += 1
            continue

        # Blank line
        if not stripped:
            close_lists()
            i += 1
            continue

        # Horizontal rule
        if re.fullmatch(r"[-*_]{3,}", stripped):
            close_lists()
            out.append("<hr />")
            i += 1
            continue

        # Heading
        hm = re.match(r"^(#{1,6})\s+(.*)$", stripped)
        if hm:
            close_lists()
            level = len(hm.group(1))
            htext = hm.group(2).strip()
            hid = slugify(htext)
            out.append(f'<h{level} id="{hid}">{format_inline(htext)}</h{level}>')
            i += 1
            continue

        # Blockquote
        if stripped.startswith(">"):
            close_lists()
            q_lines: list[str] = []
            while i < len(lines) and lines[i].strip().startswith(">"):
                q_lines.append(lines[i].strip()[1:].strip())
                i += 1
            out.append(f"<blockquote><p>{format_inline(' '.join(q_lines))}</p></blockquote>")
            continue

        # Markdown table
        if "|" in stripped and i + 1 < len(lines) and re.match(r"^\s*\|?[\s:\-|]+\|[\s:\-|]*$", lines[i + 1]):
            close_lists()
            header_cells = [c.strip() for c in stripped.strip("|").split("|")]
            out.append("<table><thead><tr>" + "".join(f"<th>{format_inline(c)}</th>" for c in header_cells) + "</tr></thead><tbody>")
            i += 2
            while i < len(lines) and "|" in lines[i].strip():
                row_cells = [c.strip() for c in lines[i].strip().strip("|").split("|")]
                out.append("<tr>" + "".join(f"<td>{format_inline(c)}</td>" for c in row_cells) + "</tr>")
                i += 1
            out.append("</tbody></table>")
            continue

        # Unordered list
        ul_m = re.match(r"^[-*+]\s+(.*)$", stripped)
        if ul_m:
            if in_ol:
                out.append("</ol>")
                in_ol = False
            if not in_ul:
                out.append("<ul>")
                in_ul = True
            out.append(f"<li>{format_inline(ul_m.group(1))}</li>")
            i += 1
            continue

        # Ordered list
        ol_m = re.match(r"^\d+\.\s+(.*)$", stripped)
        if ol_m:
            if in_ul:
                out.append("</ul>")
                in_ul = False
            if not in_ol:
                out.append("<ol>")
                in_ol = True
            out.append(f"<li>{format_inline(ol_m.group(1))}</li>")
            i += 1
            continue

        # Paragraph
        close_lists()
        p_lines = [stripped]
        i += 1
        while i < len(lines):
            nxt = lines[i].strip()
            if not nxt or nxt.startswith(("#", "```", ">", "- ", "* ", "+ ")) or re.match(r"^\d+\.\s+", nxt):
                break
            if "|" in nxt and i + 1 < len(lines) and re.match(r"^\s*\|?[\s:\-|]+\|[\s:\-|]*$", lines[i + 1]):
                break
            p_lines.append(nxt)
            i += 1
        out.append(f"<p>{format_inline(' '.join(p_lines))}</p>")

    close_lists()
    if in_code:
        out.append(f"<pre><code>{html.escape(chr(10).join(code_lines))}</code></pre>")
    return "\n".join(out)


def render_page(title: str, subtitle: str, body_html: str, rel_docs: str, quick_links: list[tuple[str, str]]) -> str:
    nav_html = "\n\t\t\t\t\t".join(f'<a href="{html.escape(href)}">{html.escape(label)}</a>' for label, href in quick_links)
    css_href = f"{rel_docs}style.css"
    home_href = f"{rel_docs}index.html"
    ext_href = f"{rel_docs}ext/index.html"
    thread_href = f"{rel_docs}threading.html"
    idx_href = f"{rel_docs}key_index.html"
    return f"""<!DOCTYPE html>
<html lang="en" data-theme="light">
<head>
\t<meta charset="utf-8" />
\t<meta name="viewport" content="width=device-width, initial-scale=1" />
\t<meta name="theme-color" content="#0B0F19" />
\t<title>{html.escape(title)} — Euphoria MT 1.0.0 Bundle Docs</title>
\t<link rel="icon" type="image/svg+xml" href="data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 64 64'%3E%3Crect x='2' y='2' width='60' height='60' rx='16' fill='%230F172A' stroke='%2322D3EE' stroke-width='3'/%3E%3Ccircle cx='32' cy='32' r='16' fill='%2306B6D4'/%3E%3C/svg%3E" />
\t<script type="text/javascript">
\t(function() {{
\t\ttry {{
\t\t\tvar t = localStorage.getItem('emt-docs-theme');
\t\t\tdocument.documentElement.dataset.theme = (t === 'dark') ? 'dark' : 'light';
\t\t}} catch (e) {{
\t\t\tdocument.documentElement.dataset.theme = 'light';
\t\t}}
\t}})();
\t</script>
\t<link rel="stylesheet" type="text/css" href="{css_href}" />
</head>
<body>
\t<div class="eco-bar">
\t\t<div class="eco-bar-inner">
\t\t\t<div class="eco-links">
\t\t\t\t<a href="https://euphoriamt.org">Euphoria MT</a>
\t\t\t\t<a class="eco-active" href="{home_href}"><span class="eco-dot" aria-hidden="true"></span>Docs</a>
\t\t\t\t<a href="https://archive.euphoriamt.org">Archive</a>
\t\t\t</div>
\t\t\t<div class="eco-meta">docs.euphoriamt.org</div>
\t\t</div>
\t</div>
\t<div class="brand-ribbon" aria-hidden="true"></div>

\t<header id="header">
\t\t<div id="header_inner">
\t\t\t<div id="logo">
\t\t\t\t<a class="brand-mark" href="{home_href}" aria-label="Euphoria MT Docs Home">
\t\t\t\t\t<svg viewBox="0 0 64 64" fill="none" xmlns="http://www.w3.org/2000/svg" aria-hidden="true">
\t\t\t\t\t\t<defs>
\t\t\t\t\t\t\t<linearGradient id="emt-cute-border" x1="4" y1="4" x2="60" y2="60" gradientUnits="userSpaceOnUse">
\t\t\t\t\t\t\t\t<stop offset="0%" stop-color="#22D3EE"/>
\t\t\t\t\t\t\t\t<stop offset="100%" stop-color="#6366F1"/>
\t\t\t\t\t\t\t</linearGradient>
\t\t\t\t\t\t\t<linearGradient id="emt-cute-fur" x1="14" y1="44" x2="54" y2="18" gradientUnits="userSpaceOnUse">
\t\t\t\t\t\t\t\t<stop offset="0%" stop-color="#6366F1"/>
\t\t\t\t\t\t\t\t<stop offset="50%" stop-color="#06B6D4"/>
\t\t\t\t\t\t\t\t<stop offset="100%" stop-color="#67E8F9"/>
\t\t\t\t\t\t\t</linearGradient>
\t\t\t\t\t\t\t<linearGradient id="emt-cute-tail" x1="10" y1="49" x2="26" y2="36" gradientUnits="userSpaceOnUse">
\t\t\t\t\t\t\t\t<stop offset="0%" stop-color="#818CF8"/>
\t\t\t\t\t\t\t\t<stop offset="100%" stop-color="#06B6D4"/>
\t\t\t\t\t\t\t</linearGradient>
\t\t\t\t\t\t</defs>
\t\t\t\t\t\t<rect x="2" y="2" width="60" height="60" rx="16" fill="#0F172A" stroke="url(#emt-cute-border)" stroke-width="2"/>
\t\t\t\t\t\t<path d="M9 21 Q16 19.5 22 22.5" stroke="#22D3EE" stroke-width="2.2" stroke-linecap="round" opacity="0.85"/>
\t\t\t\t\t\t<circle cx="8.5" cy="21" r="1.5" fill="#67E8F9"/>
\t\t\t\t\t\t<path d="M7 28 Q15 26.5 20.5 29.5" stroke="#6366F1" stroke-width="2.2" stroke-linecap="round" opacity="0.9"/>
\t\t\t\t\t\t<circle cx="6.8" cy="28" r="1.5" fill="#818CF8"/>
\t\t\t\t\t\t<path d="M10 34.5 Q15.5 33.8 19.5 36" stroke="#22D3EE" stroke-width="1.8" stroke-linecap="round" opacity="0.5"/>
\t\t\t\t\t\t<path d="M51 10.5 L52 13 L54.5 14 L52 15 L51 17.5 L50 15 L47.5 14 L50 13 Z" fill="#67E8F9" opacity="0.9"/>
\t\t\t\t\t\t<path d="M24 36 C16 36, 11 40.5, 10 45.8 C9.5 48.5, 12.2 50.2, 15.2 48.5 C19.2 46.2, 22.5 43, 26.5 40.5 Z" fill="url(#emt-cute-tail)"/>
\t\t\t\t\t\t<path d="M23 39 C20 43, 18.5 47, 20.5 48.8 C22.5 50, 25.2 46.8, 27.2 42.5 Z" fill="#4F46E5"/>
\t\t\t\t\t\t<path d="M40.5 34.5 C44.5 37.5, 47.8 40.5, 46.2 42.5 C44.8 44, 41.5 41.5, 38.5 37.5 Z" fill="#4F46E5"/>
\t\t\t\t\t\t<path d="M22 38 C22 29.5, 30.5 23.5, 40.5 25.5 C44.8 26.5, 45.5 32.5, 41.5 36.8 C36.5 41.2, 28 42.2, 22 38 Z" fill="url(#emt-cute-fur)"/>
\t\t\t\t\t\t<path d="M26.5 38.8 C31.5 40.5, 37.2 39.2, 40.6 36.2 C38 34.6, 32 35.2, 26.5 38.8 Z" fill="#CFFAFE" opacity="0.85"/>
\t\t\t\t\t\t<path d="M25.5 37.8 C23.5 43, 23.5 48, 26 49.5 C28.5 50.5, 30.5 46.5, 30.5 41 Z" fill="url(#emt-cute-fur)"/>
\t\t\t\t\t\t<path d="M39 32.5 C44.2 33.5, 49.2 35.5, 50.8 38 C51.8 39.8, 49.5 41.2, 46.8 39.8 C43.5 38.2, 40.2 36.8, 38 35.8 Z" fill="#22D3EE"/>
\t\t\t\t\t\t<path d="M38.5 20.5 C37 15.8, 40.2 13.2, 43.2 15.2 C44.8 16.3, 44.2 18.8, 42.5 20 Z" fill="#22D3EE"/>
\t\t\t\t\t\t<path d="M39.8 19.3 C39.2 17, 40.8 15.8, 42.2 16.8 C42.8 17.3, 42.5 18.6, 41.6 19.1 Z" fill="#0F172A" opacity="0.45"/>
\t\t\t\t\t\t<path d="M37 25 C37 18.2, 43.2 15.8, 49.2 17.8 C53.8 19.3, 56.2 22.5, 55.6 25.5 C55 28.6, 51 30.6, 46 31 C40.8 31.4, 37 29.2, 37 25 Z" fill="url(#emt-cute-fur)"/>
\t\t\t\t\t\t<ellipse cx="55.2" cy="24.2" rx="1.8" ry="1.4" fill="#0B0F19"/>
\t\t\t\t\t\t<circle cx="47.5" cy="23.2" r="3" fill="#0B0F19"/>
\t\t\t\t\t\t<circle cx="48.5" cy="22.1" r="1.15" fill="#FFFFFF"/>
\t\t\t\t\t\t<circle cx="46.6" cy="24.3" r="0.5" fill="#FFFFFF"/>
\t\t\t\t\t\t<ellipse cx="45.8" cy="27.2" rx="2.1" ry="1.1" fill="#F472B6" opacity="0.45"/>
\t\t\t\t\t\t<path d="M51 27.1 Q52.8 28.4 54.2 26.7" stroke="#0B0F19" stroke-width="1.15" stroke-linecap="round" fill="none"/>
\t\t\t\t\t</svg>
\t\t\t\t</a>
\t\t\t\t<div class="brand-text">
\t\t\t\t\t<h1><a href="{home_href}">Euphoria <span class="brand-mt">MT</span></a></h1>
\t\t\t\t\t<h2>{html.escape(subtitle)}</h2>
\t\t\t\t</div>
\t\t\t</div>
\t\t\t<div class="header-controls">
\t\t\t\t<nav class="quick-nav" aria-label="Quick navigation">
\t\t\t\t\t{nav_html}
\t\t\t\t</nav>
\t\t\t\t<button type="button" class="theme-toggle" id="emt-theme-btn" onclick="euToggleTheme()" aria-label="Toggle Light/Dark theme">Dark</button>
\t\t\t</div>
\t\t</div>
\t</header>

\t<main id="main">
\t\t<div id="main_inner">
\t\t\t<div id="docs">
\t\t\t\t<article class="body">
{body_html}
\t\t\t\t</article>
\t\t\t</div>
\t\t</div>
\t</main>

\t<footer id="footer">
\t\t<div id="footer_inner">
\t\t\t<div class="footer-brand">
\t\t\t\t<strong>Euphoria <span class="brand-mt">MT</span></strong>
\t\t\t\t<span>v1.0.0 Bundle Documentation</span>
\t\t\t\t<span class="footer-sep">&bull;</span>
\t\t\t\t<span>Building on the OpenEuphoria.org legacy</span>
\t\t\t</div>
\t\t\t<div class="footer-links">
\t\t\t\t<a href="https://euphoriamt.org">euphoriamt.org</a>
\t\t\t\t<span class="footer-sep">|</span>
\t\t\t\t<a href="https://github.com/xfox26/EuphoriaMT">GitHub</a>
\t\t\t\t<span class="footer-sep">|</span>
\t\t\t\t<a href="{home_href}">Base Manual</a>
\t\t\t\t<span class="footer-sep">|</span>
\t\t\t\t<a href="{thread_href}">Threading Guide</a>
\t\t\t\t<span class="footer-sep">|</span>
\t\t\t\t<a href="{idx_href}">Index</a>
\t\t\t\t<span class="footer-sep">|</span>
\t\t\t\t<a href="{ext_href}">Extensions</a>
\t\t\t</div>
\t\t</div>
\t</footer>

\t<script type="text/javascript">
\t(function() {{
\t\tfunction syncThemeBtn() {{
\t\t\tvar btn = document.getElementById('emt-theme-btn');
\t\t\tif (!btn) return;
\t\t\tvar isDark = document.documentElement.dataset.theme === 'dark';
\t\t\tbtn.textContent = isDark ? 'Light' : 'Dark';
\t\t\tbtn.setAttribute('aria-pressed', isDark ? 'true' : 'false');
\t\t}}
\t\twindow.euToggleTheme = function() {{
\t\t\tvar next = (document.documentElement.dataset.theme === 'dark') ? 'light' : 'dark';
\t\t\tdocument.documentElement.dataset.theme = next;
\t\t\ttry {{ localStorage.setItem('emt-docs-theme', next); }} catch (e) {{}}
\t\t\tsyncThemeBtn();
\t\t}};
\t\tsyncThemeBtn();
\t}})();
\t</script>
</body>
</html>
"""


def inject_extensions_nav(docs_dir: Path) -> None:
    nav_link = '<a href="ext/index.html">Extensions</a>'
    footer_link = '<span class="footer-sep">|</span>\n\t\t\t\t<a href="ext/index.html">Extensions</a>'
    for html_path in sorted(docs_dir.glob("*.html")):
        content = html_path.read_text(encoding="utf-8", errors="replace")
        updated = content
        if "<!-- BUNDLE_EXT_NAV -->" in updated:
            updated = updated.replace("<!-- BUNDLE_EXT_NAV -->", nav_link, 1)
        elif 'href="ext/index.html"' not in updated and '<a href="key_index.html">Index</a>' in updated:
            updated = updated.replace(
                '<a href="key_index.html">Index</a>',
                '<a href="key_index.html">Index</a>\n\t\t\t\t\t' + nav_link,
                1,
            )
        if "<!-- BUNDLE_EXT_FOOTER -->" in updated:
            updated = updated.replace("<!-- BUNDLE_EXT_FOOTER -->", footer_link, 1)
        if updated != content:
            html_path.write_text(updated, encoding="utf-8")


def main() -> int:
    ap = argparse.ArgumentParser(description="Build unified HTML docs for Euphoria MT Bundle.")
    ap.add_argument("--root", required=True, help="Extracted bundle root directory containing docs/")
    args = ap.parse_args()

    root = Path(args.root)
    docs_dir = root / "docs"
    ext_docs_dir = docs_dir / "ext"
    if not ext_docs_dir.is_dir():
        print(f"No {ext_docs_dir} directory found — nothing to build.")
        return 0

    ext_dirs = sorted(p for p in ext_docs_dir.iterdir() if p.is_dir())
    if not ext_dirs:
        print(f"No extension docs under {ext_docs_dir} — nothing to build.")
        return 0

    # Render each extension's README.md, API.md, THREADING.md, ARCHITECTURE.md
    index_rows: list[str] = []
    md_index_lines: list[str] = [
        "# Euphoria MT Bundle — Extensions Documentation",
        "",
        "| Extension | Overview | API Reference | Threading Guide | Architecture |",
        "| :--- | :--- | :--- | :--- | :--- |",
    ]

    for ed in ext_dirs:
        name = ed.name
        quick_links = [
            ("Base Manual", "../../index.html"),
            ("Threading Guide", "../../threading.html"),
            ("Extensions", "../index.html"),
            (f"{name}", "./index.html"),
        ]
        pages = [
            ("README.md", "index.html", "Overview"),
            ("API.md", "api.html", "API Reference"),
            ("THREADING.md", "threading.html", "Threading Guide"),
            ("ARCHITECTURE.md", "architecture.html", "Architecture"),
        ]
        ext_nav = quick_links[:]
        if (ed / "API.md").is_file():
            ext_nav.append(("API", "./api.html"))
        if (ed / "THREADING.md").is_file():
            ext_nav.append(("Threading", "./threading.html"))
        if (ed / "ARCHITECTURE.md").is_file():
            ext_nav.append(("Architecture", "./architecture.html"))
        links_md: dict[str, str] = {}
        links_html: dict[str, str] = {}
        for src_name, dst_name, label in pages:
            src_path = ed / src_name
            if not src_path.is_file():
                links_md[label] = "—"
                links_html[label] = "—"
                continue
            md_text = src_path.read_text(encoding="utf-8", errors="replace")
            body_html = markdown_to_html(md_text)
            page_html = render_page(
                title=f"{name} — {label}",
                subtitle=f"Extension: {name} / {label}",
                body_html=body_html,
                rel_docs="../../",
                quick_links=ext_nav,
            )
            (ed / dst_name).write_text(page_html, encoding="utf-8")
            links_md[label] = f"[{label}](./{name}/{src_name})"
            links_html[label] = f'<a href="./{name}/{dst_name}">{label}</a>'

        md_index_lines.append(
            f"| **`{name}`** | {links_md['Overview']} | {links_md['API Reference']} | {links_md['Threading Guide']} | {links_md['Architecture']} |"
        )
        index_rows.append(
            f"<tr><td><strong>{html.escape(name)}</strong></td>"
            f"<td>{links_html['Overview']}</td>"
            f"<td>{links_html['API Reference']}</td>"
            f"<td>{links_html['Threading Guide']}</td>"
            f"<td>{links_html['Architecture']}</td></tr>"
        )

    # Write docs/ext/INDEX.md
    (ext_docs_dir / "INDEX.md").write_text("\n".join(md_index_lines) + "\n", encoding="utf-8")

    # Write docs/ext/index.html using exact same layout/CSS as base manual
    ext_index_body = (
        "<h1>Bundle Extensions Documentation</h1>\n"
        "<p>Unified offline reference for all official extensions included in this "
        "Euphoria MT Bundle package.</p>\n"
        "<table><thead><tr><th>Extension</th><th>Overview</th><th>API Reference</th>"
        "<th>Threading Guide</th><th>Architecture</th></tr></thead><tbody>\n"
        + "\n".join(index_rows)
        + "\n</tbody></table>\n"
    )
    ext_index_html = render_page(
        title="Bundle Extensions",
        subtitle="Official Bundle Extensions",
        body_html=ext_index_body,
        rel_docs="../",
        quick_links=[
            ("Base Manual", "../index.html"),
            ("Threading Guide", "../threading.html"),
            ("Extensions", "./index.html"),
        ],
    )
    (ext_docs_dir / "index.html").write_text(ext_index_html, encoding="utf-8")

    inject_extensions_nav(docs_dir)
    print(f"Built unified HTML docs for {len(ext_dirs)} extension(s) in {ext_docs_dir}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
