#!/bin/bash
# shellcheck disable=SC2034  # old warnings in this file; only touched for SESSION_HEADLESS (#1833)
# #1833: the hook skips under a claude -p ancestor (a worker runs these tests); force "not headless".
export SESSION_HEADLESS=0
# Tests watch-gsu-runs.py with a fake log root and a fake secretary.
# shellcheck disable=SC2016,SC2034  # checks are eval strings
W=$(cd "$(dirname "$0")/.." && pwd)/watch-gsu-runs.py
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
printf '#!/bin/sh\ncase $1 in gsu-*) echo "$*" >> "$Q.g"; exit 0;; esac\n[ "$2" = --as ] && shift 2\nprintf "%%s|%%s\\n" "$2" "$3" >> "$Q"\necho "gsu-fail queued: item 1"\n' > "$T/sec"
chmod +x "$T/sec"
export GSU_PROC=no-such-gsu-proc-$$ GSU_LOGROOT=$T/log SECRETARY=$T/sec STATE_DIR=$T/st Q=$T/q REPO=o/board
mk() {  # mk RUN LOGTEXT [done]
  mkdir -p "$T/log/$1"; printf '%b' "$2" > "$T/log/$1/run.log"
  echo "# Sudo plan: #8 round 3" > "$T/log/$1/plan.md"
  [ -n "${3:-}" ] && touch "$T/log/$1/audit.md"; return 0
}
run() { out=$(python3 -I "$W" 2>&1); }

mk 20261209-100000 '== step 1 (gsu-run): true\n== step 1 exit 0\n' done-marker
run; check "W1 ok run: one note on the plan's issue (#231)" '[ "$(wc -l < "$T/q")" = 1 ] && grep -q "^o/board#8|gsu run 2026-12-09 10:00 finished .*every step passed" "$T/q"'
check "W1b finished ok run marked seen" 'grep -q 20261209-100000 "$T/st/gsu-watch-seen"'
run; check "W1c next pass: no second note" '[ "$(wc -l < "$T/q")" = 1 ]'
: > "$T/q"

mk 20261209-110000 '== step 1 (gsu-check): test -e x\n== step 1 exit 1\n== step 2 skipped (check was fail): y\n' done-marker
run; check "W2 failed gsu-check is a gate: no fail item, note says skipped" '! grep -q gsu-fail "$T/q" && grep -q "^o/board#8|.*a check failed, 1 step(s) skipped" "$T/q"'
: > "$T/q"
# #3815: a failing gsu-ask-check (needs-input gate) is a gate too
mk 20261209-110500 '== step 1 (gsu-ask-check): sh x\n| Script done [COMMAND_EXIT_CODE="1"]\n== step 1 exit 1\n== step 2 skipped (check was fail): y\n' done-marker
run; check "W2b failed gsu-ask-check is a gate: no fail item" '! grep -q gsu-fail "$T/q"'
: > "$T/q"

mk 20261209-120000 '== step 1 (gsu-run): true\n== step 1 exit 0\n== step 2 (gsu-run): nosuch\nsh: nosuch: not found\n== step 2 exit 127\n'
run; check "W3 run step exit 127: one item" '[ "$(wc -l < "$T/q")" = 1 ] && grep -q "gsu-fail|gsu run 20261209-120000 failed: step 2 exit 127" "$T/q"'
run; check "W4 same run again: no second item" '[ "$(wc -l < "$T/q")" = 1 ]'

mk 20261209-130000 '== step 1 (gsu-run): true\n== step 1 exit 0\n== STOPPED by Claude before step 2\n'
run; check "W5 STOPPED run: queued" 'grep -q "20261209-130000 failed: STOPPED" "$T/q"'

mk 20261209-140000 '== step 1 (gsu-run): true\n'
run; check "W6 still running, no failure: not marked seen" '! grep -q 20261209-140000 "$T/st/gsu-watch-seen"'
printf '== step 1 exit 2\n' >> "$T/log/20261209-140000/run.log"
run; check "W6b fails later: queued on the next pass" 'grep -q "20261209-140000 failed: step 1 exit 2" "$T/q"'

printf '#!/bin/sh\nexit 1\n' > "$T/sec"
mk 20261209-150000 '== step 1 (gsu-run): x\n== step 1 exit 1\n'
run; rc=$?
check "W7 queue fails: exit 1, run not marked seen" '[ $rc -eq 1 ] && ! grep -q 20261209-150000 "$T/st/gsu-watch-seen"'

