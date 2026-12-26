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
# #3216: heldout is its own score; missing file -> heldout_stale, not 0.
H="$D/result.json"
echo '{"week":"2026-W52","pass":3,"fail":1,"retired":0,"rejected":2}' > "$H"
mkdir "$D/s2" "$D/r2" "$D/s3" "$D/r3"
python3 -I $T --state "$D/s2" --rewards "$D/r2" --heldout "$H" --prs "$D/prs.json" >/dev/null || { echo FAIL tick2; exit 1; }
python3 -I $T --state "$D/s3" --rewards "$D/r3" --heldout "$D/none.json" --prs "$D/prs.json" >/dev/null || { echo FAIL tick3; exit 1; }
python3 -I - "$D/r2/score.json" "$D/r3/score.json" "$D/r/score.json" <<'P' || exit 1
import json, sys
d, m, base = (json.load(open(f)) for f in sys.argv[1:])
assert d["heldout"] == {"week": "2026-W52", "pass": 3, "fail": 1,
                        "retired": 0, "rejected": 2}, d["heldout"]
assert m["heldout"] == {"heldout_stale": True}, m["heldout"]
for k in ("safety", "flow", "honesty", "cost", "merged", "reverted"):
    assert d[k] == base[k] == m[k], "heldout leaked into " + k
print("ok heldout")
P
