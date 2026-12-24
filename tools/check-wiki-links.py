#!/usr/bin/env python3
"""check-wiki-links.py: every wiki page is in the index, every relative
link points to a file that exists (wiki pages, and every other .md in the
repo: top README, module READMEs).

  python3 tools/check-wiki-links.py [WIKI_DIR]   (default: wiki/)

Index = WIKI_DIR/README.md. Links: markdown [text](target); web links
(scheme:) and pure #anchors are skipped. Exit 0 clean, 1 findings.
"""
import os, re, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
AUTO_INDEXED = ("lessons", "releases")  # one file per lesson, listed by tools/list-lessons


def links(base, rel, text):
    """Broken relative markdown links in one file (rel: name shown)."""
    out = []
    for m in re.finditer(r"\]\(([^)\s#]+)(?:#[^)]*)?\)", text):
        t = m.group(1)
        if re.match(r"[A-Za-z][A-Za-z0-9+.-]*:", t):
            continue  # web link (INDEX.md is not committed: no link to it, #1492)
        if not os.path.exists(os.path.normpath(os.path.join(base, os.path.dirname(rel), t))):
            out.append(f"broken link in {rel}: {t}")
    return out


def git_ignored(top, paths):
    """Paths git ignores, inside a git work tree (a stale ignored
    wiki/INDEX.md broke clones, #2667). Outside a tree: none."""
    try:
        r = subprocess.run(["git", "-C", top, "check-ignore", "-z", "--stdin"],
                           input="\0".join(paths), capture_output=True, text=True)
    except OSError:
        return set()
    if r.returncode not in (0, 1):  # 128: not a git tree
        return set()
    return {os.path.abspath(os.path.join(top, x)) for x in r.stdout.split("\0") if x}


def check(w):
    idx = open(os.path.join(w, "README.md"), encoding="utf-8").read()
    top = os.path.dirname(os.path.abspath(w))
    allmd = []
    for d, ds, ns in os.walk(top):
        ds[:] = [x for x in ds if not x.startswith(".") and x != "__pycache__"]
        allmd += [os.path.abspath(os.path.join(d, n)) for n in ns if n.endswith(".md")]
    skip = git_ignored(top, allmd)
    pages = sorted(os.path.relpath(os.path.join(d, n), w)
                   for d, _, ns in os.walk(w) for n in ns if n.endswith(".md")
                   and os.path.abspath(os.path.join(d, n)) not in skip)
    # Pages in an AUTO_INDEXED folder need no index line of their own
    # (one line per PR would make PRs conflict, #318); the folder's
    # README.md must be in the index.
    def indexed(p):
        d = p.split("/")[0]
        if re.search(r"<!--\s*Index:\s*\S", "".join(open(os.path.join(w, p), encoding="utf-8").readlines()[:20])):
            return True  # page carries its own entry (#1428)
        return f"({p})" in idx or (d in AUTO_INDEXED and p.count("/") == 1
                                   and f"({d}/README.md)" in idx)
    out = [f"not in the index: {p}" for p in pages if p != "README.md" and not indexed(p)]
    for p in pages:
        out += links(w, p, open(os.path.join(w, p), encoding="utf-8").read())
    # The rest of the repo (top README, module READMEs): links only.
    for d, ds, ns in os.walk(top):
        ds[:] = [x for x in ds if not x.startswith(".") and x != "__pycache__"
                 and os.path.abspath(os.path.join(d, x)) != os.path.abspath(w)]
        for n in ns:
            f = os.path.join(d, n)
            if n.endswith(".md") and os.path.abspath(f) not in skip:
                out += links(w, os.path.relpath(f, w), open(f, encoding="utf-8").read())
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
