#!/usr/bin/env python3
"""
build_bundle_docs.py — Build unified offline HTML documentation for the
Euphoria MT Bundle, reusing `tools/build_docs.py` layout, syntax highlighter,
callouts, and merging all extension docs into the base portal's sidebar,
`js/search-index.js`, `docs-index.json`, and `llms.txt`.

Zero external Python dependencies (stdlib only).

Usage:
    python3 tools/build_bundle_docs.py --root /path/to/extracted/bundle
"""

from __future__ import annotations

import argparse
import html
import json
import re
import sys
from pathlib import Path

# Reuse first-party renderer from tools/build_docs.py when available
SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

import build_docs as bd  # noqa: E402


def inject_slots(docs_dir: Path, ext_sidebar_html: str) -> None:
    nav_link = '<a href="ext/index.html">Extensions</a>'
    footer_link = '<span class="footer-sep">|</span>\n\t\t\t\t<a href="ext/index.html">Extensions</a>'
    for html_path in sorted(docs_dir.glob("*.html")):
        content = html_path.read_text(encoding="utf-8", errors="replace")
        updated = content
        if "<!-- BUNDLE_EXT_NAV -->" in updated:
            updated = updated.replace("<!-- BUNDLE_EXT_NAV -->", nav_link, 1)
        if "<!-- BUNDLE_EXT_FOOTER -->" in updated:
            updated = updated.replace("<!-- BUNDLE_EXT_FOOTER -->", footer_link, 1)
        if "<!-- BUNDLE_EXT_SIDEBAR -->" in updated:
            updated = updated.replace("<!-- BUNDLE_EXT_SIDEBAR -->", ext_sidebar_html, 1)
        if updated != content:
            html_path.write_text(updated, encoding="utf-8")


def merge_search_index(docs_dir: Path, new_entries: list[dict[str, str]]) -> None:
    js_path = docs_dir / "js" / "search-index.js"
    existing: list[dict[str, str]] = []
    if js_path.is_file():
        raw = js_path.read_text(encoding="utf-8", errors="replace").strip()
        m = re.match(r"^window\.EMT_SEARCH_INDEX\s*=\s*(\[.*\]);?$", raw, re.S)
        if m:
            try:
                existing = json.loads(m.group(1))
            except json.JSONDecodeError:
                existing = []
    # Deduplicate by url+title
    seen = {(e.get("u", ""), e.get("t", "")) for e in existing}
    for e in new_entries:
        key = (e.get("u", ""), e.get("t", ""))
        if key not in seen:
            existing.append(e)
            seen.add(key)
    js_path.parent.mkdir(parents=True, exist_ok=True)
    js_path.write_text(
        "window.EMT_SEARCH_INDEX=" + json.dumps(existing, ensure_ascii=False, separators=(",", ":")) + ";\n",
        encoding="utf-8",
    )


def merge_docs_index_json(docs_dir: Path, ext_records: list[dict]) -> None:
    idx_path = docs_dir / "docs-index.json"
    if not idx_path.is_file():
        return
    try:
        data = json.loads(idx_path.read_text(encoding="utf-8"))
    except json.JSONDecodeError:
        return
    data["extensions"] = ext_records
    idx_path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def merge_llms_txt(docs_dir: Path, ext_records: list[dict]) -> None:
    llms_path = docs_dir / "llms.txt"
    if not llms_path.is_file() or not ext_records:
        return
    txt = llms_path.read_text(encoding="utf-8")
    if "## Bundle Extensions" in txt:
        txt = txt.split("## Bundle Extensions")[0].rstrip() + "\n"
    lines = [txt.rstrip(), "", "## Bundle Extensions"]
    for er in ext_records:
        lines.append(f"- [{er['name']}](https://docs.euphoriamt.org/{er['url']}): {er.get('summary', '')}")
    llms_path.write_text("\n".join(lines) + "\n", encoding="utf-8")


