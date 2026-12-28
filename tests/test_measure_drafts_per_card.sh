#!/bin/bash
# Test tools/measure-drafts-per-card (#3636). Run: bash tests/test_measure_drafts_per_card.sh
T=$(dirname "$0")/../tools/measure-drafts-per-card
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
NOW=2000000
fail=0
chk() { # name want got
  if [ "$2" = "$3" ]; then echo "ok $1"; else echo "FAIL $1: want $2 got $3"; fail=1; fi
}
cat > "$D/a.jsonl" <<L
{"t": 1999000, "result": "posted", "why": "", "keys": ["a", "b"], "adopted": [], "tokens": 1, "draft_s": 5}
{"t": 1999100, "result": "posted", "why": "", "keys": ["c", "d", "e", "f"], "adopted": [], "tokens": 1, "draft_s": 6}
{"t": 1999200, "result": "error", "why": "x", "keys": [], "adopted": [], "tokens": null, "draft_s": 7}
{"t": 1999300, "result": "idle", "why": "", "keys": [], "adopted": [], "tokens": null}
{"t": 1000000, "result": "posted", "why": "", "keys": ["o"], "adopted": [], "tokens": 1, "draft_s": 9}
not json at all
L
chk three-drafts '{"drafts": 3, "cards": 6, "drafts_per_card": 0.5, "over_1_5": false}' "$("$T" --now "$NOW" "$D/a.jsonl")"
cat > "$D/b.jsonl" <<L
{"t": 1999000, "result": "posted", "keys": ["a"], "draft_s": 5}
{"t": 1999100, "result": "posted", "keys": ["b"], "draft_s": 5}
{"t": 1999200, "result": "error", "keys": [], "draft_s": 5}
{"t": 1999300, "result": "error", "keys": [], "draft_s": 5}
L
chk over '{"drafts": 4, "cards": 2, "drafts_per_card": 2.0, "over_1_5": true}' "$("$T" --now "$NOW" "$D/b.jsonl")"
# Exact boundary (decision 0249: switch above 1.5, not at it).
cat > "$D/d.jsonl" <<L
{"t": 1999000, "result": "posted", "keys": ["a"], "draft_s": 5}
{"t": 1999100, "result": "posted", "keys": ["b"], "draft_s": 5}
{"t": 1999200, "result": "error", "keys": [], "draft_s": 5}
L
chk exact-1.5 '{"drafts": 3, "cards": 2, "drafts_per_card": 1.5, "over_1_5": false}' "$("$T" --now "$NOW" "$D/d.jsonl")"
chk just-over 2.0 "$("$T" --now "$NOW" "$D/b.jsonl" | python3 -c 'import json,sys;d=json.load(sys.stdin);print(d["drafts_per_card"] if d["over_1_5"] else "notover")')"
: > "$D/c.jsonl"
chk empty '{"drafts": 0, "cards": 0, "drafts_per_card": null, "over_1_5": false}' "$("$T" --now "$NOW" "$D/c.jsonl")"
chk env-dir 2.0 "$(cp "$D/b.jsonl" "$D/planner-ticks.jsonl"; PLANNER_STATE_DIR="$D" "$T" --now "$NOW" | python3 -c 'import json,sys;print(json.load(sys.stdin)["drafts_per_card"])')"
"$T" /nonexistent >/dev/null 2>&1; chk missing-file 2 "$?"
exit $fail
