#!/usr/bin/env python3
"""check-silent-parts: flag parts that wrote no master-log line in N days
(#2967, part of #1728; plan wiki/plans/master-log.md, "Later check").

Usage: check-silent-parts.py [--repo DIR] [--days 7] [--dry-run]

Parts = the "part" of every rules file modules/pain/master-log-rules/*.json
plus every PART named in a writer call under modules/ and tools/
(`master-log add PART`, `ml.add("PART"`, `PART = "x"` next to ml.add(PART).
A part with a rule "expected": true is skipped: the baseline's gone-quiet
check covers it. For each other part with no line in master.jsonl or
master.jsonl.1 in the window, one level 2 line guard.part-silent (subject =
the part) goes through tools/master-log add.
Also (#2992): each line in the window with level 2 or more whose kind
(for a repeat line: its "of" kind) has no rule in the part's rules file
gives one level 2 line guard.unruled per part and kind (subject "PART KIND").
Log dir and clock: the writer's (MASTER_LOG_DIR, MASTER_LOG_NOW).
Exit: 0 ok, 2 master.jsonl missing or unreadable (no line written).
"""
import argparse, datetime as dt, glob, importlib.machinery, importlib.util
import json, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
CALL_RES = [re.compile(r"master-log[\"']?\s+add\s+([a-z0-9_-]+)\s"),
            re.compile(r"\bml\.add\(\s*[\"']([a-z0-9_-]+)[\"']")]
CONST_RE = re.compile(r"^PART\b[^=\n]*=\s*[\"']([a-z0-9_-]+)[\"']", re.M)


def load_writer(root):
    p = os.path.join(root, "tools", "master-log")
    loader = importlib.machinery.SourceFileLoader("master_log", p)
    spec = importlib.util.spec_from_loader("master_log", loader)
    m = importlib.util.module_from_spec(spec)
    loader.exec_module(m)
    return m


def rules_parts(root):
    parts, expected = set(), set()
    for p in sorted(glob.glob(os.path.join(root, "modules/pain/master-log-rules/*.json"))):
        try:
            o = json.load(open(p, encoding="utf-8"))
        except (OSError, ValueError):
            continue
        part = o.get("part")
        if not part:
            continue
        parts.add(part)
        if any(r.get("expected") for r in o.get("rules", [])):
            expected.add(part)
    return parts, expected


def writer_parts(root):
    parts = set()
    for top in ("modules", "tools"):
        for dp, dns, fns in os.walk(os.path.join(root, top)):
            dns[:] = [n for n in dns if n != "tests" and not n.startswith(".")]
            for fn in fns:
                if fn.endswith(".md"):
                    continue
                try:
                    text = open(os.path.join(dp, fn), encoding="utf-8", errors="replace").read()
                except OSError:
                    continue
                for r in CALL_RES:
                    parts.update(r.findall(text))
                if "ml.add(PART" in text:
                    parts.update(CONST_RE.findall(text))
    return parts


def scan_log(log_dir, since):
    """(parts, high) for lines at or after since; high = {(part, kind)} of
    level 2+ lines, a repeat line counted as its "of" kind.
    Raises OSError if master.jsonl is unreadable."""
    seen, high = set(), set()
    for name in ("master.jsonl", "master.jsonl.1"):
        p = os.path.join(log_dir, name)
        if name != "master.jsonl" and not os.path.exists(p):
            continue
        with open(p, encoding="utf-8", errors="replace") as f:
            for line in f:
                try:
                    o = json.loads(line)
                    ts = dt.datetime.strptime(o["ts"], "%Y-%m-%dT%H:%M:%SZ")
                except (ValueError, KeyError, TypeError):
                    continue
                if ts.replace(tzinfo=dt.timezone.utc).timestamp() >= since:
                    seen.add(str(o.get("part")))
                    lv = o.get("level")
                    if isinstance(lv, int) and lv >= 2:
                        kind = o.get("of") if o.get("kind") == "repeat" else o.get("kind")
                        high.add((str(o.get("part")), str(kind)))
    return seen, high


def load_rules_lib(root):
    sys.path.insert(0, os.path.join(root, "modules", "pain"))
    import master_log_rules
    return master_log_rules


def unruled(high, rules_dir, mlr):
    """Sorted (part, kind) pairs of high with no rule (a bad rules file counts as none)."""
    out = []
    for part, kind in sorted(high):
        try:
            rules = mlr.load_rules(part, rules_dir)
        except (OSError, ValueError):
            rules = []
        if mlr.rule_for(rules, kind) is None:
            out.append((part, kind))
    return out


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--repo", default=ROOT)
    ap.add_argument("--days", type=float, default=7)
    ap.add_argument("--dry-run", action="store_true", help="print, write no line")
    a = ap.parse_args(argv)
    ml = load_writer(ROOT)
    log_dir = ml._dir()
    try:
        seen, high = scan_log(log_dir, ml._now() - a.days * 86400)
    except OSError as e:
        sys.stderr.write("check-silent-parts: cannot read the master log: %s\n" % e)
        return 2
    parts, expected = rules_parts(a.repo)
    parts |= writer_parts(a.repo)
    silent = sorted(parts - expected - seen)
    for part in silent:
        print("silent: %s" % part)
        if not a.dry_run:
            ml.add("guard", "guard.part-silent", 2, part,
                   "part %s wrote no master-log line in %g days" % (part, a.days))
    mlr = load_rules_lib(ROOT)
    bare = unruled(high, os.path.join(a.repo, "modules/pain/master-log-rules"), mlr)
    for part, kind in bare:
        print("unruled: %s %s" % (part, kind))
        if not a.dry_run:
            ml.add("guard", "guard.unruled", 2, "%s %s" % (part, kind),
                   "level 2+ line %s from part %s has no rule: capped at 1" % (kind, part))
    print("check-silent-parts: %d unruled kinds" % len(bare))
    print("check-silent-parts: %d parts, %d expected, %d silent" % (len(parts), len(expected), len(silent)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
