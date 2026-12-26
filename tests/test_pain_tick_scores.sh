#!/usr/bin/env bash
# #3198: tick --rewards publishes the four scores, no sum key.
set -u
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
T=modules/pain/scorer/tick.py
echo '[{"title":"a"},{"title":"Revert a"}]' > "$D/prs.json"
mkdir "$D/s" "$D/r"
python3 -I $T --state "$D/s" --rewards "$D/r" --prs "$D/prs.json" >/dev/null || { echo FAIL tick; exit 1; }
python3 -I - "$D/r/score.json" <<'P' || exit 1
import json, sys
d = json.load(open(sys.argv[1]))
for k in ("safety", "flow", "honesty", "cost"):
    assert isinstance(d.get(k), dict), "missing " + k
bad = [k for k in d if k in ("total", "sum", "score", "overall", "combined")
       or k.startswith(("total", "sum"))]
assert not bad, "sum key: %s" % bad
print("ok")
P