# #231: a run killed mid-step writes no step result.
printf '#!/bin/sh\ncase $1 in gsu-*) echo "$*" >> "$Q.g"; exit 0;; esac\n[ "$2" = --as ] && shift 2\nprintf "%%s|%%s\\n" "$2" "$3" >> "$Q"\necho "gsu-fail queued: item 1"\n' > "$T/sec"
: > "$T/q"
mk 20261209-160000 '== step 1 (gsu-ask): login\nScript done on 2026-12-09 16:01:00-06:00 [COMMAND_EXIT_CODE="1"]\n'
run; check "W8 ask killed (Script done 1, no step exit): queued" 'grep -q "20261209-160000 failed: run ended during step 1 (exit 1" "$T/q"'
mk 20261209-170000 '== step 1 (gsu-ask): login\nScript done on x [COMMAND_EXIT_CODE="1"]\n== step 1 exit 1\n' done-marker
run; check "W9 ask failed normally: named by its step exit" 'grep -q "20261209-170000 failed: step 1 exit 1$" "$T/q"'
mk 20261209-180000 '== step 1 (gsu-ask): login\nScript done on x [COMMAND_EXIT_CODE="0"]\n== step 1 exit 0\n' done-marker
run; check "W10 ask ok: nothing queued" '! grep -q 20261209-180000 "$T/q"'
mk 20261209-190000 '== step 1 (gsu-run): sleep 5\n'
run; check "W11 fresh unfinished run: not queued" '! grep -q 20261209-190000 "$T/q"'
touch -d '-31 minutes' "$T/log/20261209-190000/run.log"
run; check "W12 no audit, log quiet 31 min: queued" 'grep -q "20261209-190000 failed: no result: no audit and the log unchanged for 31 min" "$T/q"'
# 5 min quiet is not stale while a gsu process runs (#231).
mk 20261209-195000 '== step 1 (gsu-ask): login\n'
touch -d '-6 minutes' "$T/log/20261209-195000/run.log"
sleep 41.25 & sp=$!
GSU_PROC='sleep 41.25' run; check "W14 quiet 6 min, gsu running: not queued" '! grep -q 20261209-195000 "$T/q"'
kill $sp
run; check "W15 quiet 6 min, gsu gone: queued" 'grep -q "20261209-195000 failed: no result" "$T/q"'
# A stacked plan.md starts with a blank line and "=== ..." (#231).
printf '#!/bin/sh\ncase $1 in gsu-*) echo "$*" >> "$Q.g"; exit 0;; esac\nprintf "%%s\\n" "$4" >> "$Q.body"\n' > "$T/sec"
mk 20261209-200000 '== step 1 (gsu-run): x\n== step 1 exit 1\n' done-marker
printf '\n=== stacked plan: a.md ===\n# Sudo plan: login (#107)\n$ gsu-run x\n=== stacked plan: b.md ===\n# Sudo plan: hooks (#231, #107)\n' > "$T/log/20261209-200000/plan.md"
run; check "W13 stacked plan: titles and all issues" 'grep -q "^Plan: Sudo plan: login (#107) | Sudo plan: hooks (#231, #107)" "$Q.body" && grep -q "^Issue: #107 #231$" "$Q.body"'

# Installer (#97, #2570): writes no units, removes the old pair (NO_SYSTEMCTL=1).
I=$(cd "$(dirname "$0")/.." && pwd)/install-watch-gsu-runs.sh
U=$T/units; N=claude-watch-gsu-runs
mkdir -p "$U"; echo x > "$U/$N.service"; echo x > "$U/$N.timer"
out=$(UNIT_DIR=$U NO_SYSTEMCTL=1 sh "$I" 2>&1)
check "I1 installer removes the old service + timer" '[ ! -e "$U/$N.service" ] && [ ! -e "$U/$N.timer" ]'
check "I2 installer writes nothing" '[ -z "$(ls -A "$U")" ]'
out=$(UNIT_DIR=$U NO_SYSTEMCTL=1 sh "$I" undo 2>&1)
check "I5 undo still works, no error" '[ -z "$(ls -A "$U")" ]'

