#!/usr/bin/env python3
"""Pain prediction: days in a row a signal sat at or under its floor (#3154,
part of #1728), for the report.

Run: python3 -I modules/pain/below_floor.py --signal merged_prs --series FILE --day YYYY-MM-DD
FILE is a JSON list of {"day": "YYYY-MM-DD", "actual": N}. Counting goes back
from --day one calendar day at a time while actual <= floor (the floor is
catalog.json "predict.<signal>.floor"). A day above the floor stops the count;
a missing day (or actual null) is not counted and stops it too.
Prints one line: "below floor for N days" (N may be 0). Read-only, no log line.
No floor: exit 2, one stderr line, nothing printed. Test knob: PAIN_CATALOG.
"""
import argparse, datetime, json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))


def die(msg):
    sys.stderr.write("below_floor: %s\n" % msg)
    sys.exit(2)


def load_floor(signal):
    path = os.environ.get("PAIN_CATALOG") or os.path.join(HERE, "catalog.json")
    try:
        with open(path) as f:
            row = json.load(f).get("predict", {}).get(signal)
    except (OSError, ValueError, AttributeError) as e:
        die("cannot read catalog: %s" % e)
    fl = row.get("floor") if isinstance(row, dict) else None
    if isinstance(fl, bool) or not isinstance(fl, (int, float)):
        die("no floor for predict.%s in catalog" % signal)
    return float(fl)


def load_series(path):
    try:
        with open(path) as f:
            rows = json.load(f)
        return {str(r["day"]): float(r["actual"]) for r in rows if r.get("actual") is not None}
    except (OSError, ValueError, TypeError, KeyError, AttributeError) as e:
        die("cannot read series: %s" % e)


def count_below(days, day, floor):
    try:
        d = datetime.date.fromisoformat(day)
    except ValueError:
        die("bad --day: %s" % day)
    n = 0
    while d.isoformat() in days and days[d.isoformat()] <= floor:
        n += 1
        d -= datetime.timedelta(days=1)
    return n


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--signal", required=True)
    ap.add_argument("--series", required=True)
    ap.add_argument("--day", required=True)
    a = ap.parse_args()
    floor = load_floor(a.signal)
    n = count_below(load_series(a.series), a.day, floor)
    print("below floor for %d day%s" % (n, "" if n == 1 else "s"))


if __name__ == "__main__":
    main()
