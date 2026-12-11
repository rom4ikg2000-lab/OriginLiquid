#!/usr/bin/env python3
"""
validate_shaders.py — structural checks for the MSL sources.

There is no Apple Metal compiler on this build host, so the shaders cannot be
compiled here. This script does not pretend to replace that; it catches the
class of mistakes that are cheap to detect statically:

  1. unbalanced braces / parentheses / brackets in the concatenated source
  2. a function called by Composite.metal that is never defined
  3. duplicate function definitions
  4. reversed smoothstep edges (edge0 >= edge1 is undefined in MSL)
  5. use of `typeof`, `auto`, `new`, `delete` or other non-MSL constructs
  6. entry points present exactly once

Exit code 0 = structural checks passed (NOT a compile guarantee).
"""

import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from embed_shaders import ORDER  # single source of truth for order


def strip_comments(src: str) -> str:
    src = re.sub(r"/\*.*?\*/", "", src, flags=re.S)
    src = re.sub(r"//[^\n]*", "", src)
    return src


def main() -> int:
    if len(sys.argv) < 2:
        print("usage: validate_shaders.py <project_root>", file=sys.stderr)
        return 2
    root = os.path.abspath(sys.argv[1])
    shader_dir = os.path.join(root, "Shaders")

    errors = []
    warnings = []

    parts = []
    for name in ORDER:
        path = os.path.join(shader_dir, name)
        if not os.path.isfile(path):
            errors.append("missing shader file: %s" % name)
            continue
        with open(path, "r", encoding="utf-8") as f:
            parts.append((name, f.read()))

    combined = "\n".join(p[1] for p in parts)
    code = strip_comments(combined)

    # 1. Balance -----------------------------------------------------------
    for open_ch, close_ch, label in (("{", "}", "braces"), ("(", ")", "parens"), ("[", "]", "brackets")):
        depth = 0
        for i, ch in enumerate(code):
            if ch == open_ch:
                depth += 1
            elif ch == close_ch:
                depth -= 1
                if depth < 0:
                    line = code[:i].count("\n") + 1
                    errors.append("unbalanced %s: extra '%s' near line %d" % (label, close_ch, line))
                    depth = 0
        if depth != 0:
            errors.append("unbalanced %s: %d unclosed" % (label, depth))

    # 2/3. Function definitions and calls ---------------------------------
    defined = {}
    # Return types include built-ins (float3, void) and custom structs
    # (OLVertexOut), so the type is matched generically.
    for m in re.finditer(r"(?<![A-Za-z0-9_])"
                         r"(?:inline\s+|vertex\s+|fragment\s+|kernel\s+)?"
                         r"(?!(?:return|if|while|for|switch|case|else)\s+)"
                         r"[A-Za-z_][A-Za-z0-9_]*\s+(ol_\w+)\s*\(", code):
        name = m.group(1)
        defined.setdefault(name, 0)
        defined[name] += 1

    for name, count in defined.items():
        if count > 1:
            errors.append("duplicate definition of %s (%d)" % (name, count))

    called = set(re.findall(r"\b(ol_\w+)\s*\(", code))
    for fn in sorted(called):
        if fn not in defined:
            errors.append("call to undefined shader function: %s" % fn)

    # 4. Reversed smoothstep literals -------------------------------------
    for m in re.finditer(r"smoothstep\(\s*([0-9.]+)f?\s*,\s*([0-9.]+)f?\s*,", code):
        a, b = float(m.group(1)), float(m.group(2))
        if a >= b:
            line = code[:m.start()].count("\n") + 1
            errors.append("reversed smoothstep(%g, %g) near line %d" % (a, b, line))

    # 5. Non-MSL constructs ------------------------------------------------
    for bad in ("typeof", "auto ", "new ", "delete ", "std::", "printf", "malloc"):
        if bad in code:
            warnings.append("suspicious token in MSL: '%s'" % bad.strip())

    # 6. Entry points ------------------------------------------------------
    for entry in ("ol_vertex", "ol_fragment"):
        if defined.get(entry, 0) != 1:
            errors.append("entry point %s defined %d times (expected 1)"
                          % (entry, defined.get(entry, 0)))

    # Report ---------------------------------------------------------------
    total_lines = combined.count("\n")
    print("shaders: %d files, %d lines, %d functions" % (len(parts), total_lines, len(defined)))
    for w in warnings:
        print("  warn: %s" % w)
    for e in errors:
        print("  ERROR: %s" % e)

    if errors:
        print("STRUCTURAL CHECK FAILED")
        return 1
    print("structural checks passed (this is NOT a Metal compile)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
