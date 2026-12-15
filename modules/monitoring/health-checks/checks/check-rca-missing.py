#!/usr/bin/env python3
"""check-rca-missing.py [GRACE_HOURS] (#523, plan: wiki/plans/health-checks.md).

Every auto-fix of run-health-checks.py gets an id saved in health.json
(st["fix_ids"]). Fail when an id is older than GRACE_HOURS (24) and no
wiki/rca/*.md page has a line "Auto-fix: ID". First output line = reason.
Test hooks: HEALTH_STATE (state file), RCA_DIR, HEALTH_NOW (epoch s).
"""
import glob, json, os, re, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", "..", ".."))


def main(argv):
    grace = float(argv[1] if len(argv) > 1 else 24) * 3600
    state = os.environ.get("HEALTH_STATE") or os.path.expanduser(
        "~/.local/state/claude-setup/health.json")
    rca = os.environ.get("RCA_DIR") or os.path.join(ROOT, "wiki", "rca")
    now = float(os.environ.get("HEALTH_NOW") or time.time())
    try:
        data = json.load(open(state))
    except (OSError, ValueError):
        print("no health state: nothing to check")
        return 0
    ids = [(x["id"], x["t"]) for st in data.values() if isinstance(st, dict)
           for x in st.get("fix_ids", [])]
    text = ""
    for f in glob.glob(os.path.join(rca, "*.md")):
        try:
            text += open(f).read() + "\n"
        except OSError:
            pass
    done = set(re.findall(r"^\s*Auto-fix:\s*(\S+)\s*$", text, re.M))
    late = sorted(i for i, t in ids if now - t > grace and i not in done)
    if late:
        print(f"RCA missing for auto-fix {', '.join(late)} (older than "
              f"{grace / 3600:g} h): write wiki/rca page with 'Auto-fix: ID'")
        return 1
    print(f"{len(ids)} auto-fix id(s), none overdue for an RCA")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
