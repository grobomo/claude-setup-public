#!/usr/bin/env python3
"""Daily score of the pain prediction: one score.merged_prs line (#3125,
plan wiki/plans/pain-positive-signals.md).

Run: python3 -I modules/pain/scorer/score_predict.py --series FILE --day YYYY-MM-DD [--window 30]
Reads the master log (master.jsonl.1 then master.jsonl in $MASTER_LOG_DIR,
default as tools/master-log) for predict.merged_prs lines: subject = day, msg
holds expected=N. The FIRST line dated on a day counts; a later one for the
same day is ignored (a line written after the fact must not change a score).
A line whose ts date is after its subject day (backdated) is skipped (#3328);
a line with no ts is kept.
FILE is the actuals: a JSON list of {"day", "actual"}; a missing day is
absent, never zero. predict_error.score pairs them, predict_error.mase is
the value: error scaled against "same as yesterday" over the last --window
days. Only days up to --day count.
Writes one line via $MASTER_LOG_CMD (default tools/master-log): part pain,
kind score.merged_prs, level 1 (the pain.json rule gives the kind level 0),
subject = day, msg "day=D mase=X window=N days=K"; with a week back also
week_mase=X holt_mae=H week_mae=W: mean absolute error of the Holt
prediction and of "same day last week" on the same days (#3257).
Once a day: if a score.merged_prs line for --day is already in the log,
nothing is written (exit 0). No scorable day: nothing written, exit 3.
Bad input: exit 2.
"""
import argparse, json, os, re, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import predict_error

KIND = "merged_prs"


def die(msg, code=2):
    sys.stderr.write("score_predict: %s\n" % msg)
    sys.exit(code)


def log_dir():
    d = os.environ.get("MASTER_LOG_DIR")
    if not d:
        base = os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state")
        d = os.path.join(base, "claude-setup", "master-log")
    return d


def log_events(d):
    for name in ("master.jsonl.1", "master.jsonl"):
        try:
            with open(os.path.join(d, name), encoding="ascii", errors="replace") as f:
                for raw in f:
                    try:
                        ev = json.loads(raw)
                    except ValueError:
                        continue
                    if isinstance(ev, dict):
                        yield ev
        except OSError:
            continue


def first_predictions(events, day_max):
    """{day: expected}: the first predict line per day, days <= day_max."""
    out, scored = {}, set()
    for ev in events:
        if ev.get("part") != "pain":
            continue
        day = str(ev.get("subject", ""))
        if ev.get("kind") == "score." + KIND:
            scored.add(day)
        elif ev.get("kind") == "predict." + KIND and day <= day_max and day not in out:
            if str(ev.get("ts", ""))[:10] > day:
                continue  # written after its day: backdated, never scored
            m = re.search(r"\bexpected=(-?[0-9.]+)", str(ev.get("msg", "")))
            if m:
                try:
                    out[day] = float(m.group(1))
                except ValueError:
                    pass
    return out, scored


def load_series(path, day_max):
    try:
        with open(path) as f:
            rows = json.load(f)
        return [{"day": str(r["day"]), "actual": float(r["actual"])}
                for r in rows if r.get("actual") is not None and str(r["day"]) <= day_max]
    except (OSError, ValueError, TypeError, KeyError, AttributeError) as e:
        die("cannot read series: %s" % e)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--series", required=True)
    ap.add_argument("--day", required=True)
    ap.add_argument("--window", type=int, default=30)
    a = ap.parse_args()
    if not re.fullmatch(r"\d{4}-\d{2}-\d{2}", a.day) or a.window < 1:
        die("bad --day or --window")
    preds, scored = first_predictions(log_events(log_dir()), a.day)
    if a.day in scored:
        print("score_predict: %s already scored" % a.day)
        return
    rows = predict_error.score(load_series(a.series, a.day),
                               [{"day": d, "expected": e} for d, e in preds.items()])
    m = predict_error.mase(rows, a.window)
    if m is None:
        die("no scorable day", 3)
    n = len([r for r in rows if r["naive"] is not None][-a.window:])
    msg = "day=%s mase=%.4f window=%d days=%d" % (a.day, m, a.window, n)
    wm = predict_error.mase(rows, a.window, base="week")
    if wm is not None:
        msg += " week_mase=%.4f" % wm
        use = [r for r in rows if r["week"] is not None][-a.window:]
        msg += " holt_mae=%.4f week_mae=%.4f" % (
            sum(r["err"] for r in use) / len(use),
            sum(r["week_err"] for r in use) / len(use))
    cmd = os.environ.get("MASTER_LOG_CMD") or os.path.join(HERE, "..", "..", "..", "tools", "master-log")
    try:
        subprocess.run([cmd, "add", "pain", "score." + KIND, "1", a.day, msg],
                       stdin=subprocess.DEVNULL, timeout=20, check=True)
    except (OSError, subprocess.SubprocessError) as e:
        die("master-log failed: %s" % e)
    print(msg)


if __name__ == "__main__":
    main()
