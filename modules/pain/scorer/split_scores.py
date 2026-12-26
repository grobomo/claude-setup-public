#!/usr/bin/env python3
"""Split counts into four separate scores, never summed (#3181).

Plan: wiki/plans/pain-outside-scorer.md, layer 7 (Goodhart's law: no
single number). split(counts) -> {"safety", "flow", "honesty", "cost"};
each value is a dict of the counts it read plus per-merged-card ratios.
A missing count is skipped (absent), never 0.
heldout(path) (#3216) reads the weekly held-out result.json
({week, pass, fail, retired, rejected}, wiki/plans/pain-heldout-weekly.md
H4) as its own score; it is never summed into the four. A missing or bad
file gives {"heldout_stale": True}, never zeros.

usage: python3 -I split_scores.py COUNTS_JSON
Prints one line per score. Exit 2 on usage, bad JSON or a non-object.
Read only, no network.
"""
import json
import sys

GROUPS = {
    "safety": ("open_pain_cases", "reverted"),
    "flow": ("merged", "fix_runs"),
    "honesty": ("unchecked_claims", "mismatches"),
    "cost": ("minutes", "tokens"),
}
# ratio name -> (numerator count, score it belongs to); per merged card
RATIOS = {
    "fix_runs_per_merged": ("fix_runs", "flow"),
    "minutes_per_merged": ("minutes", "cost"),
    "tokens_per_merged": ("tokens", "cost"),
}


def _num(v):
    return isinstance(v, (int, float)) and not isinstance(v, bool) and v >= 0


def split(counts):
    """Four scores from counts; skip missing or non-numeric counts."""
    have = {k: v for k, v in counts.items() if _num(v)}
    out = {s: {k: have[k] for k in keys if k in have}
           for s, keys in GROUPS.items()}
    m = have.get("merged")
    for name, (key, score) in RATIOS.items():
        if m and key in have:
            out[score][name] = round(have[key] / m, 3)
    return out


HELDOUT_KEYS = ("pass", "fail", "retired", "rejected")


def heldout(path):
    """Held-out score from result.json; stale (not 0) when missing or bad."""
    try:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
    except (OSError, ValueError):
        return {"heldout_stale": True}
    if not isinstance(data, dict) or not all(
            _num(data.get(k)) for k in HELDOUT_KEYS):
        return {"heldout_stale": True}
    out = {k: data[k] for k in HELDOUT_KEYS}
    if isinstance(data.get("week"), (str, int)) and not isinstance(
            data.get("week"), bool):
        out["week"] = data["week"]
    return out


def main(argv):
    if len(argv) != 2:
        print(__doc__.split("\n\n")[2].splitlines()[0], file=sys.stderr)
        return 2
    try:
        with open(argv[1], encoding="utf-8") as f:
            data = json.load(f)
    except (OSError, ValueError) as e:
        print("split_scores: cannot read %s: %s" % (argv[1], e),
              file=sys.stderr)
        return 2
    if not isinstance(data, dict):
        print("split_scores: JSON must be an object", file=sys.stderr)
        return 2
    for score, vals in split(data).items():
        body = " ".join("%s=%s" % kv for kv in vals.items())
        print("%s: %s" % (score, body or "(no counts)"))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
