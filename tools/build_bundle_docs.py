#!/usr/bin/env python3
"""
build_bundle_docs.py — Build unified offline HTML documentation for the
Threaded Euphoria Bundle using the EXACT same layout and style.css as the
base manual (`docs/offline-template.html` + `docs/style.css`).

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
    nav_html = "\n\t\t\t\t".join(f'<a href="{html.escape(href)}">{html.escape(label)}</a>' for label, href in quick_links)
    css_href = f"{rel_docs}style.css"
    home_href = f"{rel_docs}index.html"
    ext_href = f"{rel_docs}ext/index.html"
    thread_href = f"{rel_docs}threading.html"
    return f"""<!DOCTYPE html>
<html lang="en">
<head>
\t<meta charset="utf-8" />
\t<meta name="viewport" content="width=device-width, initial-scale=1" />
\t<title>{html.escape(title)} — Threaded Euphoria Bundle Manual</title>
\t<link rel="stylesheet" type="text/css" href="{css_href}" />
</head>
<body>
\t<header id="header">
\t\t<div id="header_inner">
\t\t\t<div id="logo">
\t\t\t\t<h1><a href="{home_href}"><span>Threaded</span> Euphoria Manual</a></h1>
\t\t\t\t<h2>{html.escape(subtitle)}</h2>
\t\t\t</div>
\t\t\t<nav class="quick-nav" aria-label="Quick navigation">
\t\t\t\t{nav_html}
\t\t\t</nav>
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
\t\t\tThreaded Euphoria Bundle Offline Manual &middot;
\t\t\t<a href="{home_href}">Base Manual</a> &middot;
\t\t\t<a href="{thread_href}">Threading Guide</a> &middot;
\t\t\t<a href="{ext_href}">Bundle Extensions</a>
\t\t</div>
\t</footer>
</body>
</html>
"""


def inject_link_into_base_index(docs_dir: Path) -> None:
    index_path = docs_dir / "index.html"
    if not index_path.is_file():
        return
    content = index_path.read_text(encoding="utf-8", errors="replace")
    if 'href="ext/index.html"' in content:
        return
    marker = '<a href="key_index.html">Index</a>'
    replacement = f'{marker}\n\t\t\t\t<a href="ext/index.html">Extensions</a>'
    if marker in content:
        content = content.replace(marker, replacement, 1)
        index_path.write_text(content, encoding="utf-8")


def main() -> int:
    ap = argparse.ArgumentParser(description="Build unified HTML docs for Threaded Euphoria Bundle.")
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
        "# Threaded Euphoria Bundle — Extensions Documentation",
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
        "Threaded Euphoria Bundle package.</p>\n"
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

    inject_link_into_base_index(docs_dir)
    print(f"Built unified HTML docs for {len(ext_dirs)} extension(s) in {ext_docs_dir}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
