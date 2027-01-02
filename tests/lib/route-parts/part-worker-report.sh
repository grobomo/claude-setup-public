# shellcheck shell=bash
# #4519: a run ends with a report (structured_output in CARD.out).
# Sourced by test_route_cards_to_workers.sh (same shell and variables).
# shellcheck disable=SC2016,SC2034,SC2154
# wr_run N JSON: card N ended; CARD.out holds JSON ("" = no file)
wr_run() { reset; cards "$(card "$1" Queued 3 "$W")"; r
  cards "$(card "$1" Now 3 "$W")"; rm -rf "$T/proc/4$1"
  mkdir -p "$T/out"; [ -z "$2" ] || printf '%s' "$2" >"$T/out/$1.out"; : >"$T/log"; }
wr_run 5 '{"result":"","structured_output":{"status":"done","summary":"s"}}'
echo '[{"url":"u/9","state":"OPEN"}]' >"$T/prs/5"; r
chk "WR1 done + PR -> review, no missing line" '[[ $OUT == *"PR u/9 -> review"* && $OUT != *"report missing:"* && $OUT == *"worker reports missing: 0"* ]]'
wr_run 5 '{"result":"","structured_output":{"status":"done","summary":"s"}}'; r
chk "WR2 done, no PR -> refused, run again with the reason" '[[ $LOG == *"its report said done but no open or merged PR"* && $LOG == *"move 5 Queued"* && $OUT != *"report missing:"* ]]'
wr_run 5 '{"result":"","structured_output":{"status":"blocked","summary":"need X","questions":["which Y?"]}}'; r
chk "WR3 blocked -> one flag with summary and question" '[[ $OUT == *"FLAG for the manager (flag)"* && $OUT != *"report missing:"* ]] && grep -rq "which Y" "$T/state"'
wr_run 5 '{"result":"","structured_output":{"status":"continue","summary":"half"}}'; r
chk "WR4 continue -> restart as now, no flag, no missing line" '[[ $LOG == *"ended without a PR (failure 1"* && $OUT != *"report missing:"* && $OUT != *"FLAG for"* ]]'
wr_run 5 '{"result":"hi","structured_output":{"status":"bogus"}}'; r
chk "WR5 bad report -> missing line, old inference" '[[ $OUT == *"report missing: 5 claude2 rc"* && $OUT == *"worker reports missing: 1"* && $LOG == *"ended without a PR"* ]]'
wr_run 5 ''; r
chk "WR6 no report -> missing line, old inference" '[[ $OUT == *"report missing: 5 claude2 rc"* && $OUT == *"worker reports missing: 1"* ]]'
for qv in 5 true '"x"' '{"a":1}'; do
wr_run 5 '{"result":"","structured_output":{"status":"blocked","summary":"s","questions":'"$qv"'}}'; r
chk "WR7 questions $qv (not a list) -> missing line, no crash" '[[ $OUT == *"report missing: 5 claude2 rc"* && $OUT != *"Traceback"* && $OUT != *"TypeError"* ]]'
done
