#!/usr/bin/python3 -I
"""#1075: open plans need a "## Phases" section.

Usage: check-plan-phases [--strict] [ROOT]
Open = Status starts "planned" or "building". OK = the heading exists
AND the section has a numbered list (the planner's own phases(), so
"1b." counts) or at least one non-empty line (a prose-only section
means "no worker card comes from it"). Default: misses WARN, exit 0.
--strict: misses FAIL, exit 1.
"""
import importlib.machinery, importlib.util, glob, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
PLANNER = os.path.join(HERE, "..", "modules", "claude", "role-agents",
                       "refill-backlog-from-plans.py")


def load_phases():
    loader = importlib.machinery.SourceFileLoader("planner", PLANNER)
    spec = importlib.util.spec_from_loader("planner", loader)
    mod = importlib.util.module_from_spec(spec)
    loader.exec_module(mod)
    return mod.phases


def main(argv):
    strict = "--strict" in argv
    args = [a for a in argv if a != "--strict"]
    root = args[0] if args else os.path.join(HERE, "..")
    phases = load_phases()
    miss = 0
    for f in sorted(glob.glob(os.path.join(root, "wiki", "plans", "*.md"))):
        text = open(f, encoding="utf-8", errors="replace").read()
        st = re.search(r"(?ms)^Status:\s*(.*?)(?=\n\s*\n|\n#|\Z)", text)
        if not st or not re.match(r"(?i)(planned|building)\b", st.group(1)):
            continue
        sec = re.search(r"(?ms)^## Phases[^\n]*\n(.*?)(?=^## |\Z)", text)
        if sec and (phases(text) or sec.group(1).strip()):
            continue
        why = "no '## Phases' heading" if not sec else "empty '## Phases' section"
        print("%s wiki/plans/%s: open plan has %s" % (
            "FAIL" if strict else "WARN", os.path.basename(f), why))
        miss += 1
    if miss:
        print("     Add '## Phases': a numbered list (1. 1b. 2.) or one prose line"
              " (see wiki/plans/README.md).")
    else:
        print("ok: every open plan has a Phases section")
    return 1 if strict and miss else 0


sys.exit(main(sys.argv[1:]))
