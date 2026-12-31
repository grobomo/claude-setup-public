#!/bin/bash
# shellcheck disable=SC2034  # vars are read in eval'd check strings
# Tests for tools/report-ask-answers (#123). Fixed comments,
# no network. Run from the repo root.
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; fail=0
check() {
  if eval "$2"; then pass=$((pass+1)); echo "PASS  $1"
  else fail=$((fail+1)); echo "FAIL  $1"; echo "      out: $RA"; fi
}
I=https://api.github.com/repos/o/r/issues
q() {  # issue, time, options[, +1 count]
  printf '{"issue_url":"%s/%s","created_at":"%s","body":' \
    "$I" "$1" "$2"
  printf '"[claude] Q?\\n<!-- ask: %s -->",' "$3"
  printf '"reactions":{"+1":%s}}' "${4:-0}"
}
a() {  # issue, time, body
  printf '{"issue_url":"%s/%s","created_at":"%s","body":"%s"}' \
    "$I" "$1" "$2" "$3"
}
{
  echo "["
  q 1 2026-12-01T10:00:00Z 'Works|Broken'; echo ","
  a 1 2026-12-01T11:00:00Z 'Works'; echo ","
  q 2 2026-12-01T10:00:00Z 'yes|no'; echo ","
  a 2 2026-12-01T13:00:00Z 'Q1/2: no'; echo ","
  q 3 2026-12-01T10:00:00Z 'Works|Broken'; echo ","
  a 3 2026-12-01T10:30:00Z 'Works very nicely, but one thing'; echo ","
  q 4 2026-12-01T10:00:00Z 'go ahead|wait'; echo ","
  a 4 2026-12-01T12:00:00Z 'Why do you ask this every time'; echo ","
  q 5 2026-12-01T10:00:00Z 'go ahead|wait' 1; echo ","
  q 6 2026-12-01T10:00:00Z 'go ahead|wait'; echo ","
  q 7 2026-11-01T10:00:00Z 'old|question'; echo ","
  q 9 2026-12-01T10:00:00Z 'go ahead|wait'; echo ","
  a 9 2026-12-01T10:10:00Z '[claude] Status update'; echo ","
  a 9 2026-12-01T12:00:00Z 'Something else entirely'; echo ","
  a 8 2026-12-01T10:00:00Z 'no marker <!-- ask: x|y -->'
  echo "]"
} > "$T/c.json"
R=tools/report-ask-answers
RA=$(python3 -c 'import json,sys;json.load(open(sys.argv[1]))' "$T/c.json" 2>&1)
check "R0 fixture is valid JSON" '[ -z "$RA" ]'
RA=$($R --file "$T/c.json" --days 0)
check "R1 counts every question (user marker ignored)" \
  '[[ "$RA" == *"Questions (all time): 8"* ]]'
check "R2 exact first option" '[[ "$RA" == *"my 1st pick: 1 "* ]]'
check "R3 other option, Qn/m prefix stripped" \
  '[[ "$RA" == *"other option: 1 "* ]]'
check "R4 typed but starts like an option" \
  '[[ "$RA" == *"typed, like option: 1 "* ]]'
check "R5 typed, had buttons (#4)" \
  '[[ "$RA" == *"typed, had buttons: 1 "* ]]'
check "R5b typed, no buttons (#9: Claude between)" \
  '[[ "$RA" == *"typed, no buttons: 1 "* ]]'
check "R6 +1 with no text = thumbs-up" \
  '[[ "$RA" == *"thumbs-up (1st): 1 "* ]]'
check "R7 no answer, no +1 = open (2 incl. old)" \
  '[[ "$RA" == *"no answer yet: 2 "* ]]'
check "R8 median answer time (1, 3, 0.5, 2, 2 h)" \
  '[[ "$RA" == *"Median answer: 2.0 h"* ]]'
check "R9 typed answers listed with issue number" \
  '[[ "$RA" == *"- #4 Why do you ask"* ]]'
