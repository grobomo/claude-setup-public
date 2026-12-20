#!/usr/bin/env python3
"""#1414: eval gate for tools/find-relevant-notes (plan auto-recall 1b, #1147).

Fixture tests/fixtures/recall-eval.json: 20 cases. Each is a lesson whose
title names one card (#N) and the text of the one merged PR for that card
(title + "## Plan" section; lines that mention a lesson removed, so the
query never names the answer). Built once, so CI needs no network.

Gate: the expected lesson is in the top 5 lessons for at least 15 of 20,
and the full search beats a title-only baseline (the same BM25, but the
index holds lesson titles only). Prints the score and the worst misses.
"""
import importlib.machinery, importlib.util, json, os, sys, tempfile

D = os.path.dirname(os.path.dirname(os.path.realpath(__file__)))
TOP, NEED = 5, 15


def load_tool():
    path = os.path.join(D, "tools", "find-relevant-notes")
    ld = importlib.machinery.SourceFileLoader("frn", path)
    spec = importlib.util.spec_from_loader("frn", ld)
    m = importlib.util.module_from_spec(spec)
    ld.exec_module(m)
    return m


def title_index(frn, full):
    docs, post = [], {}
    for d in full["docs"]:
        if d["kind"] != "lesson":
            continue
        toks = frn.tokens(d["title"])
        for t in set(toks):
            post.setdefault(t, {})[len(docs)] = toks.count(t)
        docs.append(dict(d, len=len(toks), text=""))
    return {"docs": docs, "post": post}


def rank(frn, idx, query, want):
    """1-based rank of want among lessons, or None."""
    lessons = [d["file"] for _, d in frn.search(idx, query, [])
               if d["kind"] == "lesson"]
    return lessons.index(want) + 1 if want in lessons else None


def main():
    frn = load_tool()
    cases = json.load(open(os.path.join(D, "tests/fixtures/recall-eval.json")))
    with tempfile.TemporaryDirectory() as st:
        full = frn.load_index(D, st)
    base = title_index(frn, full)
    have = {d["file"] for d in full["docs"]}
    fail = 0
    if len(cases) != 20:
        print("FAIL fixture has %d cases, want 20" % len(cases)); fail = 1
    hit = bhit = 0
    miss = []
    for c in cases:
        if c["lesson"] not in have:
            print("FAIL fixture lesson missing: %s" % c["lesson"]); fail = 1
            continue
        r = rank(frn, full, c["query"], c["lesson"])
        b = rank(frn, base, c["query"], c["lesson"])
        hit += r is not None and r <= TOP
        bhit += b is not None and b <= TOP
        if not (r and r <= TOP):
            miss.append((r or 9999, c["card"], c["lesson"], r))
    print("score: %d/%d in top %d (title-only baseline %d/%d)"
          % (hit, len(cases), TOP, bhit, len(cases)))
    for _, card, f, r in sorted(miss, reverse=True)[:5]:
        print("  miss #%s %s rank %s" % (card, f, r or "none"))
    if hit >= NEED:
        print("ok   top-%d hits %d >= %d" % (TOP, hit, NEED))
    else:
        print("FAIL top-%d hits %d < %d" % (TOP, hit, NEED)); fail = 1
    if hit > bhit:
        print("ok   beats title-only baseline (%d > %d)" % (hit, bhit))
    else:
        print("FAIL not better than title-only baseline (%d <= %d)"
              % (hit, bhit)); fail = 1
    return fail


if __name__ == "__main__":
    sys.exit(main())
