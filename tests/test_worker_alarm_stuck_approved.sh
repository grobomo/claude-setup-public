#!/bin/bash
# tools/worker-alarm STUCK APPROVED (#4117, RCA 0043 fix A): a PR with
# an OK on its head that conflicts for over 60 min is a fault, one
# per PR + head. S=path overrides the script (mutation checks).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# shellcheck source=tests/worker-alarm-lib.sh
. "$(dirname "$0")/lib/hermetic-header.sh"
. "$(dirname "$0")/worker-alarm-lib.sh"
export ALARM_PRS_TTL=0  # each run reads prs.json fresh
H1=aaaaaaaaaaaabbbbbbbbbbbbbbbbbbbbbbbbbbbb
H2=dddddddddddd0000000000000000000000000000
# prh HEAD MERGEABLE: approved-age 1 h PR 3555, created 1 h ago
prh() { printf '[{"number":3555,"headRefName":"claude6/3946-x","headRefOid":"%s","createdAt":"%s","mergeable":"%s"}]' \
  "$1" "$(iso $((NOW-3600)))" "$2" >"$T/prs.json"; }
touch "$REVIEW_DIR/pr-3555-aaaaaaaaaaaa.ok" "$REVIEW_DIR/pr-3555-dddddddddddd.ok"
# rb: the router started a rebase run on PR 3555 (#4990)
rb() { sql "CREATE TABLE IF NOT EXISTS fix_starts(pr TEXT, at INTEGER)" "INSERT INTO fix_starts VALUES('u/pull/3555', $NOW)"; }
n() { grep -c "STUCK APPROVED" <<<"$OUT"; }
reset; rb; hb busy; prh $H1 CONFLICTING; run
chk "C0 first sight: none" '! has "STUCK APPROVED"'
NOW=$((T0+59*60)); hb busy; run
chk "C1 59 min: none" '! has "STUCK APPROVED"'
NOW=$((T0+61*60)); hb busy; run; A=$(n)
NOW=$((T0+62*60)); hb busy; run; B=$(n)
chk "C2 61 min: one fault over two runs" '[ "$A" = 1 ] && [ "$B" = 0 ]'
NOW=$((T0+63*60)); hb busy; prh $H2 CONFLICTING; run
chk "C3 new head: not due yet" '! has "STUCK APPROVED"'
NOW=$((T0+124*60)); hb busy; run
chk "C4 new head past 60 min: new fault" 'has "STUCK APPROVED: PR 3555 approved at ddddddd"'
reset; hb busy; prh $H1 CONFLICTING; run
NOW=$((T0+16*60)); hb busy; run
chk "C7 no rebase started, 16 min: fault names the rebase" 'has "STUCK APPROVED: PR 3555" && has "none started"'
reset; rb; hb busy; prh $H1 CONFLICTING; run
NOW=$((T0+16*60)); hb busy; run
chk "C8 rebase started, 16 min: no fault yet" '! has "STUCK APPROVED"'
reset; hb busy; prh $H1 MERGEABLE; run
NOW=$((T0+61*60)); hb busy; run
chk "C5 approved, mergeable: no fault" '! has "STUCK APPROVED"'
rm -f "$REVIEW_DIR"/pr-3555-*.ok
reset; hb busy; prh $H1 CONFLICTING; run
NOW=$((T0+61*60)); hb busy; run
chk "C6 no OK: no fault" '! has "STUCK APPROVED"'
finish