check "R10 fits 38 columns" '[ -z "$(awk "length>38" <<<"$RA")" ]'
RA=$(echo '[]' > "$T/e.json"; $R --file "$T/e.json" --days 7)
check "R11 --days: empty window says 0" \
  '[[ "$RA" == "Questions (last 7 days): 0" ]]'
RA=$($R --file "$T/c.json" --days 100000 | head -1)
check "R12 --days includes questions in the window" \
  '[[ "$RA" == *": 8" ]]'
RA=$($R --file "$T/c.json" --days 1 | head -1)
check "R14 --days leaves out older questions" \
  '[[ "$RA" == *": 0" ]]'
RA=$($R --bogus 2>&1; echo "rc=$?")
check "R13 unknown argument fails" '[[ "$RA" == *"rc=2" ]]'
RA=$(python3 -c '
import importlib.machinery as m
c=m.SourceFileLoader("r","tools/report-ask-answers").load_module().classify
o=["yes","no"]
print(*c(o,"[user1] yes"),*c(o,"[user2] Q1/2: no"))' 2>&1)
check "R15 author tag (#190) stripped" \
  "[ \"\$RA\" = \"first 0 other 1\" ]"
# --- #415: classes, repeats, summary, propose (stubbed board) ---
{
  echo "["
  for n in 21 22 23; do
    q $n 2026-12-02T10:00:00Z 'go|stop'; echo ","
    a $n 2026-12-02T10:05:00Z 'Why again? can you explain'; echo ","
  done
  q 24 2026-12-02T12:00:00Z 'go|stop'; echo ","
  a 24 2026-12-02T12:01:00Z 'stop'; echo ","
  q 25 2026-12-02T10:00:00Z 'solo|x'; echo ","
  a 25 2026-12-02T10:01:00Z '[claude] How to test #25:\n  rn status\n  ls -l\n```\ngsu run\ncurl x\n```'
  echo "]"
} > "$T/n.json"
RA=$($R --file "$T/n.json" --days 0 --summary)
check "N1 summary is 6 lines" '[ "$(wc -l <<<"$RA")" = 6 ]'
check "N2 repeats: same marker on 4 different issues = 0 (#594)" \
  '[[ "$RA" == *"repeats: 0"* ]]'
{
  echo "["
  q 31 2026-12-02T10:00:00Z 'fine|bad'; echo ","
  q 32 2026-12-02T10:00:00Z 'fine|bad'; echo ","
  q 33 2026-12-02T10:00:00Z 'fine|bad'; echo ","
  a 33 2026-12-02T11:00:00Z 'fine'; echo ","
  q 33 2026-12-02T20:00:00Z 'fine|bad'; echo ","
  q 34 2026-12-02T10:00:00Z 'fine|bad'; echo ","
  a 34 2026-12-02T11:00:00Z 'fine'; echo ","
  q 34 2026-12-04T10:00:00Z 'fine|bad'
  echo "]"
} > "$T/r.json"
RB=$($R --file "$T/r.json" --days 0 --summary)
check "N2b same issue within 24h = 1 repeat; other issue / >24h = 0" \
  '[[ "$RB" == *"Asks: 6; repeats: 1"* ]]'
check "N3 typed with buttons 3, other button 1" \
  '[[ "$RA" == *"other 1"* && "$RA" == *"typed+btn 3"* ]]'
check "N4 why/can you counted" '[[ "$RA" == *"why/can you: 3"* ]]'
check "N5 commands: rn, ls and curl, not gsu (#440)" \
  '[[ "$RA" == *"non-gsu cmds: 3"* ]]'
check "N6 summary fits 38 columns" \
  '[ -z "$(awk "length>38" <<<"$RA")" ]'
# --- #981: carried asks (QA notes re-post the marker) ---
{
  echo "["
  q 41 2026-12-02T10:00:00Z 'fine|bad'; echo ","
  for d in 03 04 05; do
    q 41 2026-12-${d}T10:00:00Z 'fine|bad'; echo ","
  done
  q 42 2026-12-02T10:00:00Z 'fine|bad'; echo ","
  a 42 2026-12-02T11:00:00Z 'fine'; echo ","
  q 42 2026-12-04T10:00:00Z 'fine|bad'
  echo "]"
} > "$T/k.json"
RK=$($R --file "$T/k.json" --days 0 --summary)
check "K1 chain of 4 = 1 ask + 3 carried; user reply splits"   '[[ "$RK" == *"Asks: 3; repeats: 0; carried: 3"* ]]'
check "K2 two chains: #41 open, #42 one answered, one open"   '[[ "$RK" == *"no answer 2"* && "$RK" == *"button 1,"* ]]'
RK=$($R --file "$T/k.json" --days 0)
check "K3 report: 3 questions, 2 open"   '[[ "$RK" == *"(all time): 3"* && "$RK" == *"no answer yet: 2 "* ]]'
{
  echo "["
  for d in 02 03 04; do
    q 51 2026-12-${d}T10:00:00Z 'fine|bad'; echo ","
  done
  a 51 2026-12-05T10:00:00Z 'fine'
  echo "]"
} > "$T/k2.json"
RK=$($R --file "$T/k2.json" --days 0 --summary)
check "K4 chain then user ok: 1 ask, answered first"   '[[ "$RK" == *"Asks: 1; repeats: 0; carried: 2"* && "$RK" == *"button 1,"* ]]'
mkdir "$T/bin"
cat > "$T/bin/board" <<'EOS'
#!/bin/bash
echo "$@" >> "$BLOG"
# #422: like tools/board, an unknown status is an error (exit 2)
if [ "$1" = list ]; then
  shift
  for s in "$@"; do
    case $s in
      Now|Queued|"Waiting on user"|Verify|Parked|Done) ;;
      *) echo "unknown status '$s'" >&2; exit 2 ;;
    esac
  done
  [ -n "$BFAIL" ] && exit 1
  cat "$BLIST" 2>/dev/null
