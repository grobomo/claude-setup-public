#!/usr/bin/python3 -I
"""#1075: open plans need a "## Phases" section.

Usage: check-plan-phases [--strict] [ROOT]
Open = the planner's is_open() (#1443, #1446: planned, building, reviewed,
accepted, reviewed proposed, reviewed draft) plus every "proposed" (#1453:
a proposed plan is about to be built, so it needs phases too). Every plan's
first Status word must be in the planner's KNOWN set, else FAIL (always,
exit 1), so a new word cannot hide a plan from the planner again. A missing
Phases section FAILs under --strict for every open word (#1446, #1453).
OK = the heading exists
AND the section has a numbered list (the planner's own phases(), so
"1b." counts) or at least one non-empty line (a prose-only section
means "no worker card comes from it"). Default: misses WARN, exit 0.
--strict: misses FAIL, exit 1.
"""
import importlib.machinery, importlib.util, glob, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
PLANNER = os.path.join(HERE, "..", "modules", "claude", "role-agents",
                       "refill-backlog-from-plans.py")


# Open here but not for the planner: no cards from a proposed plan yet.
EXTRA_OPEN = {"proposed"}


def load_planner():
    loader = importlib.machinery.SourceFileLoader("planner", PLANNER)
    spec = importlib.util.spec_from_loader("planner", loader)
    mod = importlib.util.module_from_spec(spec)
    loader.exec_module(mod)
    return mod


# #1483: a phase item that claims to be built ("Done 2026-12-17") but has
# no #N in the planner's window; the planner's BUILT rule needs the card.
# Anchored at the item start: "done" inside prose ("done-when", "Built by
# regex") is not a phase mark.
MARK = re.compile(r"(?i)^[\s*_(\[]*(built|done|merged)\b")


def main(argv):
    strict = "--strict" in argv
    args = [a for a in argv if a != "--strict"]
    root = args[0] if args else os.path.join(HERE, "..")
    pl = load_planner()
    phases = pl.phases
    miss = bad = warn = mark = 0
    for f in sorted(glob.glob(os.path.join(root, "wiki", "plans", "*.md"))):
        text = open(f, encoding="utf-8", errors="replace").read()
        st = pl.STATUS.search(text)
        if not st:
            continue
        status = " ".join(st.group(1).split())
        if pl.status_word(status) not in pl.KNOWN:
            print("FAIL wiki/plans/%s: unknown Status word %r (known: %s)" % (
                os.path.basename(f), pl.status_word(status),
                " ".join(sorted(pl.KNOWN))))
            bad += 1
            continue
        if not (pl.is_open(status)[0] or
                pl.status_word(status) in EXTRA_OPEN):
            continue
        for label, item in phases(text):
            if MARK.search(item) and not pl.BUILT.search(item):
                print("WARN wiki/plans/%s: phase %s says built/done/merged but the"
                      " planner finds no #N (it will re-propose it): add the card,"
                      " e.g. 'built: #N'" % (os.path.basename(f), label))
                mark += 1
        nph = len(re.findall(r"(?m)^## Phases", text))
        if nph > 1:
            print("FAIL wiki/plans/%s: %d '## Phases' headings; keep one" % (
                os.path.basename(f), nph))
            bad += 1
            continue
        sec = re.search(r"(?ms)^## Phases[^\n]*\n(.*?)(?=^## |\Z)", text)
        if sec and (phases(text) or sec.group(1).strip()):
            continue
        why = "no '## Phases' heading" if not sec else "empty '## Phases' section"
        hard = strict
        print("%s wiki/plans/%s: open plan has %s" % (
            "FAIL" if hard else "WARN", os.path.basename(f), why))
        miss += hard
        warn += 1
    if bad:
        return 1
    if mark:
        print("     Phase marks: write 'built: #N' (the card) so the planner skips it.")
    if warn:
        print("     Add '## Phases': a numbered list (1. 1b. 2.) or one prose line"
              " (see wiki/plans/README.md).")
    elif not mark:
        print("ok: every open plan has a Phases section")
    return 1 if strict and miss else 0


sys.exit(main(sys.argv[1:]))
