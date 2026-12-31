# shellcheck shell=bash
# #3852: a worker run ends seconds after it opened its PR; the tick's PR
# snapshot predates it and the first fresh lookup does not list it yet.
# Sourced by test_route_cards_to_workers.sh (same shell and variables).
# shellcheck disable=SC2016,SC2034,SC2154
# #4519: ROUTE_TEST_ONLY=wreport runs the worker-report cases instead
if want wreport; then
  # shellcheck source=/dev/null
  . "$(dirname "$0")/lib/route-parts/part-worker-report.sh"; return 0
fi
# race_run N LATE: run on card N ended; the first LATE fresh asks see no PR
race_run() { reset; rm -f "$T/asks" "$T/prs-late-$1"; cards "$(card "$1" Queued 3 "$W")"; r
  cards "$(card "$1" Now 3 "$W")"; rm -rf "$T/proc/4$1"
  touch "$T/prs-stale-$1"; echo "$2" >"$T/prs-late-$1"; : >"$T/log"; }
race_run 5 3; echo '[{"url":"u/9","state":"OPEN"}]' >"$T/prs/5"; r
chk "ER1 PR listed only on the 3rd fresh ask -> review, no note, no unlabel" '[[ $OUT == *"PR u/9 -> review"* && $LOG != *"ended without a PR"* && $LOG != *unlabel* ]] && [ "$(rows)" = "5:claude2:review" ]'
race_run 5 0; r
chk "ER2 no PR at all -> note names the fresh lookup result" '[[ $LOG == *"ended without a PR (failure 1"*"fresh PR lookup 3x: none"* && $LOG == *"move 5 Queued"* && $LOG != *unlabel* ]]'
race_run 5 9; echo '[{"url":"u/9","state":"OPEN"}]' >"$T/prs/5"; r
chk "ER3 lookup asked at most 1+3 times, then gives up" '[ "$(wc -l <"$T/asks")" = 4 ] && [[ $LOG == *"ended without a PR"* ]]'
race_run 5 0; touch "$T/prsfail-5"; r
chk "ER4 lookup error -> card skipped, no failure counted" '[[ $LOG != *"ended without a PR"* && $LOG != *unlabel* ]] && [ "$(rows)" = "5:claude2:running" ]'
rm -f "$T/prs-stale-5" "$T/prs-late-5" "$T/prs/5" "$T/prsfail-5"