fi
# #3100: a 30-line traceback whose last line is the cause
if [ "$1" = add ] && [ -n "$BADD_TB" ]; then
  echo 'Traceback (most recent call last):' >&2
  for i in $(seq 28); do echo "  File \"/x/board\", line $i" >&2; done
  echo 'RuntimeError: add cause 3100' >&2; exit 1
fi
exit 0
EOS
chmod +x "$T/bin/board"
export BLOG="$T/log" BLIST="$T/list" BOARD_CMD="$T/bin/board"
RA=$($R --file "$T/n.json" --days 0 --propose)
check "N7 propose: one card for 'typed with buttons'" \
  '[ "$(grep -c "^add Queued" "$T/log")" = 1 ] &&
   grep -q "typed with buttons" "$T/log"'
check "N8 card body has an example" 'grep -q "#21 go|stop" "$T/log"'
rm "$T/log"; echo "#9 [Queued] Ask rule: 'typed with buttons' repeats, change ask_rules.py" > "$T/list"
RA=$($R --file "$T/n.json" --days 0 --propose)
check "N9 open card with same title: no duplicate" \
  '! grep -q "^add " "$T/log"'
rm "$T/log"
echo "#9 [Waiting on user] Ask rule: 'typed with buttons' repeats, change ask_rules.py" > "$T/list"
RA=$($R --file "$T/n.json" --days 0 --propose)
check "N9b same title in Waiting on user: no add" \
  '! grep -q "^add " "$T/log"'
rm "$T/log" "$T/list"
RA=$(BFAIL=1 $R --file "$T/n.json" --days 0 --propose 2>&1)
check "N9c board list fails: no add, error shown" \
  '! grep -q "^add " "$T/log" && [[ "$RA" == *"list failed"* ]]'
rm "$T/log"
RA=$(BADD_TB=1 $R --file "$T/n.json" --days 0 --propose 2>&1)
check "N9d board add traceback: cause shown" \
  '[[ "$RA" == *"add failed"*"RuntimeError: add cause 3100"* ]]'