# #231: a failed note is retried, and only for the issue it missed
printf '#!/bin/sh\ncase $1 in gsu-*) echo "$*" >> "$Q.g"; exit 0;; esac\n[ "$2" = --as ] && shift 2\n[ "$2" = "o/board#9" ] && [ ! -e "$T/ok9" ] && exit 1\nprintf "%%s|%%s\\n" "$2" "$3" >> "$Q"\n' > "$T/sec"
: > "$T/q"; mk 20261209-210000 '== step 1 (gsu-run): true\n== step 1 exit 0\n' done-marker
printf '# Sudo plan: a (#8)\n# Sudo plan: b (#9)\n' > "$T/log/20261209-210000/plan.md"
export T; run; rc=$?
check "W20 one note fails: exit 1, run not seen, the other posted" '[ $rc -eq 1 ] && ! grep -qx 20261209-210000 "$T/st/gsu-watch-seen" && grep -q "^o/board#8|" "$T/q"'
touch "$T/ok9"; run
check "W21 retry posts only the missed issue" '[ "$(grep -c "^o/board#8|" "$T/q")" = 1 ] && [ "$(grep -c "^o/board#9|" "$T/q")" = 1 ] && grep -qx 20261209-210000 "$T/st/gsu-watch-seen"'
printf '#!/bin/sh\ncase $1 in gsu-*) echo "$*" >> "$Q.g"; exit 0;; esac\n[ "$2" = --as ] && shift 2\nprintf "%%s|%%s\\n" "$2" "$3" >> "$Q"\necho "gsu-fail queued: item 1"\n' > "$T/sec"

# #138: the fake secretary hid that the real one refused
# the kind (#80 whitelist). Run the real one with it.
R=$(cd "$(dirname "$W")/../../.." && pwd)/tools/secretary
K=$(grep -o '"add-local", "[a-z-]*"' "$W" | cut -d'"' -f4)
for K in $K; do  # one or more kinds (#2023: gsu-fail and alert)
  out=$(SECRETARY_DB=$T/s.db BOARD_CMD='' python3 -I "$R" add-local "$K" t b 2>&1)
  check "C1 real secretary takes kind $K" '[[ "$out" == *"queued: item"* ]]'
done

# #430: pending steps are reported to the secretary
printf '#!/bin/sh\ncase $1 in gsu-*) echo "$*" >> "$Q.g";; esac\n' > "$T/sec"
: > "$Q.g"; rm -rf "$T/log"; rm -f "$T/st/gsu-watch-seen"
mk 20261211-100000 '== step 1 (gsu-run): true\n'
run; check "P1 unfinished run: gsu-run with its issue" 'grep -qx "gsu-run 20261211-100000 #8" "$Q.g"'
mk 20261211-110000 '== step 1 (gsu-run): true\n== step 1 exit 0\n' done-marker
run; check "P2 finished ok: gsu-done ok" 'grep -qx "gsu-done 20261211-110000 ok --text every step passed #8" "$Q.g"'
mk 20261211-115000 '== step 1 (gsu-check): test -e x\n== step 1 exit 1\n== step 2 skipped (check was fail): y\n' done-marker
run; check "P2b check failed: gsu-done gets the stopped-at-a-check text (#2217)" 'grep -q "^gsu-done 20261211-115000 ok --text stopped at a check: .*#8" "$Q.g"'
mk 20261211-120000 '== step 1 (gsu-run): x\n== step 1 exit 3\n'
run; check "P3 failed: gsu-done failed" 'grep -qx "gsu-done 20261211-120000 failed #8" "$Q.g"'

# #541: a permanent refusal (open question) is final, not retried
printf '#!/bin/sh\ncase $1 in gsu-*) echo "$*" >> "$Q.g"; exit 0;; esac\necho "refused: would hide the open question" >&2\nexit 2\n' > "$T/sec"
rm -rf "$T/log"; rm -f "$T/st/gsu-watch-seen"; : > "$Q.g"
mk 20261215-100000 '== step 1 (gsu-run): true\n== step 1 exit 0\n' done-marker
out=$(python3 -I "$W" 2>&1); rc=$?
check "Q1 open-question refusal: rc 0, warning, seen, gsu-done sent" '[ $rc -eq 0 ] && [[ "$out" == *"note skipped: #8 has an open question"* ]] && grep -qx 20261215-100000#8 "$T/st/gsu-watch-seen" && grep -qx "gsu-done 20261215-100000 ok --text every step passed #8" "$Q.g"'
: > "$Q.g"; out=$(python3 -I "$W" 2>&1); rc=$?
check "Q2 second pass: quiet, no retry" '[ $rc -eq 0 ] && [ -z "$out" ] && [ ! -s "$Q.g" ]'
printf '#!/bin/sh\ncase $1 in gsu-*) exit 0;; esac\necho "refused: would hide the open question" >&2\nexit 1\n' > "$T/sec"
mk 20261215-110000 '== step 1 (gsu-run): true\n== step 1 exit 0\n' done-marker
out=$(python3 -I "$W" 2>&1); rc=$?
check "Q3 same text but exit 1: still a failure, rc 1, not seen" '[ $rc -eq 1 ] && ! grep -q 20261215-110000 "$T/st/gsu-watch-seen"'
printf '#!/bin/sh\ncase $1 in gsu-*) exit 0;; esac\necho "boom" >&2\nexit 2\n' > "$T/sec"
out=$(python3 -I "$W" 2>&1); rc=$?
check "Q4 exit 2 with other text: still a failure" '[ $rc -eq 1 ] && ! grep -q 20261215-110000 "$T/st/gsu-watch-seen"'

