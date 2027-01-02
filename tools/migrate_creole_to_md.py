#!/usr/bin/env python3
"""
migrate_creole_to_md.py — Deterministic mechanical migration from Creole to
GFM Markdown for Euphoria MT `include/**/*.e` docstrings and `docs/*.txt`.

Safety guarantees:
  - In `include/**/*.e`, ONLY comment lines (`-- ...`) and blank lines directly
    between a `--**` docblock and a `public`/`export`/`global` declaration are
    modified. Zero executable tokens are touched.
  - Carefully preserves URLs (`https://`, `http://`, `file://`) when converting
    Creole `//italic//` markers.
  - Splits `docs/refman_2.txt` cleanly into 8 focused chapters under `docs/language/`.
  - Restores the historical `docs/release/1.0.0.txt` (July 1993) from commit `aba05231`.
"""

from __future__ import annotations

import json
import re
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

_RT_DECL_RE = re.compile(r"^\s*(?:override\s+)?(?:public|export|global)\s+(?:function|procedure|type)\s+")
_CREOLE_LINK_ARROW_RE = re.compile(r"\[\[([^\]]+?)\s*->\s*:([^\]]+?)\]\]")
_CREOLE_LINK_LABEL_RE = re.compile(r"\[\[(https?://[^|\]]+?)\s*\|\s*([^\]]+?)\]\]")
_CREOLE_LINK_URL_RE = re.compile(r"\[\[(https?://[^\]]+?)\]\]")
_CREOLE_LINK_SYM_RE = re.compile(r"\[\[:([^\]]+?)\]\]")
_CREOLE_LINK_GENERIC_RE = re.compile(r"\[\[([^|\]]+?)\s*\|\s*([^\]]+?)\]\]")
_CREOLE_LINK_PLAIN_RE = re.compile(r"\[\[([^\]]+?)\]\]")
_CREOLE_ITALIC_RE = re.compile(r"(?<![:/])//([^/\n]+?)//(?![/])")
_CREOLE_UNDER_RE = re.compile(r"(?<!_)__([^_\n]+?)__(?!_)")
_CREOLE_INLINE_CODE_RE = re.compile(r"##([^\n]+?)##")
_CREOLE_MACRO_RE = re.compile(r"@@\([^)]*\)@|@\[[^\]]*\]")
_CREOLE_DIRECTIVE_RE = re.compile(r"^\s*:?<<(?:LEVELTOC|TOC|INDEX)\b[^>]*>>\s*$")
_CREOLE_OUTPUT_RE = re.compile(r"^\s*:?%%output=.*$")


def convert_creole_inline(line: str) -> str:
    s = line
    # Em-dash escape
    s = s.replace("~--", "—")
    # Protect inline ##...## code first by converting to backticks and stashing
    code_slots: list[str] = []

    def _stash_code(inner: str) -> str:
        idx = len(code_slots)
        code_slots.append(f"`{inner}`")
        return f"\x00C{idx}\x00"

    # Handle ##[[? -> :q_print]]##
    s = re.sub(r"##\[\[\?\s*->\s*:q_print\]\]##", lambda _: _stash_code("?"), s)
    s = re.sub(r"##\[\[:([^\]]+)\]\]##", lambda m: _stash_code(m.group(1).strip()), s)
    s = _CREOLE_INLINE_CODE_RE.sub(lambda m: _stash_code(m.group(1)), s)

    # Links
    s = _CREOLE_LINK_ARROW_RE.sub(lambda m: _stash_code(m.group(2).strip()), s)
    s = _CREOLE_LINK_LABEL_RE.sub(lambda m: f"[{m.group(2).strip()}]({m.group(1).strip()})", s)
    s = _CREOLE_LINK_URL_RE.sub(lambda m: f"<{m.group(1).strip()}>", s)
    s = _CREOLE_LINK_SYM_RE.sub(lambda m: _stash_code(m.group(1).strip()), s)
    s = _CREOLE_LINK_GENERIC_RE.sub(lambda m: f"{m.group(2).strip()} (`{m.group(1).strip()}`)", s)
    s = _CREOLE_LINK_PLAIN_RE.sub(lambda m: f"`{m.group(1).strip()}`", s)

    # Italics (safe around http://, https://)
    s = _CREOLE_ITALIC_RE.sub(r"*\1*", s)
    # Underline -> bold/italic (markdown has no native underline)
    s = _CREOLE_UNDER_RE.sub(r"**\1**", s)
    # Remove leftover eudoc macros
    s = _CREOLE_MACRO_RE.sub("", s)

    # Unescape backticked slots
    for idx, snip in enumerate(code_slots):
        s = s.replace(f"\x00C{idx}\x00", snip)
    # Clean stray Creole tilde escapes before non-space punctuation
    s = re.sub(r"~([~*_#\[\]<>:])", r"\1", s)
    return s


