#!/usr/bin/env python3
"""Fast stdlib-only repo hygiene linter replacing enforceable prose rules.

Checks:
  1. Every .gd file in scripts/ and tests/ has a sibling .gd.uid file.
  2. Every .glb file in assets/models/ has a sibling .glb.import file.
  3. Every .gd file in scripts/ and tests/ uses snake_case filenames.
  4. Every .gd file in scripts/ starts with class_name/extends and a ## purpose comment.
  5. Every .gd file in scripts/ and tests/ uses tabs for indentation (outside triple-quoted strings).
  6. Every git-tracked file avoids scratch screenshots (tmp_*.png*) and Python bytecode.
  7. Instruction markdown files are valid UTF-8 and have no broken relative links.
  8. Every docs/plan-*.md starts with a Status: line within the first 8 lines.
  9. Scripts declare UPPER_SNAKE const names (outside private _UPPER_SNAKE).
"""

from __future__ import annotations

import pathlib
import re
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SNAKE_GD_RE = re.compile(r"^[a-z0-9_]+\.gd$")
CONST_RE = re.compile(r"^const\s+([A-Za-z_][A-Za-z0-9_]*)\b")
UPPER_SNAKE_RE = re.compile(r"^_?[A-Z][A-Z0-9_]*$")
CLASS_RE = re.compile(r"^class_name\s+([A-Za-z_][A-Za-z0-9_]*)\b")
PASCAL_RE = re.compile(r"^[A-Z][A-Za-z0-9]*$")
SCRATCH_RE = re.compile(r"(^|/)tmp_.*\.png(\.import)?$|(^|/)__pycache__/|\.pyc$")
LINK_RE = re.compile(r"\[[^\]]+\]\(([^)#]+)(?:#[^)]*)?\)")
SPACE_INDENT_RE = re.compile(r"^( {2,}|\t+ +)")


def _tracked_files() -> list[pathlib.Path]:
    res = subprocess.run(
        ["git", "ls-files"],
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=True,
    )
    return [ROOT / line for line in res.stdout.splitlines() if line]


def _iter_code_lines(lines: list[str]) -> list[tuple[int, str]]:
    """Yield (lineno, line) outside triple-quoted string literals."""
    out: list[tuple[int, str]] = []
    in_triple: str | None = None
    for idx, line in enumerate(lines, 1):
        if in_triple is not None:
            if in_triple in line:
                in_triple = None
            continue
        for delim in ('"""', "'''"):
            if delim in line:
                count = line.count(delim)
                if count % 2 == 1:
                    in_triple = delim
                break
        out.append((idx, line))
    return out


def main() -> int:
    errors: list[str] = []

    # 1-5, 9: GDScript checks
    gd_files = sorted(
        list((ROOT / "scripts").rglob("*.gd")) + list((ROOT / "tests").rglob("*.gd"))
    )
    for path in gd_files:
        rel = path.relative_to(ROOT).as_posix()
        is_script = rel.startswith("scripts/")

        if not path.with_suffix(".gd.uid").exists():
            errors.append(f"{rel}: missing sibling {path.name}.uid")

        if not SNAKE_GD_RE.match(path.name):
            errors.append(f"{rel}: filename must be snake_case.gd")

        try:
            text = path.read_text(encoding="utf-8")
        except UnicodeDecodeError as exc:
            errors.append(f"{rel}: invalid UTF-8 ({exc})")
            continue

        lines = text.splitlines()

        if is_script:
            head = lines[:6]
            has_header = any(l.startswith(("class_name ", "extends ")) for l in head)
            has_doc = any(l.startswith("##") for l in head)
            if not (has_header and has_doc):
                errors.append(
                    f"{rel}: scripts/ files must start with class_name/extends and a ## purpose comment"
                )

        for lineno, line in _iter_code_lines(lines):
            stripped = line.lstrip()
            if not stripped or stripped.startswith(("#", "*")):
                continue
            if SPACE_INDENT_RE.match(line):
                errors.append(f"{rel}:{lineno}: use tabs, not leading spaces")
            m_const = CONST_RE.match(line)
            if m_const and not UPPER_SNAKE_RE.match(m_const.group(1)):
                errors.append(
                    f"{rel}:{lineno}: const '{m_const.group(1)}' must be UPPER_SNAKE"
                )
            m_class = CLASS_RE.match(line)
            if m_class and not PASCAL_RE.match(m_class.group(1)):
                errors.append(
                    f"{rel}:{lineno}: class_name '{m_class.group(1)}' must be PascalCase"
                )

    # 2: GLB import metadata
    models_dir = ROOT / "assets" / "models"
    if models_dir.exists():
        for glb in sorted(models_dir.rglob("*.glb")):
            if not glb.with_name(glb.name + ".import").exists():
                rel = glb.relative_to(ROOT).as_posix()
                errors.append(f"{rel}: missing sibling {glb.name}.import")

    # 6: Scratch screenshots / pycache
    for tracked in _tracked_files():
        rel = tracked.relative_to(ROOT).as_posix()
        if SCRATCH_RE.search(rel):
            errors.append(f"{rel}: scratch screenshot or Python bytecode must not be tracked")

    # 7-8: Docs UTF-8, broken relative links, plan Status lines
    doc_files: list[pathlib.Path] = []
    for name in ("AGENTS.md", "CLAUDE.md", "COLLABORATION.md"):
        p = ROOT / name
        if p.exists():
            doc_files.append(p)
    for sub in (ROOT / ".claude" / "skills", ROOT / "docs"):
        if sub.exists():
            doc_files.extend(sorted(sub.rglob("*.md")))

    for df in doc_files:
        rel = df.relative_to(ROOT).as_posix()
        try:
            text = df.read_text(encoding="utf-8")
        except UnicodeDecodeError as exc:
            errors.append(f"{rel}: invalid UTF-8 ({exc})")
            continue

        if rel.startswith("docs/plan-"):
            head = "\n".join(text.splitlines()[:8])
            if "Status:" not in head:
                errors.append(f"{rel}: docs/plan-*.md must start with a 'Status:' line")

        for m in LINK_RE.finditer(text):
            target = m.group(1).strip()
            if target.startswith(("http://", "https://", "mailto:")):
                continue
            resolved = (df.parent / target).resolve()
            if not resolved.exists():
                errors.append(f"{rel}: broken relative link '{target}'")

    if errors:
        print(f"lint_repo.py: {len(errors)} violation(s):", file=sys.stderr)
        for err in errors:
            print(f"  - {err}", file=sys.stderr)
        return 1

    print(
        f"lint_repo.py: OK ({len(gd_files)} .gd files, {len(doc_files)} docs checked)"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
