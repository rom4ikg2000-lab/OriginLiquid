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
  7. vector constructor arity — `float3(scalar, scalar)` is not a valid
     Metal constructor and is a hard compile error
  8. dead local variables — an unused local is only a warning, but it is the
     first line of the compiler diagnostic, which hides the real error below
     it in a single-line log

Checks 7 and 8 exist because of an actual device failure (0.2.6): the log
showed only `program_source:348:17: warning: unused variable 'aspect'` while
the true error was a two-scalar float3 in SoftWaves.metal. Both are detectable
without a Metal compiler, so both are checked here now.

Exit code 0 = structural checks passed (NOT a compile guarantee).
"""

import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from embed_shaders import ORDER  # single source of truth for order


# --------------------------------------------------------------------------
# Types
# --------------------------------------------------------------------------
VECTOR_TYPES = {
    "float": 1, "half": 1, "int": 1, "uint": 1, "short": 1, "ushort": 1,
    "char": 1, "uchar": 1, "bool": 1,
}
for _base in ("float", "half", "int", "uint", "short", "ushort", "char", "uchar"):
    for _n in (2, 3, 4):
        VECTOR_TYPES["%s%d" % (_base, _n)] = _n

MATRIX_TYPES = {"float2x2", "float3x3", "float4x4", "float2x3", "float3x2", "float2x4", "float4x2"}

# Declarations we care about when building a local scope table.
DECL_TYPES = set(VECTOR_TYPES) | MATRIX_TYPES | {"OLVertexOut", "OLUniforms"}

SWIZZLE = re.compile(r"\.([xyzwrgba]{1,4})\b")


def strip_comments(src: str) -> str:
    """Blank out comments without changing a single offset.

    Removing comment text would shift every index, which silently corrupts
    the file:line mapping used by the diagnostics below. Replacing each
    non-newline character with a space keeps offsets and line numbers intact.
    """
    def blank(m):
        return re.sub(r"[^\n]", " ", m.group(0))

    src = re.sub(r"/\*.*?\*/", blank, src, flags=re.S)
    src = re.sub(r"//[^\n]*", blank, src)
    return src


def find_matching(code: str, open_idx: int) -> int:
    """Index of the bracket closing the one at open_idx, or -1."""
    pairs = {"(": ")", "[": "]", "{": "}"}
    opener = code[open_idx]
    closer = pairs[opener]
    depth = 0
    for i in range(open_idx, len(code)):
        if code[i] == opener:
            depth += 1
        elif code[i] == closer:
            depth -= 1
            if depth == 0:
                return i
    return -1


def split_args(inner: str):
    """Split a call's argument list on top-level commas."""
    args, depth, cur = [], 0, ""
    for ch in inner:
        if ch in "([{":
            depth += 1
        elif ch in ")]}":
            depth -= 1
        if ch == "," and depth == 0:
            args.append(cur)
            cur = ""
        else:
            cur += ch
    if cur.strip():
        args.append(cur)
    return [a.strip() for a in args if a.strip()]


def line_of(code: str, idx: int) -> int:
    return code[:idx].count("\n") + 1