def convert_creole_block(lines: list[str], is_euphoria_comment: bool = False) -> list[str]:
    out: list[str] = []
    in_eucode = False
    in_fence = False
    i = 0
    n = len(lines)
    while i < n:
        raw = lines[i]
        s = raw.strip()

        # Drop Creole directives
        if not in_eucode and not in_fence and (_CREOLE_DIRECTIVE_RE.match(s) or _CREOLE_OUTPUT_RE.match(s)):
            i += 1
            continue

        # Handle <eucode> / </eucode>
        if not in_fence and "<eucode>" in s:
            before, after = raw.split("<eucode>", 1)
            if before.strip():
                out.append(convert_creole_inline(before.rstrip()))
            out.append("```euphoria")
            in_eucode = True
            if "</eucode>" in after:
                code_mid, rest = after.split("</eucode>", 1)
                if code_mid.strip():
                    out.append(code_mid.rstrip())
                out.append("```")
                in_eucode = False
                if rest.strip():
                    out.append(convert_creole_inline(rest.strip()))
            elif after.strip():
                out.append(after.rstrip())
            i += 1
            continue

        if in_eucode:
            if "</eucode>" in raw:
                before, after = raw.split("</eucode>", 1)
                if before.strip():
                    out.append(before.rstrip())
                out.append("```")
                in_eucode = False
                if after.strip():
                    out.append(convert_creole_inline(after.strip()))
            else:
                out.append(raw.rstrip())
            i += 1
            continue

        if s.startswith("```"):
            in_fence = not in_fence
            out.append(raw.rstrip())
            i += 1
            continue

        if in_fence:
            out.append(raw.rstrip())
            i += 1
            continue

        # Headings: = .. =====
        hm = re.match(r"^(=+)\s+(.*?)\s*=*$", s)
        if hm:
            lvl = min(6, len(hm.group(1)))
            if not is_euphoria_comment:
                lvl = max(1, lvl - 1) if lvl >= 2 else 1
            htxt = convert_creole_inline(hm.group(2).strip())
            out.append(f"{'#' * lvl} {htxt}")
            i += 1
            continue

        # Creole definition list: ; Term \n : Def
        if s.startswith("; ") and i + 1 < n and lines[i + 1].strip().startswith(": "):
            term = convert_creole_inline(s[2:].strip())
            defn = convert_creole_inline(lines[i + 1].strip()[2:].strip())
            out.append(f"- **{term}:** {defn}")
            i += 2
            continue

        # Parameter numbered list `# ##param## : desc` -> `- `param`: desc`
        pm = re.match(r"^#\s+(.*)$", s)
        if pm:
            body = convert_creole_inline(pm.group(1).strip())
            body = re.sub(r"^(`[^`]+`)\s*:\s*", r"\1: ", body)
            out.append(f"- {body}")
            i += 1
            continue

        # Bullet list `** item` (nested) or `* item`
        bm2 = re.match(r"^\*\*\s+(.*)$", s)
        if bm2:
            out.append(f"  - {convert_creole_inline(bm2.group(1).strip())}")
            i += 1
            continue
        bm1 = re.match(r"^\*\s+(.*)$", s)
        if bm1 and not s.startswith("**"):
            out.append(f"- {convert_creole_inline(bm1.group(1).strip())}")
            i += 1
            continue

        # Labels like `Parameters:`, `Returns:`, `Comments:`, `Errors:`, `See Also:`, `Example 1:`
        lm = re.match(r"^(Parameters|Returns|Comments|Errors|Notes?|See Also|Example(?:\s+\d+)?|Signature|Description|Usage|Warning):\s*$", s)
        if lm and is_euphoria_comment:
            lbl = lm.group(1)
            if lbl in ("Signature", "Description"):
                i += 1
                continue
            out.append(f"**{lbl}:**")
            i += 1
            continue

        # Clean Creole table header `|= A |= B |`
        if s.startswith("|="):
            cells = [c.strip() for c in s.split("|=") if c.strip()]
            out.append("| " + " | ".join(convert_creole_inline(c.rstrip("|").strip()) for c in cells) + " |")
            out.append("| " + " | ".join("---" for _ in cells) + " |")
            i += 1
            continue

        out.append(convert_creole_inline(raw.rstrip()))
        i += 1

    if in_eucode:
        out.append("```")
    return out


