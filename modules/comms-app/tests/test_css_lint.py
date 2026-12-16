#!/usr/bin/env python3
"""test_css_lint.py: syntax lint of the comms-app CSS (#731).

The substring tests pass on `color:var(--x)min-width:44px` (a missing
";", #724) but the browser drops the whole declaration. This splits
the CSS into rules and declarations and fails on a declaration with
no ":" or with a second `name:` inside its value. No browser needed.
Run: python3 -I test_css_lint.py [FILE.py]
Prints PASS/FAIL lines and "failed N"; exit 1 on any failure.
"""
import ast, os, re, sys

H = os.path.dirname(os.path.abspath(__file__))


def css_chunks(path):
    """CSS string constants (CSS = / CSS +=) and <style> blocks in a .py file."""
    out = []
    for n in ast.walk(ast.parse(open(path).read())):
        if isinstance(n, (ast.Assign, ast.AugAssign)):
            tg = n.targets[0] if isinstance(n, ast.Assign) else n.target
            if (isinstance(tg, ast.Name) and tg.id == "CSS"
                    and isinstance(n.value, ast.Constant)):
                out.append(("CSS@%d" % n.lineno, n.value.value))
        if isinstance(n, ast.Constant) and isinstance(n.value, str):
            for m in re.finditer(r"<style[^>]*>(.*?)</style>", n.value, re.S):
                out.append(("<style>@%d" % n.lineno, m.group(1)))
    return out


def split_top(s, ch):
    """Split on ch outside quotes and parentheses."""
    parts, cur, depth, q = [], "", 0, ""
    for c in s:
        if q:
            if c == q:
                q = ""
        elif c in "\"'":
            q = c
        elif c == "(":
            depth += 1
        elif c == ")":
            depth -= 1
        elif c == ch and depth == 0:
            parts.append(cur)
            cur = ""
            continue
        cur += c
    return parts + [cur]


def blocks(s):
    """Yield (prelude, body) per top-level {...} block; body None = unbalanced."""
    i, n = 0, len(s)
    while i < n:
        j = s.find("{", i)
        if j < 0:
            if s[i:].strip():
                yield s[i:].strip(), None
            return
        depth, k, q = 1, j + 1, ""
        while k < n and depth:
            c = s[k]
            if q:
                q = "" if c == q else q
            elif c in "\"'":
                q = c
            elif c == "{":
                depth += 1
            elif c == "}":
                depth -= 1
            k += 1
        if depth:
            yield s[i:j].strip(), None
            return
        yield s[i:j].strip(), s[j + 1:k - 1]
        i = k


def lint(css):
    """Return a list of problem strings."""
    css = re.sub(r"/\*.*?\*/", "", css, flags=re.S)
    bad = []
    for pre, body in blocks(css):
        if body is None:
            bad.append("unbalanced braces near %r" % pre[:40])
        elif "{" in body:  # @media / @supports / @keyframes: recurse
            bad += lint(body)
        else:
            for d in split_top(body, ";"):
                d = d.strip()
                if not d:
                    continue
                if ":" not in d:
                    bad.append("no ':' in %r (rule %s)" % (d[:50], pre[:40]))
                    continue
                v = d.split(":", 1)[1]
                v = re.sub(r"\"[^\"]*\"|'[^']*'", "", v)
                v = re.sub(r"url\([^)]*\)", "", v)
                if re.search(r"[A-Za-z-]+\s*:", v):
                    bad.append("missing ';' in %r (rule %s)" % (d[:60], pre[:40]))
    return bad


def main():
    path = sys.argv[1] if len(sys.argv) > 1 else os.path.join(H, "..", "serve-comms-app.py")
    fails = 0

    def check(name, ok, why=""):
        nonlocal fails
        print(("PASS  " if ok else "FAIL  ") + name + ("" if ok else ": " + why))
        fails += 0 if ok else 1

    chunks = css_chunks(path)
    check("found the CSS chunks", len(chunks) >= 4, "got %d" % len(chunks))
    for where, css in chunks:
        p = lint(css)
        check("lint %s (%d chars)" % (where, len(css)), not p, "; ".join(p[:3]))
    # the linter itself: known-bad and known-good inputs
    check("self: #724 typo caught", lint("#a{color:var(--bubble)min-width:44px}"))
    check("self: no colon caught", lint("#a{color red;top:0}"))
    check("self: unbalanced caught", lint("#a{top:0"))
    ok = "@media (a:b){#a{top:0;}}@keyframes k{0%{top:0}100%{top:1px;}}#b{background:url(data:x;y) var(--c),\"a:b\"}"
    check("self: media, keyframes, url, quotes pass", not lint(ok), "; ".join(lint(ok)))
    print("failed %d" % fails)
    sys.exit(1 if fails else 0)


main()
