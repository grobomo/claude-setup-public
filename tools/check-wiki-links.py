#!/usr/bin/env python3
"""check-wiki-links.py: every wiki page is in the index, every relative
link points to a file that exists.

  python3 tools/check-wiki-links.py [WIKI_DIR]   (default: wiki/)

Index = WIKI_DIR/README.md. Links: markdown [text](target); web links
(scheme:) and pure #anchors are skipped. Exit 0 clean, 1 findings.
"""
import os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def check(w):
    idx = open(os.path.join(w, "README.md"), encoding="utf-8").read()
    pages = sorted(os.path.relpath(os.path.join(d, n), w)
                   for d, _, ns in os.walk(w) for n in ns if n.endswith(".md"))
    out = [f"not in the index: {p}" for p in pages if p != "README.md" and f"({p})" not in idx]
    for p in pages:
        text = open(os.path.join(w, p), encoding="utf-8").read()
        for m in re.finditer(r"\]\(([^)\s#]+)(?:#[^)]*)?\)", text):
            t = m.group(1)
            if re.match(r"[A-Za-z][A-Za-z0-9+.-]*:", t):
                continue
            if not os.path.exists(os.path.normpath(os.path.join(w, os.path.dirname(p), t))):
                out.append(f"broken link in {p}: {t}")
    return out


def main(a):
    w = a[0] if a else os.path.join(ROOT, "wiki")
    found = check(w)
    for f in found:
        print(f)
    print(f"wiki check: {len(found)} finding(s)")
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