def migrate_euphoria_file(path: Path) -> bool:
    orig = path.read_text(encoding="utf-8", errors="replace")
    lines = orig.splitlines()
    out: list[str] = []
    i = 0
    n = len(lines)
    in_doc_comment = False
    saw_doc_starstar = False
    doc_lines: list[tuple[str, str]] = []  # (prefix, body)

    def flush_doc_block() -> None:
        nonlocal doc_lines
        if not doc_lines:
            return
        bodies = [b for _, b in doc_lines]
        converted = convert_creole_block(bodies, is_euphoria_comment=True)
        for idx, cb in enumerate(converted):
            pfx = "--**" if idx == 0 and doc_lines[0][0] == "--**" else "--"
            # Preserve exact --**** header prefix on line 0 when present
            if idx == 0 and doc_lines[0][0] == "--****":
                pfx = "--****"
            if cb:
                out.append(f"{pfx} {cb}")
            else:
                out.append(pfx)
        doc_lines = []

    while i < n:
        ln = lines[i]
        st = ln.strip()

        if st.startswith("--****"):
            flush_doc_block()
            rest = st[6:].strip()
            out.append("--****")
            if rest:
                out.extend([f"-- {x}" if x else "--" for x in convert_creole_block([rest], is_euphoria_comment=True)])
            j = i + 1
            sec_buf: list[str] = []
            bi_line: str | None = None
            while j < n and lines[j].strip().startswith("--") and not lines[j].strip().startswith("--**"):
                if re.match(r"^\s*--\s*<built-in>", lines[j]):
                    # Flush anything before <built-in> (like Signature:), emit clean <built-in> line, keep converting rest!
                    if sec_buf:
                        conv_pre = convert_creole_block(sec_buf, is_euphoria_comment=True)
                        for cs in conv_pre:
                            out.append(f"-- {cs}" if cs else "--")
                        sec_buf = []
                    out.append(re.sub(r"##([^#]+)##", r"\1", lines[j]))
                    j += 1
                    continue
                b = lines[j].strip()[2:]
                if b.startswith(" "):
                    b = b[1:]
                sec_buf.append(b)
                j += 1
            if sec_buf:
                conv_sec = convert_creole_block(sec_buf, is_euphoria_comment=True)
                for cs in conv_sec:
                    out.append(f"-- {cs}" if cs else "--")
            i = j
            continue

        if st.startswith("--**"):
            flush_doc_block()
            saw_doc_starstar = True
            in_doc_comment = True
            indent = ln[: len(ln) - len(ln.lstrip())]
            rest = st[4:]
            if rest.startswith(" "):
                rest = rest[1:]
            # Single-line inline constant doc `--** ...`
            if rest.strip() and (i + 1 >= n or not lines[i + 1].strip().startswith("--")):
                cb = convert_creole_inline(rest.strip())
                out.append(f"{indent}--** {cb}")
                in_doc_comment = False
                saw_doc_starstar = False
                i += 1
                continue
            doc_lines.append(("--**", rest))
            i += 1
            continue

        if in_doc_comment:
            if re.match(r"^\s*--\s*<built-in>", ln):
                flush_doc_block()
                out.append(re.sub(r"##([^#]+)##", r"\1", ln))
                in_doc_comment = False
                saw_doc_starstar = False
                i += 1
                continue
            if st.startswith("--"):
                b = st[2:]
                if b.startswith(" "):
                    b = b[1:]
                doc_lines.append(("--", b))
                i += 1
                continue
            # End of --** block!
            flush_doc_block()
            in_doc_comment = False
            # Drop single blank line immediately before public/export/global routine declaration
            if saw_doc_starstar and st == "" and i + 1 < n and _RT_DECL_RE.match(lines[i + 1]):
                saw_doc_starstar = False
                i += 1
                continue
            saw_doc_starstar = False
            out.append(ln)
            i += 1
            continue

        out.append(ln)
        i += 1

    flush_doc_block()
    new_txt = "\n".join(out) + ("\n" if orig.endswith("\n") else "")
    if new_txt != orig:
        path.write_text(new_txt, encoding="utf-8")
        return True
    return False