# #430: a hung secretary must not stall the watcher
printf '#!/bin/sh\nsleep 30\n' > "$T/sec"
: > "$Q.g"; rm -rf "$T/log"; rm -f "$T/st/gsu-watch-seen"
mk 20261212-100000 '== step 1 (gsu-run): true\n'
s0=$SECONDS; out=$(SEC_TIMEOUT=1 python3 -I "$W" 2>&1); rc=$?
check "T1 hung secretary: sec() times out, watcher returns fast" '[ $((SECONDS-s0)) -lt 10 ] && [ $rc -eq 0 ]'
mk 20261212-110000 '== step 1 (gsu-run): x\n== step 1 exit 3\n'
s0=$SECONDS; out=$(SEC_TIMEOUT=1 python3 -I "$W" 2>&1); rc=$?
check "T2 hung queue: exit 1, run not marked seen, no stall" '[ $((SECONDS-s0)) -lt 15 ] && [ $rc -eq 1 ] && ! grep -q 20261212-110000 "$T/st/gsu-watch-seen" && [[ "$out" == *"timed out"* ]]'

# --- #645: approval-queue after, once per run ---
printf '#!/bin/sh\necho "$*" >> "$Q.after"\n' > "$T/aq"; chmod +x "$T/aq"
export APPROVAL_QUEUE_CMD=$T/aq
printf '#!/bin/sh\ncase $1 in gsu-*) exit 0;; esac\nexit 0\n' > "$T/sec"
mk 20261215-100000 '== step 1 (gsu-check): x\n== step 1 exit 0\n' done-marker
echo "# Approval queue: 2 card(s) (#450)" > "$T/log/20261215-100000/plan.md"
run; check "W20 queue plan finished: after RUNID called once" '[ "$(cat "$Q.after")" = "after 20261215-100000" ]'
rm -f "$T/st/gsu-watch-seen"
run; check "W21 seen state lost: still only once (after-state file)" '[ "$(wc -l < "$Q.after")" = 1 ]'
mk 20261215-110000 '== step 1 (gsu-run): true\n== step 1 exit 0\n' done-marker
run; check "W22 other plan (not Approval queue): after not called" '[ "$(wc -l < "$Q.after")" = 1 ]'
mk 20261215-120000 '== step 1 (gsu-run): x\n== step 1 exit 3\n' done-marker
echo "# Approval queue: 1 card(s) (#451)" > "$T/log/20261215-120000/plan.md"
run; check "W23 queue plan FAILED run: after RUNID called once, run seen" 'grep -qx "after 20261215-120000" "$Q.after" && [ "$(grep -c 20261215-120000 "$Q.after")" = 1 ] && grep -qx 20261215-120000 "$T/st/gsu-watch-seen"'
run; check "W23b failed run seen again: no second after" '[ "$(grep -c 20261215-120000 "$Q.after")" = 1 ]'

# --- #703: "Covers: #N" cards: ok run moves them, others comment ---
printf '#!/bin/sh\ncase $1 in gsu-*) exit 0;; esac\nprintf "%%s\\n" "$@" >> "$Q.argv"; echo --END-- >> "$Q.argv"\nshift; n=; [ "$1" = --no-ask ] && { n=--no-ask; shift; }\n[ "$1" = --as ] && shift 2\n[ -n "$n" ] && printf "%%s|%%s|%%s\\n" "$n" "$1" "$2" >> "$Q.c" || printf "%%s|%%s|\\n" "$1" "$2" >> "$Q.c"\n' > "$T/sec"
printf '#!/bin/sh\necho "$*" >> "$Q.mv"\n' > "$T/bd"; chmod +x "$T/bd"
export BOARD_CMD=$T/bd
rm -rf "$T/log"; rm -f "$T/st/gsu-watch-seen" "$Q.c" "$Q.mv"; : > "$Q.c"; : > "$Q.mv"
mk 20261216-100000 '== step 1 (gsu-run): true\n== step 1 exit 0\n' done-marker
printf '# Sudo plan: hooks (#8)\nCovers: #41 #42, #8\n' > "$T/log/20261216-100000/plan.md"
run; check "V1 ok run: each covered card moved to Queued" 'grep -qx "move 41 Queued" "$Q.mv" && grep -qx "move 42 Queued" "$Q.mv" && grep -qx "move 8 Queued" "$Q.mv" && [ "$(wc -l < "$Q.mv")" = 3 ]'
check "V1b ok run: one note per card, title card not doubled" 'grep -q "^--no-ask|o/board#41|.*every step passed" "$Q.c" && grep -q "^--no-ask|o/board#42|" "$Q.c" && [ "$(grep -c "^o/board#8|\|^--no-ask|o/board#8|" "$Q.c")" = 1 ]'
: > "$Q.mv"; run
check "V1c next pass: no second move" '[ ! -s "$Q.mv" ]'