rm -f "$T/log"
RA=$($R --file "$T/c.json" --days 0 --propose)
check "N10 below 3: nothing queued" '! grep -q "^add " "$T/log" 2>/dev/null'
# --- #1059: router / L2 / L4 notices are not the user's answer --- (opts ok|no: ok|problem is a test prompt, #3276)
{
  echo "["
  q 61 2026-12-02T10:00:00Z 'ok|no'; echo ","
  a 61 2026-12-02T10:05:00Z '[router] Merged #5'; echo ","
  q 62 2026-12-02T10:00:00Z 'ok|no'; echo ","
  a 62 2026-12-02T10:05:00Z '[L4 foo] note'; echo ","
  a 62 2026-12-02T10:06:00Z '[L2 x] note'; echo ","
  q 63 2026-12-02T10:00:00Z 'ok|no'; echo ","
  a 63 2026-12-02T10:05:00Z '[router] Merged #5'; echo ","
  a 63 2026-12-02T10:09:00Z 'ok'; echo ","
  q 64 2026-12-02T10:00:00Z 'ok|no'; echo ","
  a 64 2026-12-02T10:05:00Z '[L4 claude] hi'; echo ","
  a 64 2026-12-02T10:06:00Z '[note] user text'
  echo "]"
} > "$T/t.json"
RT=$($R --file "$T/t.json" --days 0)
check "T1 bot notices only = no answer (61, 62)" \
  '[[ "$RT" == *"no answer yet: 2 "* ]]'
check "T2 plain user comment after a notice still answers (63, 64)" \
  '[[ "$RT" == *"my 1st pick: 1 "* && "$RT" == *"typed, no buttons: 1 "* ]]'
check "T3 notice text never listed as typed" '[[ "$RT" != *"[router]"* && "$RT" != *"[L4 foo]"* ]]'
# --- #3267 (replaces #3259): test prompts counted apart ---
{
  echo "["
  q 71 2026-12-02T10:00:00Z 'ok|problem'; echo ","
  q 72 2026-12-02T10:00:00Z 'go|stop'; echo ","
  q 73 2026-12-02T10:00:00Z 'ok|problem'; echo ","
  a 73 2026-12-02T10:05:00Z 'ok'; echo ","
  q 74 2026-12-02T10:00:00Z 'ok|problem' 1
  echo "]"
} > "$T/p.json"
RA=$($R --file "$T/p.json" --days 0 --summary)
check "P1 test prompts 3, answered 2" \
  '[[ "$RA" == *"test prompts 3, answered 2"* ]]'
check "P2 real ask counted, tests not: Asks 1, no answer 1" \
  '[[ "$RA" == "Asks: 1;"* && "$RA" == *"no answer 1;"* ]]'
check "P3 summary fits 38 columns" \
  '! awk "length>38" <<<"$RA" | grep -q .'
{
  echo "["
  for n in 81 82 83; do q $n 2026-12-02T10:00:00Z 'ok|problem'; echo ","; done
  q 84 2026-12-02T10:00:00Z 'ok|problem'
  echo "]"
} > "$T/p2.json"
PP=$(python3 -I - "$R" "$T/p2.json" <<'PY'
import sys, importlib.machinery as m, importlib.util as u
l = m.SourceFileLoader("raa", sys.argv[1].split()[-1])
mod = u.module_from_spec(u.spec_from_loader("raa", l)); l.exec_module(mod)
import json
asks, _ = mod.analyse(json.load(open(sys.argv[2])), 0)
print(len(asks), sorted(mod.proposals(asks)))
PY
)
check "P4 unanswered test prompts: no proposal" '[ "$PP" = "4 []" ]'
# --- #3276 (card LV): full report counts test prompts apart ---
{
  echo "["
  q 91 2026-12-02T10:00:00Z 'ok|problem'; echo ","
  q 92 2026-12-02T10:00:00Z 'go|stop'
  echo "]"
} > "$T/lv.json"
RA=$($R --file "$T/lv.json" --days 0)
check "LV1 report: real ask 1, open 1" \
  '[[ "$RA" == *"(all time): 1"* && "$RA" == *"no answer yet: 1 "* ]]'