def migrate_txt_to_md(src: Path, dst: Path) -> None:
    lines = src.read_text(encoding="utf-8", errors="replace").splitlines()
    conv = convert_creole_block(lines, is_euphoria_comment=False)
    # Trim excessive consecutive blank lines
    cleaned: list[str] = []
    blank = 0
    for ln in conv:
        if not ln.strip():
            blank += 1
            if blank <= 1:
                cleaned.append("")
        else:
            blank = 0
            cleaned.append(ln)
    dst.parent.mkdir(parents=True, exist_ok=True)
    dst.write_text("\n".join(cleaned).strip() + "\n", encoding="utf-8")


def split_refman2() -> None:
    src = ROOT / "docs" / "refman_2.txt"
    if not src.is_file():
        return
    txt = src.read_text(encoding="utf-8", errors="replace")
    parts = re.split(r"(?m)^%%output=([a-z0-9_]+)\s*$", txt)
    mapping = {
        "lang_def": "objects.md",
        "lang_decl": "declarations.md",
        "lang_assignment": "assignments.md",
        "lang_branch": "branching.md",
        "lang_loop": "loops.md",
        "lang_flow": "flow_control.md",
        "lang_short_circuit": "short_circuit.md",
        "lang_toplevel": "top_level.md",
    }
    for idx in range(1, len(parts), 2):
        key = parts[idx].strip()
        body = parts[idx + 1]
        if key not in mapping:
            continue
        dst = ROOT / "docs" / "language" / mapping[key]
        conv = convert_creole_block(body.splitlines(), is_euphoria_comment=False)
        cleaned: list[str] = []
        blank = 0
        for ln in conv:
            if not ln.strip():
                blank += 1
                if blank <= 1:
                    cleaned.append("")
            else:
                blank = 0
                cleaned.append(ln)
        dst.parent.mkdir(parents=True, exist_ok=True)
        dst.write_text("\n".join(cleaned).strip() + "\n", encoding="utf-8")
        print(f"  split refman_2.txt -> {dst.relative_to(ROOT)}")


