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


def seen_parts(log_dir, since):
    """Parts with a line at or after since. Raises OSError if master.jsonl is unreadable."""
    seen = set()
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
    return seen


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--repo", default=ROOT)
    ap.add_argument("--days", type=float, default=7)
    ap.add_argument("--dry-run", action="store_true", help="print, write no line")
    a = ap.parse_args(argv)
    ml = load_writer(ROOT)
    log_dir = ml._dir()
    try:
        seen = seen_parts(log_dir, ml._now() - a.days * 86400)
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
    print("check-silent-parts: %d parts, %d expected, %d silent" % (len(parts), len(expected), len(silent)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
