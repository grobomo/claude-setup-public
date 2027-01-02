#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4981 step 3: every worker idle while worker-ok cards wait, and the router
# skips its ticks (board read failed, no usable cards list): ONE alarm line
# that names the skip reason, not ROUTER DEAD. S=path overrides the script.
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# shellcheck source=tests/worker-alarm-lib.sh
. "$(dirname "$0")/worker-alarm-lib.sh"
export ROUTE_WORKER_TICKS=$T/ticks.jsonl
WHY="cards-json: GraphQL: API rate limit already exceeded"
# skip rows: t seconds before NOW, state error, why WHY ($2 overrides)
skips() { : >"$ROUTE_WORKER_TICKS"; local ago; for ago in $1; do
  printf '{"t": %s, "w": "claude2", "state": "error", "why": "%s", "queued_ok": 0}\n' \
    $((NOW-ago)) "${2:-$WHY}" >>"$ROUTE_WORKER_TICKS"; done; }

reset; hbq idle "5,6"; run          # last full tick: idle, 2 cards queued
NOW=$((T0+900)); skips "60 180"; run  # heartbeat 15 min old, router skipping
chk "S1 skipping 15 min: one ALL IDLE line naming the rate limit" \
  '[ "$(wc -l <<<"$OUT")" = 1 ] && has "ALL IDLE: 2 startable cards Queued" && has "router skips its ticks: GraphQL: API rate limit"'
chk "S2 no ROUTER DEAD while the router skips" '! has "ROUTER DEAD"'

reset; hbq idle "5,6"; run
NOW=$((T0+500)); skips "60"; run
chk "S3 only 8 min: not yet" '[ -z "$OUT" ]'

reset; hbq idle ""; run
NOW=$((T0+700)); skips "60"; run; NOW=$((T0+1000)); skips "60"; run
chk "S4 nothing queued: ROUTER SKIPPING names the reason, no ALL IDLE" \
  'has "ROUTER SKIPPING" && has "rate limit" && ! has "ALL IDLE"'

reset; hbq idle "5,6"; run
NOW=$((T0+900)); skips "700"; run
chk "S5 skip rows older than the dead limit: ROUTER DEAD as before" 'has "ROUTER DEAD"'

reset; hbq idle "5,6"; run
NOW=$((T0+900)); : >"$ROUTE_WORKER_TICKS"; run
chk "S6 no skip rows, old heartbeat: ROUTER DEAD as before" 'has "ROUTER DEAD" && ! has "ALL IDLE"'
finish