def build_ext_sidebar(ext_dirs: list[Path], rel_prefix: str = "ext/") -> str:
    items = [f'<li><a href="{rel_prefix}index.html">All Extensions</a></li>']
    for ed in ext_dirs:
        items.append(f'<li><a href="{rel_prefix}{html.escape(ed.name)}/index.html">{html.escape(ed.name)}</a></li>')
    return f'<details open><summary>Bundle Extensions</summary><ul>{"".join(items)}</ul></details>'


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

    # Determine version from docs-index.json if present
    version = "1.0.0"
    idx_json = docs_dir / "docs-index.json"
    if idx_json.is_file():
        try:
            version = json.loads(idx_json.read_text(encoding="utf-8")).get("version", version)
        except Exception:
            pass

    resolver = bd.LinkResolver()
    ext_sidebar_for_ext = build_ext_sidebar(ext_dirs, rel_prefix="../")
    ext_sidebar_for_root = build_ext_sidebar(ext_dirs, rel_prefix="ext/")
    ext_sidebar_for_ext_index = build_ext_sidebar(ext_dirs, rel_prefix="./")

    index_rows: list[str] = []
    md_index_lines: list[str] = [
        "# Euphoria MT Bundle — Extensions Documentation",
        "",
        "| Extension | Overview | API Reference | Threading Guide | Architecture |",
        "| :--- | :--- | :--- | :--- | :--- |",
    ]
    new_search_entries: list[dict[str, str]] = []
    ext_records: list[dict] = []

    pages = [
        ("README.md", "index.html", "Overview"),
        ("API.md", "api.html", "API Reference"),
        ("THREADING.md", "threading.html", "Threading Guide"),
        ("ARCHITECTURE.md", "architecture.html", "Architecture"),
    ]

    for ed in ext_dirs:
        name = ed.name
        links_md: dict[str, str] = {}
        links_html: dict[str, str] = {}
        summary = ""
        ext_pages_meta: list[dict[str, str]] = []

        # Build concise sidebar for this extension subpage
        sub_links = [
            f'<li><a href="../../index.html">&larr; Base Manual</a></li>',
            f'<li><a href="../index.html">All Extensions</a></li>',
        ]
        for sname, dname, lbl in pages:
            if (ed / sname).is_file():
                sub_links.append(f'<li><a href="./{dname}">{html.escape(lbl)}</a></li>')
        sb_html = f'<details open><summary>{html.escape(name)}</summary><ul>{"".join(sub_links)}</ul></details>\n{ext_sidebar_for_ext}'

        for src_name, dst_name, label in pages:
            src_path = ed / src_name
            if not src_path.is_file():
                links_md[label] = "—"
                links_html[label] = "—"
                continue
            md_text = src_path.read_text(encoding="utf-8", errors="replace")
            if src_name == "README.md":
                summary = bd.first_summary_line(md_text)
            toc: list[tuple[int, str, str]] = []
            body_html = bd.markdown_to_html(md_text, resolver, current_page_id=f"{name}_{dst_name[:-5]}", toc=toc)
            page_html = bd.render_html_page(
                title=f"{name} — {label}",
                version=version,
                body_html=body_html,
                sidebar_html=sb_html,
                toc=toc,
                breadcrumbs=[("Home", "../../index.html"), ("Extensions", "../index.html"), (name, "./index.html"), (label, None)],
                rel_base="../../",
                description=bd.first_summary_line(md_text),
            )
            page_html = page_html.replace("<!-- BUNDLE_EXT_NAV -->", '<a href="../index.html">Extensions</a>')
            page_html = page_html.replace("<!-- BUNDLE_EXT_FOOTER -->", '<span class="footer-sep">|</span><a href="../index.html">Extensions</a>')
            (ed / dst_name).write_text(page_html, encoding="utf-8")

            links_md[label] = f"[{label}](./{name}/{src_name})"
            links_html[label] = f'<a href="./{name}/{dst_name}">{label}</a>'
            ext_pages_meta.append({"label": label, "url": f"ext/{name}/{dst_name}"})

            # Add page + heading symbols to unified search index
            new_search_entries.append({
                "t": f"{name} ({label})",
                "k": "extension",
                "c": f"ext/{name}",
                "d": bd.first_summary_line(md_text),
                "u": f"ext/{name}/{dst_name}",
            })
            if src_name == "API.md":
                # Index all H2/H3/H4 routine & module symbols from API.md
                seen_api_sym: set[str] = set()
                for m_sym in re.finditer(r"^(#{2,4})\s+`?([A-Za-z_][A-Za-z0-9_.]*)`?\s*$", md_text, re.M):
                    sym_nm = m_sym.group(2).strip()
                    if sym_nm.lower() in ("modules", "routines", "constants", "variables", "overview"):
                        continue
                    if sym_nm in seen_api_sym:
                        continue
                    seen_api_sym.add(sym_nm)
                    hid = bd.slugify(sym_nm)
                    new_search_entries.append({
                        "t": sym_nm,
                        "k": "ext-api",
                        "c": f"ext/{name}",
                        "d": f"{name} API reference",
                        "u": f"ext/{name}/{dst_name}#{hid}",
                    })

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
        ext_records.append({
            "name": name, "url": f"ext/{name}/index.html",
            "summary": summary, "pages": ext_pages_meta,
        })

    (ext_docs_dir / "INDEX.md").write_text("\n".join(md_index_lines) + "\n", encoding="utf-8")

    ext_index_body = (
        "<h1>Bundle Extensions Documentation</h1>\n"
        "<p>Unified offline reference for all official extensions included in this Euphoria MT Bundle package.</p>\n"
        '<div class="table-wrap"><table><thead><tr><th>Extension</th><th>Overview</th><th>API Reference</th>'
        "<th>Threading Guide</th><th>Architecture</th></tr></thead><tbody>\n"
        + "\n".join(index_rows)
        + "\n</tbody></table></div>\n"
    )
    ext_index_html = bd.render_html_page(
        title="Bundle Extensions",
        version=version,
        body_html=ext_index_body,
        sidebar_html=f'<ul><li><a href="../index.html">&larr; Base Manual</a></li></ul>\n{ext_sidebar_for_ext_index}',
        toc=[],
        breadcrumbs=[("Home", "../index.html"), ("Extensions", None)],
        rel_base="../",
        description="Unified documentation for all Euphoria MT Bundle extensions.",
    )
    ext_index_html = ext_index_html.replace("<!-- BUNDLE_EXT_NAV -->", '<a href="./index.html">Extensions</a>')
    ext_index_html = ext_index_html.replace("<!-- BUNDLE_EXT_FOOTER -->", '<span class="footer-sep">|</span><a href="./index.html">Extensions</a>')
    (ext_docs_dir / "index.html").write_text(ext_index_html, encoding="utf-8")

    inject_slots(docs_dir, ext_sidebar_for_root)
    merge_search_index(docs_dir, new_search_entries)
    merge_docs_index_json(docs_dir, ext_records)
    merge_llms_txt(docs_dir, ext_records)
    print(f"Built unified HTML docs for {len(ext_dirs)} extension(s) in {ext_docs_dir} (+{len(new_search_entries)} search entries)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
