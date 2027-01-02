#!/usr/bin/env python3
"""
verify_code_unchanged.py — Prove that documentation edits in `include/` changed
ZERO executable Euphoria tokens.

Strips all line comments (`-- ...`), block comments (`/* ... */`, supporting
nesting), and whitespace/blank lines from both the git baseline (`--base`) and
the working tree for every modified `.e`/`.ew` file under `include/`.

Preserves string literals (`"..."`, `'...'`, `` `...` ``, `\"\"\"...\"\"\"`)
verbatim so comment markers inside strings are never stripped.

Usage:
    python3 tools/verify_code_unchanged.py --base <git-ref>
"""

from __future__ import annotations

import argparse
import subprocess
import sys
from pathlib import Path


def strip_euphoria_comments(src: str) -> list[str]:
    """Return non-empty lines with comments stripped and horizontal whitespace normalized."""
    out: list[str] = []
    n = len(src)
    i = 0
    block_depth = 0
    cur: list[str] = []

    def flush() -> None:
        line = "".join(cur).strip()
        if line:
            out.append(line)
        cur.clear()

    while i < n:
        ch = src[i]

        if block_depth > 0:
            if ch == "/" and i + 1 < n and src[i + 1] == "*":
                block_depth += 1
                i += 2
            elif ch == "*" and i + 1 < n and src[i + 1] == "/":
                block_depth -= 1
                i += 2
            elif ch == "\n":
                flush()
                i += 1
            else:
                i += 1
            continue

        # Triple-quoted string """..."""
        if src[i : i + 3] == '"""':
            cur.append('"""')
            i += 3
            while i < n and src[i : i + 3] != '"""':
                if src[i] == "\n":
                    flush()
                    cur.append("\x00NL\x00")
                else:
                    cur.append(src[i])
                i += 1
            if i < n:
                cur.append('"""')
                i += 3
            continue

        # Backtick raw string `...`
        if ch == "`":
            cur.append(ch)
            i += 1
            while i < n and src[i] != "`":
                if src[i] == "\n":
                    flush()
                    cur.append("\x00NL\x00")
                else:
                    cur.append(src[i])
                i += 1
            if i < n:
                cur.append(src[i])
                i += 1
            continue

        # Double-quoted or single-quoted literal
        if ch in ('"', "'"):
            q = ch
            cur.append(ch)
            i += 1
            while i < n:
                c2 = src[i]
                cur.append(c2)
                if c2 == "\\" and i + 1 < n:
                    cur.append(src[i + 1])
                    i += 2
                    continue
                i += 1
                if c2 == q or c2 == "\n":
                    if c2 == "\n":
                        cur.pop()
                        flush()
                    break
            continue

        # Line comment --
        if ch == "-" and i + 1 < n and src[i + 1] == "-":
            i += 2
            while i < n and src[i] != "\n":
                i += 1
            continue

        # Block comment /*
        if ch == "/" and i + 1 < n and src[i + 1] == "*":
            block_depth = 1
            i += 2
            continue

        if ch == "\r":
            i += 1
            continue

        if ch == "\n":
            flush()
            i += 1
            continue

        cur.append(ch)
        i += 1

    flush()
    return out


def normalize_tokens(src: str) -> list[str]:
    """Strip comments and return non-empty normalized code lines."""
    lines = strip_euphoria_comments(src)
    # Collapse trailing/leading spaces (already done) and ignore pure CRLF differences
    return lines


def get_changed_include_files(repo: Path, base: str) -> list[str]:
    res = subprocess.run(
        ["git", "diff", "--name-only", base, "--", "include/"],
        cwd=repo,
        check=True,
        capture_output=True,
        text=True,
    )
    files = []
    for line in res.stdout.splitlines():
        p = line.strip()
        if p and (p.endswith(".e") or p.endswith(".ew")):
            files.append(p)
    return sorted(set(files))


def main() -> int:
    ap = argparse.ArgumentParser(description="Verify zero executable code changes in include/.")
    ap.add_argument("--base", default="HEAD", help="Git ref to compare working tree against")
    ap.add_argument("--repo", default=".", help="Repository root path")
    args = ap.parse_args()

    repo = Path(args.repo).resolve()
    files = get_changed_include_files(repo, args.base)
    if not files:
        print(f"OK: 0 modified .e/.ew files under include/ compared to {args.base}.")
        return 0

    failures: list[tuple[str, int, str, str]] = []
    for rel in files:
        base_res = subprocess.run(
            ["git", "show", f"{args.base}:{rel}"],
            cwd=repo,
            capture_output=True,
        )
        if base_res.returncode != 0:
            failures.append((rel, 0, "<missing in base>", "<new file>"))
            continue
        base_txt = base_res.stdout.decode("utf-8", errors="replace")
        work_path = repo / rel
        if not work_path.is_file():
            failures.append((rel, 0, "<exists>", "<deleted>"))
            continue
        work_txt = work_path.read_text(encoding="utf-8", errors="replace")

        b_lines = normalize_tokens(base_txt)
        w_lines = normalize_tokens(work_txt)
        if b_lines != w_lines:
            max_len = max(len(b_lines), len(w_lines))
            for idx in range(max_len):
                bl = b_lines[idx] if idx < len(b_lines) else "<EOF>"
                wl = w_lines[idx] if idx < len(w_lines) else "<EOF>"
                if bl != wl:
                    failures.append((rel, idx + 1, bl, wl))
                    break

    if failures:
        print(f"FAIL: Executable code changes detected in {len(failures)} file(s):")
        for rel, ln, bl, wl in failures:
            print(f"  {rel} (code-line {ln}):")
            print(f"    BASE: {bl}")
            print(f"    WORK: {wl}")
        return 1

    print(f"OK: 0 executable diffs across {len(files)} modified include/**/*.e file(s) (vs {args.base}).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