def main() -> int:
    # 1. Restore docs/release/1.0.0.txt from commit aba05231
    res = subprocess.run(
        ["git", "show", "aba05231:docs/release/1.0.0.txt"],
        cwd=ROOT, capture_output=True, text=True,
    )
    if res.returncode == 0 and res.stdout.strip():
        (ROOT / "docs" / "release" / "1.0.0.txt").write_text(res.stdout, encoding="utf-8")
        print("Restored docs/release/1.0.0.txt (July 1993) from aba05231")

    # 2. Standalone docs/*.txt -> docs/{intro,language,guides,tools,release}/*.md
    doc_map = {
        "docs/welcome.txt": "docs/intro/welcome.md",
        "docs/installing.txt": "docs/intro/installing.md",
        "docs/using_euphoria.txt": "docs/intro/using.md",
        "docs/licensing.txt": "docs/intro/licensing.md",
        "docs/credits.txt": "docs/intro/credits.md",
        "docs/syntax.txt": "docs/language/syntax.md",
        "docs/internals.txt": "docs/language/internals.md",
        "docs/threading.txt": "docs/guides/threading.md",
        "docs/tasking.txt": "docs/guides/tasking.md",
        "docs/e2c.txt": "docs/guides/translator.md",
        "docs/debug.txt": "docs/guides/debugging.md",
        "docs/bind.txt": "docs/guides/binding.md",
        "docs/dynamic.txt": "docs/guides/dynamic.md",
        "docs/database.txt": "docs/guides/database.md",
        "docs/preproc.txt": "docs/guides/preprocessor.md",
        "docs/perform.txt": "docs/guides/performance.md",
        "docs/platform.txt": "docs/guides/platform.md",
        "docs/trouble.txt": "docs/guides/troubleshooting.md",
        "docs/eutest.txt": "docs/tools/eutest.md",
        "docs/dis.txt": "docs/tools/eudis.md",
        "docs/eudist.txt": "docs/tools/eudist.md",
        "docs/release/mt_1.0.0.txt": "docs/release/mt_1.0.0.md",
    }
    for srel, drel in doc_map.items():
        sp = ROOT / srel
        if sp.is_file():
            migrate_txt_to_md(sp, ROOT / drel)
            print(f"  migrated {srel} -> {drel}")

    split_refman2()

    # 3. Placeholder new guides/tools pages (to be enriched by Wave 2 shards)
    placeholders = {
        "docs/guides/migration_from_oe4.md": (
            "# Migrating from OpenEuphoria 4.x to Euphoria MT 1.0.0\n\n"
            "Summary of key differences when upgrading from OpenEuphoria 4.0/4.1/4.2 to Euphoria MT 1.0.0.\n"
        ),
        "docs/tools/eucoverage.md": (
            "# Code Coverage (`eucoverage`)\n\n"
            "Guide to collecting and reporting Euphoria code coverage with `eucoverage`.\n"
        ),
        "docs/tools/eumt_lsp.md": (
            "# Language Server & IDE (`eumt-lsp`)\n\n"
            "Official Language Server Protocol (LSP 3.17) server and VS Code extension for Euphoria MT.\n"
        ),
        "docs/tools/docs_generator.md": (
            "# Documentation Generator (`tools/build_docs.py`)\n\n"
            "First-party Markdown documentation generator replacing legacy `eudoc` and `creole`.\n"
        ),
    }
    for drel, content in placeholders.items():
        dp = ROOT / drel
        if not dp.is_file():
            dp.parent.mkdir(parents=True, exist_ok=True)
            dp.write_text(content, encoding="utf-8")
            print(f"  created placeholder {drel}")

    # 4. Migrate all 62 include/**/*.e modules listed in docs/docs.json
    manifest = json.loads((ROOT / "docs" / "docs.json").read_text(encoding="utf-8"))
    api_sec = next(s for s in manifest["sections"] if s["id"] == "api")
    changed = 0
    total = 0
    for cat in api_sec["categories"]:
        for mod in cat["modules"]:
            mp = ROOT / mod["source"]
            if mp.is_file():
                total += 1
                if migrate_euphoria_file(mp):
                    changed += 1
    print(f"Migrated {changed}/{total} stdlib modules under include/.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