# --------------------------------------------------------------------------
# Lightweight type inference
# --------------------------------------------------------------------------
class Scope:
    """name -> component count (1 for scalars, N for vectors, None if unknown)."""

    def __init__(self, params=None, ret_types=None, globals_=None):
        self.vars = dict(globals_ or {})
        self.vars.update(params or {})
        self.ret_types = ret_types or {}

    def comps_of_expr(self, expr: str):
        """Best-effort component count of an expression.

        Arithmetic yields the widest operand, so take the max width over the
        tokens involved. A token's width is its declared width, unless it
        carries a swizzle, in which case the swizzle decides:
        `dir` -> 2, `dir.x` -> 1, `in.position.xy` -> 2.
        """
        expr = expr.strip()
        if not expr:
            return 1

        # array subscript: p[vid] has the element type of p
        expr = re.sub(r"\[[^\]]*\]", "", expr)

        best = 1
        found = False

        # function call return type: ol_finish(...) -> float3
        for name, n in self.ret_types.items():
            if n and re.search(r"\b%s\s*\(" % re.escape(name), expr):
                best = max(best, n)
                found = True

        # identifiers, each with an optional swizzle
        for m in re.finditer(r"\b([A-Za-z_]\w*)(?:\.([xyzwrgba]{1,4}))?\b", expr):
            ident, sw = m.group(1), m.group(2)
            if ident in self.ret_types:
                continue                      # function name, handled above
            if ident not in self.vars or not self.vars[ident]:
                continue                      # unknown or opaque (struct/ref)
            width = len(set(sw)) if sw else self.vars[ident]
            best = max(best, width)
            found = True

        return best if found else 1


def parse_functions(code: str):
    """Return (ret_types, functions) where functions = list of dicts."""
    ret_types = {}
    functions = []

    pattern = re.compile(
        r"(?P<attrs>(?:\b(?:inline|vertex|fragment|kernel|static|constexpr)\s+)*)"
        r"(?P<ret>[A-Za-z_]\w*)\s+"
        r"(?P<name>ol_\w+)\s*\(",
    )
    for m in pattern.finditer(code):
        name = m.group("name")
        ret = m.group("ret")
        if ret in ("return", "if", "while", "for", "switch"):
            continue
        open_paren = code.index("(", m.end() - 1)
        close_paren = find_matching(code, open_paren)
        if close_paren < 0:
            continue
        params_src = code[open_paren + 1:close_paren]

        # body
        brace = code.find("{", close_paren)
        if brace < 0:
            continue
        close_brace = find_matching(code, brace)
        if close_brace < 0:
            continue

        params = {}
        for p in split_args(params_src):
            p_clean = re.sub(r"\[\[.*?\]\]", "", p).strip()
            tokens = p_clean.replace("&", " ").replace("*", " ").split()
            if len(tokens) >= 2:
                ptype = tokens[-2]
                pname = tokens[-1]
                if ptype in DECL_TYPES and pname.isidentifier():
                    params[pname] = VECTOR_TYPES.get(ptype)

        ret_types[name] = VECTOR_TYPES.get(ret)
        functions.append({
            "name": name,
            "ret": ret,
            "params": params,
            "body": code[brace:close_brace + 1],
            "body_start": brace,
            "line": line_of(code, m.start()),
        })
    return ret_types, functions