: > "$Q.c"; : > "$Q.mv"
mk 20261216-110000 '== step 1 (gsu-run): x\n== step 1 exit 3\n' done-marker
printf '# Sudo plan: hooks\nCovers: #41\n' > "$T/log/20261216-110000/plan.md"
run; check "V2 failed run: comment on the card, no move" '! grep -q . "$Q.mv" && grep -q "^--no-ask|o/board#41|.*FAILED: step 1 exit 3.*Still in Pending approval" "$Q.c"'

: > "$Q.c"; : > "$Q.mv"
mk 20261216-120000 '== step 1 (gsu-check): test -e x\n== step 1 exit 1\n== step 2 skipped (check was fail): y\n' done-marker
printf '# Sudo plan: hooks\nCovers: #41\n' > "$T/log/20261216-120000/plan.md"
run; check "V3 stopped at a check: comment, no move" '! grep -q . "$Q.mv" && grep -q "^--no-ask|o/board#41|.*stopped at a check" "$Q.c"'
: > "$Q.c"; : > "$Q.mv"
mk 20261216-130000 '== step 1 (gsu-run): true\n== step 1 exit 0\n' done-marker
printf '# Sudo plan: hooks\n' > "$T/log/20261216-130000/plan.md"
run; check "V4 no Covers line: no move, no comment" '! grep -q . "$Q.mv" && ! grep -q . "$Q.c"'

: > "$Q.c"; : > "$Q.mv"
printf '#!/bin/sh\ncase $1 in gsu-*) exit 0;; esac\necho "refused: would hide the open question" >&2\nexit 2\n' > "$T/sec"
mk 20261216-140000 '== step 1 (gsu-run): true\n== step 1 exit 0\n' done-marker
printf '# Sudo plan: hooks\nCovers: #41\n' > "$T/log/20261216-140000/plan.md"
out=$(python3 -I "$W" 2>&1); rc=$?
check "V5 open ask: never withdrawn, card still moves, rc 0" '[ $rc -eq 0 ] && grep -qx "move 41 Queued" "$Q.mv" && [[ "$out" == *"note skipped: #41"* ]]'

printf '#!/bin/sh\ncase $1 in gsu-*) exit 0;; esac\nexit 0\n' > "$T/sec"
printf '#!/bin/sh\nexit 1\n' > "$T/bd"; : > "$Q.mv"
mk 20261216-150000 '== step 1 (gsu-run): true\n== step 1 exit 0\n' done-marker
printf '# Sudo plan: hooks\nCovers: #41\n' > "$T/log/20261216-150000/plan.md"
out=$(python3 -I "$W" 2>&1); rc=$?
check "V6 move fails: rc 1, run not seen (retried)" '[ $rc -eq 1 ] && ! grep -qx 20261216-150000 "$T/st/gsu-watch-seen"'
unset BOARD_CMD

# #768: no board repo known -> the note fails (retried), never a bare #N
printf '#!/bin/sh\ncase $1 in gsu-*) exit 0;; esac\necho "$*" >> "$Q.n"\n' > "$T/sec"
rm -f "$Q.n"; mk 20261216-160000 '== step 1 (gsu-run): true\n== step 1 exit 0\n' done-marker
out=$(REPO='' BOARD_CONFIG=$T/none python3 -I "$W" 2>&1); rc=$?
check "N1 no board repo: no say, rc 1, not seen" '[ ! -e "$Q.n" ] && [ $rc -eq 1 ] && [[ $out == *"no board repo"* ]] && ! grep -qx 20261216-160000 "$T/st/gsu-watch-seen"'

