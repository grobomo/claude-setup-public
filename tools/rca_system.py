#!/usr/bin/env python3
"""rca_system (#4782, part of #4347): every new RCA page names the system that prevents a repeat.

  tools/check-rca-system [ROOT]        lint every wiki/rca page numbered FIRST or later
  tools/check-rca-system --file PATH   check one page (any number)

A page needs a section "## System that prevents it" with two lines:
  Enforced by: a repo path (wiki/..., tools/..., tests/...) or a dl- key
  Proof signal: a metric and its target, with a number (e.g. "repeats per week: 0")
Older pages are not checked (FIRST); tools/delegate uses problem() for its RCA gate.
"""
import os
import re
import sys

FIRST = 193  # first page number the rule covers; older pages are grandfathered
HEAD = re.compile(r"^## System that prevents it\s*$", re.M)
ENF = re.compile(r"^Enforced by:[ \t]*(.*)$", re.M)
SIG = re.compile(r"^Proof signal:[ \t]*(.*)$", re.M)
WHAT = re.compile(r"\bdl-[0-9a-f]{8}\b|\b(?:wiki|tools|tests|modules|\.githooks|\.github)/[\w./-]+")


def problem(text):
    """'' if the page has the part; else a one-line reason."""
    m = HEAD.search(text)
    if not m:
        return 'no "## System that prevents it" section'
    rest = text[m.end():]
    nxt = re.search(r"^## ", rest, re.M)
    sec = rest[:nxt.start()] if nxt else rest
    e, s = ENF.search(sec), SIG.search(sec)
    if not e or not WHAT.search(e.group(1)):
        return '"Enforced by:" needs a repo path or a dl- key'
    v = s.group(1) if s else ""
    if len(v.split()) < 3 or not re.search(r"\d", v):
        return '"Proof signal:" needs a metric and a target with a number (3+ words)'
    return ""


def number(name):
    m = re.match(r"([0-9]{4})-.*\.md$", name)
    return int(m.group(1)) if m else None


def file_problem(path):
    """problem() for a page file; '' for a page older than FIRST."""
    k = number(os.path.basename(path))
    if k is not None and k < FIRST:
        return ""
    return problem(open(path, encoding="utf-8", errors="replace").read())


def main(argv):
    if argv[:1] == ["--file"]:
        why = problem(open(argv[1], encoding="utf-8", errors="replace").read())
        if why:
            print("%s: %s" % (argv[1], why))
        return 1 if why else 0
    root = argv[0] if argv else os.path.join(os.path.dirname(os.path.realpath(__file__)), "..")
    d = os.path.join(root, "wiki", "rca")
    bad = 0
    for n in sorted(os.listdir(d)):
        k = number(n)
        if k is None or k < FIRST:
            continue
        why = file_problem(os.path.join(d, n))
        if why:
            bad += 1
            print("wiki/rca/%s: %s (see wiki/rca/README.md, System that prevents it)" % (n, why))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
