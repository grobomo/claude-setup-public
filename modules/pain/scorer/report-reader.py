#!/usr/bin/env python3
"""Read-only reader: copy the four scores from score.json (#3226).

Plan: wiki/plans/pain-report-scores.md, step R7 / card C5.
usage: python3 -I report-reader.py SCORE_JSON OUT_DIR
Writes OUT_DIR/report.json (0640, temp file and rename):
{"seq", "ts", "scores": {safety|flow|honesty|cost: one of
  {"status": "ok", "values": {...copied...}},
  {"status": "stale"}    ts older than 2 ticks (or missing or bad),
  {"status": "no data"}  score missing or empty}}
Values are copied, never computed. No total, sum or overall key is
ever written: such keys in the input are dropped. A missing or bad
file gives "no data" four times, never 0. A tick is
PAIN_REPORT_TICK_MIN minutes (default 60). No network. Exit 2 on usage.
"""
import calendar
import json
import os
import sys
import tempfile
import time

SCORES = ("safety", "flow", "honesty", "cost")
BANNED = ("total", "sum", "overall", "score")


def _age_min(ts, now):
    try:
        t = calendar.timegm(time.strptime(ts, "%Y-%m-%dT%H:%M:%SZ"))
    except (TypeError, ValueError):
        return None
    return (now - t) / 60.0


def _clean(v):
    return {k: x for k, x in v.items()
            if isinstance(k, str) and k.lower() not in BANNED}


def read(path, now=None, tick_min=60):
    now = time.time() if now is None else now
    try:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
    except (OSError, ValueError):
        data = None
    if not isinstance(data, dict):
        data = {}
    age = _age_min(data.get("ts"), now)
    stale = age is None or age > 2 * tick_min
    out = {"scores": {}}
    for k in ("seq", "ts"):
        if isinstance(data.get(k), (int, str)) and not isinstance(
                data.get(k), bool):
            out[k] = data[k]
    for name in SCORES:
        vals = data.get(name)
        vals = _clean(vals) if isinstance(vals, dict) else {}
        if not vals:
            out["scores"][name] = {"status": "no data"}
        elif stale:
            out["scores"][name] = {"status": "stale"}
        else:
            out["scores"][name] = {"status": "ok", "values": vals}
    return out


def write(out_dir, report):
    fd, tmp = tempfile.mkstemp(dir=out_dir, prefix=".report.json.")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            os.fchmod(f.fileno(), 0o640)
            json.dump(report, f, sort_keys=True)
            f.write("\n")
        os.rename(tmp, os.path.join(out_dir, "report.json"))
    except BaseException:
        if os.path.exists(tmp):
            os.unlink(tmp)
        raise


def main(argv, now=None):
    if len(argv) != 2:
        print("usage: report-reader.py SCORE_JSON OUT_DIR", file=sys.stderr)
        return 2
    try:
        tick = float(os.environ.get("PAIN_REPORT_TICK_MIN", "60"))
    except ValueError:
        tick = 60.0
    write(argv[1], read(argv[0], now, tick))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