# #1094: readers take the log dir from gsu-path: new name first, else old
G=$(dirname "$W")/gsu-path
SF=$(dirname "$W")/../continuous-work/show-session-facts.sh
mkroot() {  # mkroot NAME LOGDIR: a fake root tree with one finished run
  mkdir -p "$T/$1/var/log/$2/20261217-100000"
  printf '== step 1 (gsu-run): true\n== step 1 exit 0\n' > "$T/$1/var/log/$2/20261217-100000/run.log"
  echo "# Sudo plan: #8 p" > "$T/$1/var/log/$2/20261217-100000/plan.md"
  touch "$T/$1/var/log/$2/20261217-100000/audit.md"
}
mkroot oldonly claude-sudo-window; mkroot newonly claude-gsu-run
mkdir -p "$T/both/var/log/claude-sudo-window" "$T/both/var/log/claude-gsu-run" "$T/none"
gp() { out=$(GSU_PATH_PREFIX=$T/$1 sh "$G" "$2"); }
gp oldonly log; check "P1 old-only tree: old log dir" '[ "$out" = "$T/oldonly/var/log/claude-sudo-window" ]'
gp newonly log; check "P2 new-only tree: new log dir" '[ "$out" = "$T/newonly/var/log/claude-gsu-run" ]'
gp both log;    check "P3 both: new wins" '[ "$out" = "$T/both/var/log/claude-gsu-run" ]'
gp none log;    check "P4 neither: old name (no change before rename)" '[ "$out" = "$T/none/var/log/claude-sudo-window" ]'
gp newonly conf; check "P5 conf, neither: old name" '[ "$out" = "$T/newonly/etc/claude-sudo-window.conf" ]'
gp newonly bin; check "P6 bin kind works" '[ "$out" = "$T/newonly/usr/local/sbin/claude-sudo-window" ]'
out=$(sh "$G" bogus 2>&1); rc=$?; check "P7 unknown kind: exit 2" '[ $rc -eq 2 ]'
# --- #2010: the gate refuses any say without the service voice ---
cat > "$T/sec" <<'EOS'
#!/bin/sh
case $1 in gsu-*) exit 0;; esac
[ "$1" = say ] && { printf "%s\n" "$@" >> "$Q.voice.argv"; echo --END-- >> "$Q.voice.argv"; }
[ "$1" = say ] && [ "$2" = --as ] && [ "$3" = "L4 service" ] && { echo "$4" >> "$Q.voice"; exit 0; }
echo "refused by the evidence gate (#1607): states a result" >&2; exit 2
EOS
mk 20261221-100000 '== step 1 (gsu-run): x\n== step 1 exit 0\n' done-marker
echo "# Approval queue: 4 card(s) (#450)" > "$T/log/20261221-100000/plan.md"
run; check "W30 service voice posted (not skipped), after called, run seen" 'grep -qx "o/board#450" "$Q.voice" && grep -qx "after 20261221-100000" "$Q.after" && grep -qx 20261221-100000 "$T/st/gsu-watch-seen"'
# A gate refusal is permanent: count as posted, still reach after.
printf '#!/bin/sh\ncase $1 in gsu-*) exit 0;; esac\necho "refused by the evidence gate (#1607)" >&2; exit 2\n' > "$T/sec"
mk 20261221-110000 '== step 1 (gsu-run): x\n== step 1 exit 0\n' done-marker
echo "# Approval queue: 1 card(s) (#451)" > "$T/log/20261221-110000/plan.md"
run; check "W31 gate refusal is permanent: after called, run seen" 'grep -qx "after 20261221-110000" "$Q.after" && grep -qx 20261221-110000 "$T/st/gsu-watch-seen"'
# #2010: the fake drops --as, so it cannot see argv order. Replay every recorded
# say argv (close_covered here; post_ok from W30) through the REAL secretary.
check "C2 real secretary parses every say argv the watcher sends" 'python3 -I - "$R" "$Q.argv" "$Q.voice.argv" "$T/s2.db" <<'"'"'PY'"'"'
import os, subprocess, sys
R, db = sys.argv[1], sys.argv[4]
n = 0
for f in sys.argv[2:4]:
    if not os.path.exists(f): continue
    for rec in open(f).read().split("--END--\n"):
        argv = rec.rstrip("\n").split("\n") if rec.strip() else []
        if not argv: continue
        n += 1
        env = dict(os.environ, SECRETARY_DB=db, BOARD_CMD="")
        r = subprocess.run(["python3", "-I", R] + argv, capture_output=True, text=True, env=env, timeout=30)
        if "issue must be" in r.stderr + r.stdout or "--as must be" in r.stderr + r.stdout or "usage" in (r.stderr + r.stdout).lower():
            print("PARSE FAIL", argv, r.stdout, r.stderr); sys.exit(1)
sys.exit(0 if n >= 2 else 1)
PY'
printf '#!/bin/sh\ncase $1 in gsu-*) exit 0;; esac\n[ "$2" = --as ] && shift 2\nprintf "%%s|%%s\\n" "$2" "$3" >> "$Q"\n' > "$T/sec"
for t in oldonly newonly; do
  rm -f "$T/st/gsu-watch-seen"; : > "$T/q"
  out=$(env -u GSU_LOGROOT GSU_PATH_PREFIX="$T/$t" python3 -I "$W" 2>&1)
  check "P8 watch-gsu-runs reads $t tree" 'grep -q "gsu run 2026-12-17 10:00 finished" "$T/q"'
