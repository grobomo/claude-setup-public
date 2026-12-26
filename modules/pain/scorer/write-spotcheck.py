#!/usr/bin/env python3
"""Write the weekly spot-check file (#3211, plan C2, part of #1728).

usage: write-spotcheck.py OUTDIR [WEEK_JSON]   (no file: stdin)
WEEK_JSON: {"week": "2026-W52", "week_end": ISO time,
 "cards": [{"number": N, "merged_at": ISO, "size": S}, ...]}
Picks cards with spot_check.pick (N from env PAIN_SPOTCHECK_N,
default 5) and writes OUTDIR/spotcheck.json =
{"week": W, "cards": [numbers]} by temp file and rename, so a
reader never sees half a file. The same week again rewrites the
same path. It only chooses numbers; it posts nothing.
Exit 0 written; 1 no eligible card (no file touched);
2 usage or bad input.
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import spot_check  # noqa: E402

NAME = "spotcheck.json"


def write_atomic(path, text):
    tmp = "%s.tmp.%d" % (path, os.getpid())
    try:
        with open(tmp, "w", encoding="ascii") as f:
            f.write(text)
            f.flush()
            os.fsync(f.fileno())
        os.replace(tmp, path)
    finally:
        if os.path.exists(tmp):
            os.unlink(tmp)


def main(argv, stdin=None, rng=None):
    if len(argv) not in (1, 2) or not os.path.isdir(argv[0]):
        print("usage: write-spotcheck.py OUTDIR [WEEK_JSON]",
              file=sys.stderr)
        return 2
    try:
        if len(argv) == 2:
            with open(argv[1], encoding="utf-8") as f:
                data = json.load(f)
        else:
            data = json.load(stdin or sys.stdin)
        week = data["week"]
        if not isinstance(week, str) or not week:
            raise ValueError("week")
        cards = [c for c in data["cards"] if isinstance(c, dict)]
        nums = {id(c): int(c["number"]) for c in cards}
        n = int(os.environ.get("PAIN_SPOTCHECK_N", "5"))
        if n < 1:
            raise ValueError("n")
        got = spot_check.pick(cards, data["week_end"], n, rng)
    except (OSError, ValueError, KeyError, TypeError) as e:
        print("bad input: %s" % type(e).__name__, file=sys.stderr)
        return 2
    if not got:
        print("no eligible card for %s" % week, file=sys.stderr)
        return 1
    out = {"week": week, "cards": sorted(nums[id(c)] for c in got)}
    write_atomic(os.path.join(argv[0], NAME),
                 json.dumps(out) + "\n")
    print("wrote %s %d cards" % (week, len(got)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