check "LV2 report: Test prompts: 1, answered 0" \
  '[[ "$RA" == *"Test prompts: 1, answered 0"* ]]'
check "LV3 report fits 38 columns" \
  '! awk "length>38" <<<"$RA" | grep -q .'
{
  echo "["
  q 93 2026-12-02T10:00:00Z 'ok|problem' 1
  echo "]"
} > "$T/lv2.json"
RA=$($R --file "$T/lv2.json" --days 0)
check "LV4 +1 test prompt: answered 1, Questions 0" \
  '[[ "$RA" == *"Test prompts: 1, answered 1"* && "$RA" == *"(all time): 0"* ]]'
# #2399: n on the median, top senders and issues, open by age.
ago() { date -u -d "$1 hours ago" +%Y-%m-%dT%H:%M:%SZ; }
r() {  # issue, time, options: a question from [router]
  printf '{"issue_url":"%s/%s","created_at":"%s",' "$I" "$1" "$2"
  printf '"body":"[router] Q?\\n<!-- ask: %s -->"}' "$3"
}
{
  echo "["
  r 20 "$(ago 1)" 'a|b'; echo ","
  r 20 "$(ago 2)" 'c|d'; echo ","
  q 20 "$(ago 10)" 'e|f'; echo ","
  q 21 "$(ago 50)" 'g|h'; echo ","
  q 22 "$(ago 60)" 'i|j'; echo ","
  a 22 "$(ago 58)" 'i'
  echo "]"
} > "$T/s.json"
RA=$($R --file "$T/s.json" --days 0)
check "S1 median shows n" '[[ "$RA" == *"Median answer: 2.0 h (n=1)"* ]]'
check "S2 top sender first, by count" \
  '[[ "$RA" == *$'"'"'Top senders:\n- [claude] 3\n- [router] 2'"'"'* ]]'
check "S3 top issues, busiest first" \
  '[[ "$RA" == *$'"'"'Top issues:\n- #20 3\n- #21 1\n- #22 1'"'"'* ]]'
check "S4 open split by age" \
  '[[ "$RA" == *"Open age: <4h 2, 4-24h 1, >24h 1"* ]]'
check "S5 fits 38 columns" '! awk "length>38" <<<"$RA" | grep -q .'
# --- #2662: split "no answer yet" by card state ---
{
  echo "["
  q 61 2026-12-02T10:00:00Z 'go|wait'; echo ","
  q 62 2026-12-02T10:00:00Z 'go|wait'; echo ","
  q 63 2026-12-02T10:00:00Z 'go|wait'; echo ","
  q 64 2026-12-02T10:00:00Z 'go|wait'; echo ","
  q 65 2026-12-02T10:00:00Z 'go|wait'; echo ","
  a 65 2026-12-02T11:00:00Z 'go'
  echo "]"
} > "$T/s.json"
printf '#61 [Waiting on user] a\n#62 [Queued] b\n#64 [Done] d\n' > "$T/s.txt"
RS=$($R --file "$T/s.json" --days 0 --cards "$T/s.txt")
check "C1 no answer yet total 4 (old open count)" \
  '[[ "$RS" == *"no answer yet: 4 "* ]]'
check "C2 waiting on user 1" '[[ "$RS" == *"waiting on user: 1"* ]]'
check "C3 card still open 1" '[[ "$RS" == *"card still open: 1"* ]]'
check "C4 closed 2 (Done #64, absent #63)" \
  '[[ "$RS" == *"card closed: 2"* ]]'
check "C5 split fits 38 columns" '! awk "length>38" <<<"$RS" | grep -q .'
RS=$($R --file "$T/s.json" --days 0)
check "C6 no card list: no split rows" '[[ "$RS" != *"card closed"* ]]'
echo "---"; echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
