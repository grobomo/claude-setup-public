#!/usr/bin/env python3
"""Pain prediction: one predict.<signal> master-log line per day (#3102,
plan wiki/plans/pain-positive-signals.md items a and d).

Run: python3 -I modules/pain/predict.py --signal merged_prs --series FILE --day YYYY-MM-DD
FILE is a JSON list of {"day": "YYYY-MM-DD", "actual": N}. Only days before
--day are replayed (date order) through holt.step and surprise.spread_update;
no state file is kept. A day missing from FILE (or with actual null) is absent,
never zero. holt.expected then gives the forecast, never below the floor.
floor, spread_lo, spread_hi come from catalog.json "predict.<signal>".
No floor: exit 2, one stderr line, nothing written.
Writes one line via $MASTER_LOG_CMD (default tools/master-log): part pain,
kind predict.<signal>, subject = day. The level is 1: master-log drops a
level 0 add, so the pain.json rule gives the kind level 0 instead (#2977).
Test knob: PAIN_CATALOG.
"""
import argparse, json, os, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import holt, surprise


def die(msg):
    sys.stderr.write("predict: %s\n" % msg)
    sys.exit(2)


def load_params(signal):
    path = os.environ.get("PAIN_CATALOG") or os.path.join(HERE, "catalog.json")
    try:
        with open(path) as f:
            row = json.load(f).get("predict", {}).get(signal)
    except (OSError, ValueError) as e:
        die("cannot read catalog: %s" % e)
    if not isinstance(row, dict) or not isinstance(row.get("floor"), (int, float)):
        die("no floor for predict.%s in catalog" % signal)
    lo, hi = row.get("spread_lo"), row.get("spread_hi")
    if not all(isinstance(v, (int, float)) for v in (lo, hi)) or not 0 < lo <= hi:
        die("bad spread_lo/spread_hi for predict.%s" % signal)
    return float(row["floor"]), float(lo), float(hi)


def load_series(path):
    try:
        with open(path) as f:
            rows = json.load(f)
        days = {}
        for r in rows:
            if r.get("actual") is not None:
                days[str(r["day"])] = float(r["actual"])
        return days
    except (OSError, ValueError, TypeError, KeyError, AttributeError) as e:
        die("cannot read series: %s" % e)


def predict(days, day, floor, lo, hi):
    """Replay days strictly before `day` (ISO dates sort as text)."""
    state, spread = None, hi
    for d in sorted(k for k in days if k < day):
        exp = holt.expected(state, floor)
        spread = surprise.spread_update(spread, days[d] - exp, lo, hi)
        state = holt.step(state, days[d])
    return holt.expected(state, floor), spread


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--signal", required=True)
    ap.add_argument("--series", required=True)
    ap.add_argument("--day", required=True)
    a = ap.parse_args()
    floor, lo, hi = load_params(a.signal)
    exp, spread = predict(load_series(a.series), a.day, floor, lo, hi)
    msg = "day=%s expected=%.4f floor=%g spread=%.4f" % (a.day, exp, floor, spread)
    cmd = os.environ.get("MASTER_LOG_CMD") or os.path.join(HERE, "..", "..", "tools", "master-log")
    try:
        subprocess.run([cmd, "add", "pain", "predict." + a.signal, "1", a.day, msg],
                       stdin=subprocess.DEVNULL, timeout=20, check=True)
    except (OSError, subprocess.SubprocessError) as e:
        die("master-log failed: %s" % e)
    print(msg)


if __name__ == "__main__":
    main()
