# shellcheck shell=bash
# #1782: a run cut off at the 60 min limit keeps its work. Sourced by
# test_route_cards_to_workers.sh. Same shell and variables.
# shellcheck disable=SC2016,SC2034,SC2154
cat >"$T/bin/tip" <<'XEOF'
#!/bin/bash
cat "$RT/tip" 2>/dev/null || echo 0
XEOF
chmod +x "$T/bin/tip"; export ROUTE_TIP_CMD=$T/bin/tip
# tmo_run N: a run on card N, ended with no PR after AGE minutes
tmo_run() { reset; rm -f "$T/tip"; cards "$(card "$1" Queued 3 "$W")"; r
  cards "$(card "$1" Now 3 "$W")"; sql "update routes set started=started-$(( $2 * 60 ))"
  rm -rf "$T/proc/4$1"; : >"$T/log"; }
tmo_run 5 61; echo $(( $(date +%s) )) >"$T/tip"; r
chk "TO1 cut off, branch gained commits -> saved first, Queued, no failure" '[[ $LOG == *"save claude2 5"*"note 5 claude2 timed out at the 60 min run limit; save: saved:"* && $LOG == *"move 5 Queued"* && $LOG != *unlabel* ]] && [ -z "$(sql "select n from fails")" ]'
chk "TO1b progress is counted, worker freed" '[ -z "$(rows)" ] && python3 -I -c "import sqlite3;print(sqlite3.connect(\"$T/routes.db\").execute(\"select n from timeouts\").fetchone()[0])" | grep -qx 1'
for i in 2 3; do sql "update timeouts set n=$i"; done
tmo_run 5 61; echo 0 >"$T/tip"; r
chk "TO2 cut off, nothing on origin -> failure with timeout + save line" '[[ $LOG == *"ended without a PR (failure 1"*"timed out at the 60 min run limit; save: saved:"* ]]'
tmo_run 5 61; date +%s >"$T/tip"; r; sql "update timeouts set n=3"; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"
sql "update routes set started=started-3660"; rm -rf "$T/proc/45"; : >"$T/log"; r
chk "TO3 4th timeout on a card -> normal failure count" '[[ $LOG == *"ended without a PR (failure"* ]]'
tmo_run 5 61; date +%s >"$T/tip"; ROUTE_SAVE_CMD=$T/bin/save touch "$T/save-fails"; r
chk "TO4 save fails -> note says failed, route still ends" '[[ $LOG == *"save: NOT SAVED"* ]] && [ -z "$(rows)" ]'
rm -f "$T/save-fails"
tmo_run 5 10; r
chk "TO5 short run (10 min), no rc -> no save, plain failure" '[[ $LOG != *"save claude2"* && $LOG != *"timed out"* && $LOG == *"ended without a PR (failure 1"* ]]'
