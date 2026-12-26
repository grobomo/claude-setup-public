#!/usr/bin/env python3
"""Prediction error vs the naive guess 'same as yesterday' (#3104).

Pure: data in, numbers out. No files, no log.
score(series, predictions) -> rows; mase(rows, window) -> float|None.
A day is an int or an ISO date string ("2026-12-25").
"""
import datetime


def _prev(day, n=1):
    if isinstance(day, str):
        d = datetime.date.fromisoformat(day)
        return (d - datetime.timedelta(days=n)).isoformat()
    return day - n


def score(series, predictions):
    """One row per day with both an actual and an expected value.
    naive = the previous day's actual; None (and naive_err None)
    when that day is absent. A missing day is never zero."""
    actual = {r["day"]: r["actual"] for r in series}
    rows = []
    for p in sorted(predictions, key=lambda r: r["day"]):
        day = p["day"]
        if day not in actual:
            continue
        a, e = actual[day], p["expected"]
        naive = actual.get(_prev(day))
        week = actual.get(_prev(day, 7))
        rows.append({
            "day": day, "actual": a, "expected": e, "naive": naive,
            "week": week,
            "week_err": None if week is None else abs(a - week),
            "err": abs(a - e),
            "naive_err": None if naive is None else abs(a - naive),
        })
    return rows


def mase(rows, window, floor=1e-9, base="naive"):
    """Mean absolute scaled error over the last `window` rows that
    have the baseline guess. base "naive" = same as yesterday,
    "week" = same day last week. None when there are none."""
    use = [r for r in rows if r[base] is not None][-window:]
    if not use or window <= 0:
        return None
    err = sum(r["err"] for r in use) / len(use)
    nerr = sum(r[base + "_err"] for r in use) / len(use)
    return err / max(nerr, floor)