def collect_locals(body: str):
    """Locals declared in a function body: name -> comps."""
    locals_ = {}
    decl_re = re.compile(
        r"(?:^|[;{}(])\s*(?:const\s+)?(?P<type>[A-Za-z_]\w*)\s+"
        r"(?P<name>[A-Za-z_]\w*)\s*(?=[=;,)\[])",
    )
    for m in decl_re.finditer(body):
        t = m.group("type")
        if t in DECL_TYPES:
            locals_[m.group("name")] = VECTOR_TYPES.get(t)
    return locals_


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

    # File boundaries, so diagnostics can name the source file. `code` has the
    # same length as `combined` (comments are blanked, not deleted), so every
    # index into one is valid in the other.
    boundaries = []
    offset = 0
    line_base = 1
    for name, text in parts:
        boundaries.append((offset, offset + len(text), name, line_base))
        offset += len(text) + 1          # +1 for the joining newline
        line_base += text.count("\n") + 1

    def where(idx):
        """Map a character index to (file, line within that file)."""
        combined_line = line_of(code, idx)
        for start, end, name, base in boundaries:
            if start <= idx <= end:
                return name, combined_line - base + 1
        return "?", combined_line

    # 1. Balance -----------------------------------------------------------
    for open_ch, close_ch, label in (("{", "}", "braces"), ("(", ")", "parens"), ("[", "]", "brackets")):
        depth = 0
        for i, ch in enumerate(code):
            if ch == open_ch:
                depth += 1
            elif ch == close_ch:
                depth -= 1
                if depth < 0:
                    errors.append("unbalanced %s: extra '%s' near line %d"
                                  % (label, close_ch, line_of(code, i)))
                    depth = 0
        if depth != 0:
            errors.append("unbalanced %s: %d unclosed" % (label, depth))

    ret_types, functions = parse_functions(code)
    defined = {}
    for fn in functions:
        defined.setdefault(fn["name"], 0)
        defined[fn["name"]] += 1

    # 3. Duplicates --------------------------------------------------------
    for name, count in defined.items():
        if count > 1:
            errors.append("duplicate definition of %s (%d)" % (name, count))

    # 2. Undefined calls ---------------------------------------------------
    called = set(re.findall(r"\b(ol_\w+)\s*\(", code))
    for fn in sorted(called):
        if fn not in defined:
            errors.append("call to undefined shader function: %s" % fn)

    # 4. Reversed smoothstep literals -------------------------------------
    for m in re.finditer(r"smoothstep\(\s*([0-9.]+)f?\s*,\s*([0-9.]+)f?\s*,", code):
        a, b = float(m.group(1)), float(m.group(2))
        if a >= b:
            errors.append("reversed smoothstep(%g, %g) near line %d"
                          % (a, b, line_of(code, m.start())))

    # 5. Non-MSL constructs ------------------------------------------------
    for bad in ("typeof", "auto ", "new ", "delete ", "std::", "printf", "malloc"):
        if bad in code:
            warnings.append("suspicious token in MSL: '%s'" % bad.strip())

    # 6. Entry points ------------------------------------------------------
    for entry in ("ol_vertex", "ol_fragment"):
        if defined.get(entry, 0) != 1:
            errors.append("entry point %s defined %d times (expected 1)"
                          % (entry, defined.get(entry, 0)))

    # 7. Vector constructor arity -----------------------------------------
    # Valid Metal constructors: one arg (broadcast/conversion), or arguments
    # whose component counts add up exactly to the vector width.
    for fn in functions:
        scope = Scope(params=fn["params"], ret_types=ret_types,
                      globals_=collect_locals(fn["body"]))
        for m in re.finditer(r"\b(?P<type>[A-Za-z_]\w*)\s*\(", fn["body"]):
            vtype = m.group("type")
            if vtype not in VECTOR_TYPES:
                continue
            want = VECTOR_TYPES[vtype]
            if want == 1:
                continue  # scalar cast, any arity is a different problem
            open_paren = fn["body"].index("(", m.end() - 1)
            close_paren = find_matching(fn["body"], open_paren)
            if close_paren < 0:
                continue
            args = split_args(fn["body"][open_paren + 1:close_paren])
            if len(args) == 1:
                continue
            total = sum(scope.comps_of_expr(a) for a in args)
            if total != want:
                fname, fline = where(fn["body_start"] + m.start())
                errors.append(
                    "%s:%d: %s(...) takes %d component(s) but the arguments "
                    "supply %d — %s"
                    % (fname, fline, vtype, want, total,
                       ", ".join(a.strip() for a in args)[:70]))

    # 8. Dead local variables ---------------------------------------------
    for fn in functions:
        body = fn["body"]
        locals_ = collect_locals(body)
        for lname, _comps in locals_.items():
            if lname in fn["params"]:
                continue
            uses = len(re.findall(r"\b%s\b" % re.escape(lname), body))
            if uses <= 1:
                fname, fline = where(fn["body_start"] + body.find(lname))
                warnings.append("%s:%d: local '%s' is declared but never used "
                                "(compiles to a warning that can mask the real "
                                "error in the log)" % (fname, fline, lname))

    # Report ---------------------------------------------------------------
    total_lines = combined.count("\n")
    print("shaders: %d files, %d lines, %d functions"
          % (len(parts), total_lines, len(defined)))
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