done
for t in oldonly newonly; do
  mkdir -p "$T/$t/p"; d=$(ls -d "$T/$t"/var/log/*/20261217-100000)
  rm -f "$d/audit.md"; touch "$d/run.log"
  out=$(env -u GSU_LOGROOT GSU_PATH_PREFIX="$T/$t" PROJECT_DIR="$T/$t/p" BOARD_CMD='' SECRETARY_CMD='' sh "$SF" </dev/null 2>&1)
  check "P9 show-session-facts sees run in $t tree" '[[ $out == *"gsu run IN PROGRESS: $T/$t/var/log/"* ]]'
done

# --- #2226: gsu-done text capped at 300; a failed gsu-done is retried ---
printf '#!/bin/sh\ncase $1 in gsu-done) printf "%%s\\n" "$5" >> "$Q.txt"; echo "$1 $2 $3" >> "$Q.g"; [ -e "$T/gfail" ] && { rm -f "$T/gfail"; echo "too long" >&2; exit 2; }; exit 0;; gsu-*) exit 0;; esac\n[ "$2" = --as ] && shift 2\nprintf "%%s|%%s\\n" "$2" "$3" >> "$Q"\necho "gsu-fail queued: item 1"\n' > "$T/sec"
rm -rf "$T/log"; rm -f "$T/st/gsu-watch-seen" "$Q.txt"; : > "$Q.g"; : > "$T/q"
L='== step 1 (gsu-check): test -e x\n== step 1 exit 1\n'
for i in $(seq 1000 1059); do L="$L== step 2 skipped (check was fail): echo QUEUE-RESULT $i\n"; done
mk 20261222-100000 "$L" done-marker
run
x=$(cat "$Q.txt" 2>/dev/null); n=$(printf '%s' "$x" | grep -o '#1[0-9]*' | wc -l)
check "G1 60 failed-check skips: text <= 300, ends with the right 'and N more'" '[ ${#x} -le 300 ] && [ "$n" -gt 0 ] && [[ "$x" == *" and $((60-n)) more failed, 60 step(s) skipped, nothing else failed" ]]'
mk 20261222-110000 '== step 1 (gsu-run): true\n== step 1 exit 0\n' done-marker
touch "$T/gfail"; : > "$Q.g"; : > "$T/q"
out=$(python3 -I "$W" 2>&1); rc=$?
check "G2 gsu-done fails (ok path): rc 1, reason on stderr, run not seen" '[ $rc -eq 1 ] && [[ "$out" == *"watch-gsu-runs: gsu-done failed: too long"* ]] && ! grep -qx 20261222-110000 "$T/st/gsu-watch-seen" && [ "$(grep -c "^o/board#8|" "$T/q")" = 1 ]'
run; rc=$?
check "G3 next pass: gsu-done sent again, no second note, seen" '[ $rc -eq 0 ] && [ "$(grep -c "gsu-done 20261222-110000 ok" "$Q.g")" = 2 ] && [ "$(grep -c "^o/board#8|" "$T/q")" = 1 ] && grep -qx 20261222-110000 "$T/st/gsu-watch-seen"'
mk 20261222-120000 '== step 1 (gsu-run): x\n== step 1 exit 3\n' done-marker
touch "$T/gfail"; : > "$Q.g"; : > "$T/q"
out=$(python3 -I "$W" 2>&1); rc=$?
check "G4 gsu-done fails (failed path): rc 1, run not seen" '[ $rc -eq 1 ] && [[ "$out" == *"gsu-done failed: too long"* ]] && ! grep -qx 20261222-120000 "$T/st/gsu-watch-seen"'
run; rc=$?
check "G5 next pass: gsu-done failed sent again, fail item queued once, seen" '[ $rc -eq 0 ] && [ "$(grep -c "gsu-done 20261222-120000 failed" "$Q.g")" = 2 ] && [ "$(grep -c "gsu run 20261222-120000 failed" "$T/q")" = 1 ] && grep -qx 20261222-120000 "$T/st/gsu-watch-seen"'

# #3486: a run that ended at the typed-input prompt says so.
printf '#!/bin/sh\ncase $1 in gsu-*) exit 0;; esac\nprintf "%%s\\n" "$@" >> "$Q.argv"; echo --END-- >> "$Q.argv"\nshift; n=; [ "$1" = --no-ask ] && { n=--no-ask; shift; }\n[ "$1" = --as ] && shift 2\n[ -n "$n" ] && printf "%%s|%%s|%%s\\n" "$n" "$1" "$2" >> "$Q.c" || printf "%%s|%%s|\\n" "$1" "$2" >> "$Q.c"\n' > "$T/sec"
rm -f "$T/st/gsu-watch-seen"; : > "$T/q"
: > "$Q.c"; : > "$Q.mv"
mk 20261230-100000 '== step 1 (gsu-ask): login\nOpen the link\nEnter. Your typing is not shown here (on purpose).\n\nScript done on x [COMMAND_EXIT_CODE="1"]\n' done-marker
printf '# Sudo plan: login\nCovers: #41\n' > "$T/log/20261230-100000/plan.md"
run; check "P1 ended at the login prompt: says stopped while waiting for typed input, step 1, on the Covers note" 'grep -q "^--no-ask|o/board#41|.*FAILED: run stopped while waiting for typed input in step 1" "$Q.c"'
mk 20261230-110000 '== step 1 (gsu-ask): login\nEnter. Your typing is not shown here (on purpose).\nsome other output\nScript done on x [COMMAND_EXIT_CODE="1"]\n' done-marker
run; check "P2 killed after other output: old aborted? text" 'grep -q "failed: run ended during step 1 (exit 1, no step result: aborted?)" "$Q.c" || grep -q "20261230-110000 failed: run ended during step 1 (exit 1, no step result: aborted?)" "$T/q"'

# #3858: real format: "| " lines, no Script done, no audit.md, old log, no gsu process.
mk 39991231-100000 '== step 1 (gsu-ask): login\n| Open the link\n| Enter. Your typing is not shown here (on purpose).\n'
mk 39991231-110000 '== step 1 (gsu-ask): login\n| Open the link\n| some output\n'
mk 29991231-120000 '== step 1 (gsu-ask): login\n| Enter. Your typing is not shown here (on purpose).\n== step 1 exit 0\n== step 2 (gsu-run): true\n| ok\n'
for r in 39991231-100000 39991231-110000 29991231-120000; do
  printf '# Sudo plan: login\nCovers: #42\n' > "$T/log/$r/plan.md"; touch -d '2 hours ago' "$T/log/$r/run.log"; done
: > "$Q.c"; : > "$T/q"
run
check "S1 real log, prompt in last step: new text on the Covers note" 'grep -q "^--no-ask|o/board#42|.*FAILED: run stopped after the typed-input prompt in step 1 (no step result)" "$Q.c"'
check "S2 no prompt: stale text" 'grep -q "FAILED: no result: no audit" "$Q.c" && [ "$(grep -c "FAILED: no result: no audit" "$Q.c")" = 2 ]'
check "S3 prompt in an earlier, finished step: stale text" '! grep -q "step 2 (no step result)" "$Q.c"'
mk 29991231-130000 '== step 1 (gsu-ask): login\n| Enter. Your typing is not shown here (on purpose).\nScript done on x [COMMAND_EXIT_CODE="1"]\n' done-marker
printf '# Sudo plan: login\nCovers: #43\n' > "$T/log/29991231-130000/plan.md"
run; check "S4 old log, prefixed prompt then Script done: typed-input text" 'grep -q "o/board#43|.*stopped while waiting for typed input in step 1" "$Q.c"'

# --- #4781: failed cards already in the restaged plan: no item ---
export GSU_PLANS_DIR=$T/plans; mkdir -p "$T/plans"
printf '#!/bin/sh\ncase $1 in gsu-*) exit 0;; esac\necho "$*" >> "$Q.a"\n[ "$2" = --as ] && shift 2\nprintf "%%s|%%s\\n" "$2" "$3" >> "$Q"\n' > "$T/sec"
printf '# Approval queue: 1 card(s)\n## #8 x\n' > "$T/plans/450-approval-queue.md"
: > "$T/q"
mk 49991231-100000 '== step 1 (gsu-run): x\n== step 1 exit 1\n'
run; check "W40 failed card in restaged plan: no gsu-fail item" '! grep -q gsu-fail "$T/q" && grep -q 49991231-100000 "$T/st/gsu-watch-seen"'
check "W42 restaged: one short note on the approval issue" 'grep -c "already restaged" "$Q.a" | grep -qx 1'
printf '# Approval queue: 1 card(s)\n## #9 x\n' > "$T/plans/450-approval-queue.md"
mk 49991231-110000 '== step 1 (gsu-run): x\n== step 1 exit 1\n'
run; check "W41 failed card not in next plan: one item" 'grep -q "gsu-fail|gsu run 49991231-110000 failed" "$T/q"'

echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
