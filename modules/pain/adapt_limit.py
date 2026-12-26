#!/usr/bin/env python3
"""Pain noise adaptation (#3150, part of #1728).
Move the alert limit of a noise kind, only inside its bounds in
catalog.json "limit_bounds" (kind -> {min, max}). Refused (exit 2,
nothing logged): a safety kind, a kind with no bounds, a value outside
the bounds, a --from outside the bounds, a --from equal to --to. A move writes one master-log line: part pain, kind
adapt.limit, subject = kind, msg "from=A to=B min=X max=Y".
usage: adapt_limit.py --kind K --from A --to B
Env: PAIN_CATALOG (test), MASTER_LOG_CMD (default tools/master-log).
"""
import argparse, json, os, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))


class Refused(Exception):
    pass


def check(cat, kind, new, old=None):
    row = cat.get("kinds", {}).get(kind)
    if row is None:
        raise Refused("unknown kind %s" % kind)
    if row.get("tag") != "noise":
        raise Refused("%s is not a noise kind" % kind)
    b = cat.get("limit_bounds", {}).get(kind)
    if not b:
        raise Refused("%s has no bounds" % kind)
    if not (b["min"] <= new <= b["max"]):
        raise Refused("%s: %g outside %g..%g" % (kind, new, b["min"], b["max"]))
    if old is not None:
        if not (b["min"] <= old <= b["max"]):
            raise Refused("%s: from %g outside %g..%g" % (kind, old, b["min"], b["max"]))
        if old == new:
            raise Refused("%s: from equals to" % kind)
    return b


def adapt(cat, kind, old, new, cmd=None):
    b = check(cat, kind, new, old)
    cmd = cmd or os.environ.get("MASTER_LOG_CMD") or os.path.join(HERE, "..", "..", "tools", "master-log")
    msg = "from=%g to=%g min=%g max=%g" % (old, new, b["min"], b["max"])
    subprocess.run([cmd, "add", "pain", "adapt.limit", "1", kind, msg],
                   stdin=subprocess.DEVNULL, timeout=20, check=True)
    return new


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--kind", required=True)
    ap.add_argument("--from", dest="old", type=float, required=True)
    ap.add_argument("--to", type=float, required=True)
    a = ap.parse_args()
    path = os.environ.get("PAIN_CATALOG") or os.path.join(HERE, "catalog.json")
    try:
        cat = json.load(open(path))
        print("limit %s -> %g" % (a.kind, adapt(cat, a.kind, a.old, a.to)))
    except Refused as e:
        print("refused: %s" % e, file=sys.stderr)
        sys.exit(2)
    except (OSError, subprocess.SubprocessError) as e:
        print("failed: %s" % e, file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
