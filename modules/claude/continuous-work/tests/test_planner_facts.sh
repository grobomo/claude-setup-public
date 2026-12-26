#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2034
# Card 3350 (#1728): show-session-facts.sh prints one "Planner 24h:" line from
# local files; a missing file shows unknown and the hook exits 0.
# Usage: bash tests/test_planner_facts.sh [FACTS_SCRIPT]
export SESSION_HEADLESS=0
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
F=${1:-$HERE/show-session-facts.sh}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export HOME=$T STATE_DIR=$T/state PROJECT_DIR=$T/p BOARD_CMD='' SECRETARY_CMD='' \
  SYSTEMCTL_CMD=true SNAPSHOT_LOG=$T/snap.log PACE_CMD='' MEMHOGS_CMD='' FLEET_BUSY_CMD='' \
  GROUP_STATUS_CMD='' BOARD_CARDS_CACHE=$T/cards.json
mkdir -p "$STATE_DIR" "$PROJECT_DIR"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: ${out:-}"; fail=$((fail+1)); fi; }
run() { out=$(sh "$F" </dev/null 2>&1); rc=$?; line=$(printf '%s\n' "$out" | grep 'Planner 24h' || true); }

run
check "1 all files missing: unknown parts" '[ "$line" = "- Planner 24h: P0 cards unknown (planner unknown, manager unknown, adopted unknown); delegate open unknown; last tick unknown" ]'
check "2 all files missing: hook exits 0" '[ "$rc" = 0 ]'

now=$(date +%s)
cat > "$T/cards.json" <<JSON
{"items": [
 {"number": 1, "state": "OPEN", "labels": ["p0-of-1728"]},
 {"number": 2, "state": "OPEN", "labels": [{"name": "p0-of-1728"}, {"name": "manager"}]},
 {"number": 3, "state": "OPEN", "labels": ["p0-of-1728"]},
 {"number": 4, "state": "CLOSED", "labels": ["p0-of-1728"]},
 {"number": 5, "state": "OPEN", "labels": ["other"]}]}
JSON
printf '{"t": %s}\n{"t": %s}\n{"t": %s}\n' $((now-100)) $((now-90000)) $((now-5)) > "$STATE_DIR/route-adopted.jsonl"
printf '{"t": %s, "card": 7, "state": "open"}\n{"t": %s, "card": 8, "state": "open"}\n{"t": %s, "card": 8, "state": "done"}\n' \
  $((now-1800)) $((now-3000)) $((now-600)) > "$STATE_DIR/delegate.jsonl"
printf '{"t": %s, "result": "skipped"}\n{"t": %s, "result": "posted"}\n' $((now-3000)) $((now-60)) > "$STATE_DIR/planner-ticks.jsonl"
run
want="- Planner 24h: P0 cards 3 (planner 2, manager 1, adopted 2); delegate open 1 (oldest 30m); last tick posted at $(date -d @$((now-60)) '+%H:%M %Z')"
check "3 all files: full line" '[ "$line" = "$want" ]'
check "4 all files: exit 0" '[ "$rc" = 0 ]'

rm -f "$STATE_DIR/delegate.jsonl"
run
check "5 one file missing: only its part is unknown" 'case "$line" in *"P0 cards 3 "*"delegate open unknown; last tick posted at"*) true ;; *) false ;; esac'
printf 'garbage\n' > "$STATE_DIR/planner-ticks.jsonl"
run
check "6 garbage file: unknown, exit 0" 'case "$line" in *"last tick unknown") [ "$rc" = 0 ] ;; *) false ;; esac'

echo "$pass passed, $fail failed"; [ "$fail" = 0 ]
