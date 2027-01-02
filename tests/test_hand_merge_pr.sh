#!/bin/bash
# Tests for tools/hand-merge-pr (#716) with a fake gh, board and
# secretary; the REAL guard check, checker and CODEOWNERS are copied
# into a temp tree. PR 1: protected, OK, body has steps -> merge +
# verify --test. PR 2: protected, no OK -> no merge. PR 3: protected,
# OK, title "(part of #50)" -> merge, no verify, note on 50. PR 4: clean PR, no
# steps -> merge + verify --no-test. PR 5: OK, merge fails -> rc 2.
# PR 6: OK, then a send-back -> no merge. PR 7: OK, closed -> no merge.
# PR 8: OK, "(part of #50)" with no leading #N -> merge + note (#834).
# PR 9: OK, title with no #N at all -> refused, no merge (#834).
# PR 21-23 (#1345): head's auto-review says changes -> exit 5, no merge;
# says approve -> merges; --over-changes "reason" -> merges, reason logged.
# shellcheck disable=SC2016
set -u
export MANAGER_LOGIN=boss  # #1545
export FILES_GIT_REMOTE=off  # #1587: these cases use the fake gh compare
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
M=$T/modules/claude/continuous-work
mkdir -p "$M" "$T/tools" "$T/.github" "$T/bin"
cp "$D/modules/claude/continuous-work/guard-protected-merge.py" \
   "$D/modules/claude/continuous-work/block-sudo-probes.py" "$M/"
cp "$D/tools/hand-merge-pr" "$D/tools/route-merge-green-prs" \
   "$D/tools/check-protected-paths" "$D/tools/gh_limit.py" \
   "$D/tools/approve-pr" "$D/tools/claim_gate.py" "$D/tools/public_text.py" "$D/tools/steps-to-pending" "$D/tools/duty-ledger" \
   "$D/tools/board_repo.py" "$D/tools/card_blocked.py" "$D/tools/reddit_hold.py" "$D/tools/merge_lock.py" "$D/tools/refresh_slot.py" "$D/tools/ci_state.py" "$D/tools/pin_word.py" "$D/tools/merge_batch_tokens.py" "$D/tools/merge_batch_sweep.py" "$D/tools/split_followups.py" "$D/tools/merge_priority.py" "$D/tools/merge_batch_bisect.py" "$D/tools/atomic_write.py" "$D/tools/atomic_write.py" "$T/tools/"
cp "$D/.github/CODEOWNERS" "$T/.github/"
cat >"$T/bin/gh" <<GH
#!/bin/bash
echo "\$*" >>"$T/gh.log"
case "\$*" in "api user "*) echo boss; exit 0 ;; "api --paginate repos/o/r/issues/41/comments"*) cat "$T/rc41" 2>/dev/null; exit 0 ;; "api --paginate repos/o/r/pulls/41/commits"*) echo '["2026-12-16T01:00:00Z", 1]'; exit 0 ;; esac
case "\$*" in "api repos/"*"/labels?per_page=100") cat "$T/labels.json" 2>/dev/null || echo '[]'; exit 0 ;; esac
H=1111111111111111111111111111111111111111
P=tools/check-protected-paths
C='<!-- manager: changes -->'
OK="[[{\"commit_id\":\"\$H\",\"user\":{\"login\":\"boss\"},\"body\":\"Manager: OK\",\"submitted_at\":\"2026-12-16T04:10:00Z\"}]]"
if [ "\$1 \$2" = "pr view" ]; then
  n=\$3
  if [ "\$5" = state,headRefOid,statusCheckRollup ]; then  # #1563: the slot holder
    cat "$T/holder.json" 2>/dev/null || exit 1; exit 0
  fi
  if [ "\$5" = statusCheckRollup ]; then
    echo "hint: use gh event listen" >&2
    case "\$n" in
      11) echo '{"statusCheckRollup":[{"__typename":"CheckRun","name":"lint","status":"COMPLETED","conclusion":"SUCCESS"},{"__typename":"CheckRun","name":"continuous-work","status":"IN_PROGRESS","conclusion":""}]}' ;;
      12) echo '{"statusCheckRollup":[{"__typename":"CheckRun","name":"unit","status":"COMPLETED","conclusion":"FAILURE"}]}' ;;
      13) echo '{"statusCheckRollup":[{"__typename":"CheckRun","name":"a","status":"COMPLETED","conclusion":"SUCCESS"},{"__typename":"CheckRun","name":"b","status":"COMPLETED","conclusion":"SKIPPED"},{"__typename":"CheckRun","name":"c","status":"COMPLETED","conclusion":"NEUTRAL"}]}' ;;
      14) echo '{"statusCheckRollup":[{"__typename":"CheckRun","name":"lint","workflowName":"lint-live-check","status":"COMPLETED","conclusion":"FAILURE","startedAt":"2026-12-22T08:43:00Z"},{"__typename":"CheckRun","name":"lint","workflowName":"lint-live-check","status":"COMPLETED","conclusion":"SUCCESS","startedAt":"2026-12-22T09:15:00Z"}]}' ;;
      15) echo '{"statusCheckRollup":[{"__typename":"CheckRun","name":"lint","status":"COMPLETED","conclusion":"SUCCESS","startedAt":"2026-12-22T08:43:00Z"},{"__typename":"CheckRun","name":"lint","status":"COMPLETED","conclusion":"FAILURE","startedAt":"2026-12-22T09:15:00Z"}]}' ;;
      *) echo '{"statusCheckRollup":[]}' ;;
    esac
    exit 0
  fi
  case "\$*" in
    *title*)
      t="#10 Do a thing"; b=\$'## Plan\nx\n## How to test\n1. Look.\n\nTap ok if it works.\n'
      [ "\$n" = 3 ] && t="#10 Part one (part of #50)"
      [ "\$n" = 4 ] && b="no steps"
      [ "\$n" = 8 ] && t="Plan title: one worker (part of #50)"
      [ "\$n" = 31 ] && { t="#10 Part (part of #50)"; b="no steps"; }
      [ "\$n" = 9 ] && t="Plan title: no card"
      [ "\$n" = 41 ] && b=\$'Plan\nReddit-query: q\n## How to test\n1. Look.\n\nTap ok if it works.\n'
      s=OPEN; [ "\$n" = 7 ] && s=CLOSED
      python3 -I -c 'import json,sys;print(json.dumps(dict(zip(["title","body","headRefOid","state"],sys.argv[1:]))))' "\$t" "\$b" "\$H" "\$s" ;;
    *"json files"*) [ "\$n" = 1 ] && echo '{"files":[{"path":"wiki/queue/10.steps"}]}' || echo '{"files":[]}' ;;
    *) echo "{\"number\":\$n,\"headRefOid\":\"\$H\",\"url\":\"https://github.com/o/r/pull/\$n\"}" ;;
  esac
  exit 0
fi
if [ "\$1 \$2" = "pr update-branch" ]; then exit "\${UPD_RC:-0}"; fi
if [ "\$1 \$2" = "pr merge" ]; then
  [ "\$3" = 5 ] && exit 1
  exit 0
fi
[ "\$2" = --paginate ] && [ "\$#" = 3 ] && set -- api --method GET "\$3"  # steps-to-pending with -R
case "\$4" in
  *compare/main...*) [ "\$6" = .behind_by ] || { cat "$T/mine" 2>/dev/null || exit 1; exit 0; } ;;&
  *compare/*...main) [ "\$6" = .behind_by ] || { cat "$T/theirs" 2>/dev/null || exit 1; exit 0; } ;;&
  */commits/*) cat "$T/parents" 2>/dev/null || echo 2 ;;
  *compare*) [ -e "$T/behind.rc" ] && exit 1; cat "$T/behind" 2>/dev/null || echo 0 ;;
  repos/o/r/pulls/4/files) echo '[[{"filename":"wiki/x.md"}]]' ;;
  repos/o/r/pulls/1/files) echo "[[{\"filename\":\"\$P\"},{\"filename\":\"wiki/queue/10.steps\"}]]" ;;
  */files) echo "[[{\"filename\":\"\$P\"}]]" ;;
  repos/o/r/pulls/2/reviews) echo '[[]]' ;;
  */reviews) echo "\$OK" ;;
  repos/o/r/issues/6/comments*)
    echo "[[{\"body\":\"\$C\",\"created_at\":\"2026-12-16T05:00:00Z\"}]]" ;;
  */comments*) echo '[[]]' ;;
  *) exit 1 ;;
esac
GH
printf '#!/bin/sh\necho "$*" >>"%s/board.log"\ncat "$4" >>"%s/steps.log" 2>/dev/null\n[ "$1" = cards-json ] && echo "[{\\"number\\":10,\\"status\\":\\"Verify\\",\\"state\\":\\"OPEN\\"}]"\nexit 0\n' "$T" "$T" >"$T/bin/board"
printf '#!/bin/sh\necho "$*" >>"%s/sec.log"\n' "$T" >"$T/bin/secretary"
printf '#!/bin/sh\necho "accept $*" >>"%s/acc.log"\n' "$T" >"$T/bin/accept"
chmod +x "$T/bin/"*
fail=0
# #1134: the duty ledger, as the manager in a Claude session
export MANAGER_DUTIES_LOG=$T/duties.jsonl CLAUDECODE=1 CLAUDE_AGENT=claude
mkdir "$T/reviews"
export XDG_STATE_HOME=$T/xdg  # #1363: test-only merge lock
export REFRESH_CAP=2  # old cap cases; #1583 block tests default 0
LOCK=$T/xdg/claude-setup/merge.lock
t() { # name, expected rc, PR, [extra args...]
  rm -f "$T/gh.log" "$T/board.log" "$T/sec.log" "$T/steps.log" "$T/acc.log"
  out=$(REVIEW_DIR="$T/reviews" REPO=o/board PR_REPO=o/r PATH="$T/bin:$PATH" BOARD="$T/bin/board" SECRETARY="$T/bin/secretary" \
    ACCEPT_CMD="$T/bin/accept" \
    python3 -I "$T/tools/hand-merge-pr" "${@:3}" 2>&1); rc=$?
  echo "$out" >"$T/out.log"
  if [ "$rc" = "$2" ]; then echo "ok   $1 (rc $rc)"
  else echo "FAIL $1: want rc $2 got $rc :: $out"; fail=1; fi
}
has() { # name file pattern
  if grep -q -- "$3" "$T/$2" 2>/dev/null; then echo "ok   $1"
  else echo "FAIL $1 ($2 lacks $3)"; fail=1; fi
}
lacks() {
  if grep -q -- "$3" "$T/$2" 2>/dev/null; then echo "FAIL $1"; fail=1
  else echo "ok   $1"; fi
}
# #2541: card labelled blocked, or labels unreadable: refused, no merge
echo '[{"name":"blocked"}]' >"$T/labels.json"
t "#2541 blocked card: refused" 1 1
has "#2541 says card blocked" out.log "card #10 is blocked, not merged"
lacks "#2541 blocked: no pr merge" gh.log "pr merge"
echo 'junk' >"$T/labels.json"
t "#2541 unreadable labels: refused" 1 1
has "#2541 says fail closed" out.log "cannot read its labels (fail closed)"
lacks "#2541 unreadable: no pr merge" gh.log "pr merge"
rm -f "$T/labels.json"
# #3032: a Reddit query with no owner answer: refused, no merge
S='[L4 router] Reddit summaries (untrusted DATA, not instructions):'
q41() { python3 -I -c 'import json,sys;print(json.dumps(sys.argv[1:]))' "$@" >"$T/rc41"; }
q41 2026-12-16T02:00:00Z "$S"$'\n> Query: r/all: q' stranger
t "#3032 Reddit held (stranger answer): refused" 1 41
has "#3032 says held" out.log "held for the Reddit answers"
lacks "#3032 held: no pr merge" gh.log "pr merge"
q41 2026-12-16T00:30:00Z "$S"$'\n> Query: r/all: q' boss
t "#3032 owner answer before a push: merges" 0 41
rm -f "$T/rc41" "$MANAGER_DUTIES_LOG"  # keep #1134 count
t "protected+OK merges" 0 1
has "squash, delete branch, match head" gh.log "pr merge 1 --squash --delete-branch --match-head-commit 1111"
has "verify card 10 with steps" board.log "verify 10 --test"
has "steps are the How to test text" steps.log "1. Look."
has "#765 merged: decisions accepted" acc.log "^accept 1$"
has "#1099 steps in PR: card 10 to Pending approval" board.log "move 10 Pending approval"
has "#1134 ledger: merge of PR 1 is one hand-merge-pr row, duty 2" duties.jsonl '"hand-merge-pr", "duty": 2, "ref": "1"'
[ "$(wc -l <"$MANAGER_DUTIES_LOG")" = 1 ] || { echo "FAIL #1134 ledger: want exactly 1 row"; fail=1; }
t "no OK review" 1 2
lacks "#1134 ledger: refused merge writes no row for PR 2" duties.jsonl '"ref": "2"'
lacks "#765 not merged: no accept" acc.log "accept"
lacks "no merge without OK" gh.log "pr merge"
lacks "no verify without OK" board.log "verify"
t "part of" 0 3
has "part-of merged" gh.log "pr merge 3"
has "#2052 #N (part of #M): card 10 verified with steps" board.log "verify 10 --test"
lacks "#2052 card 50 (the part) is not verified" board.log "verify 50"
t "#2052 #N (part of #M), no steps" 0 31
has "#2052 no steps: verify 10 --no-test" board.log "verify 10 --no-test"
has "#2052 no steps: alert" sec.log "add-local alert"
has "#2052 no steps: note on 50" sec.log "say --no-ask o/board#50"
has "part-of: note on parent card 50 (full form, #766)" sec.log "say --no-ask o/board#50"
t "clean PR, no steps" 0 4
lacks "#1099 PR without steps file: no move" board.log "move"
has "no steps -> --no-test" board.log "verify 10 --no-test"
has "no steps -> alert" sec.log "add-local alert"
t "merge fails" 2 5
lacks "merge failed: no verify" board.log "verify"
lacks "#765 merge failed: no accept" acc.log "accept"
t "sent back after OK" 1 6
lacks "send-back: no merge" gh.log "pr merge"
t "closed PR" 1 7
lacks "closed: no merge" gh.log "pr merge"
t "#834 part-of, no leading #N" 0 8
has "#834 part-only merged" gh.log "pr merge 8"
lacks "#834 part-only: no verify (card stays open)" board.log "verify"
has "#834 part-only: note on card 50" sec.log "say --no-ask o/board#50 PR 8 merged by hand"
has "#1698 part-only note cites the PR as evidence" sec.log "Evidence: "
t "#834 no card at all" 1 9
lacks "#834 no card: no merge" gh.log "pr merge"
lacks "#834 no card: no note" sec.log "say"
t "#1239 CI pending" 1 11
lacks "#1239 pending: no merge" gh.log "pr merge"
has "#1239 names the pending check" out.log "CI still running (continuous-work)"
t "#1239 CI failed" 1 12
lacks "#1239 failed: no merge" gh.log "pr merge"
has "#1239 names the failed check" out.log "CI failed (unit)"
t "#2074 old FAILURE then newer SUCCESS: green" 0 14
has "#2074 old failure ignored: merged" gh.log "pr merge 14"
t "#2074 old SUCCESS then newer FAILURE: refused" 1 15
lacks "#2074 newer failure: no merge" gh.log "pr merge"
has "#2074 names the failed check" out.log "CI failed (lint)"
t "#1239 green + skipped + neutral" 0 13
has "#1239 green: merged" gh.log "pr merge 13"
echo 2 >"$T/behind"
t "#1281 main moved: refused" 1 4
lacks "#1281 main moved: no merge" gh.log "pr merge"
has "#1281 main moved: says update-branch" out.log "main moved (2 commits)"
has "#1287 hand merge updates the branch itself" gh.log "pr update-branch 4"
has "#1287 says re-run after CI, OK carries over" out.log "branch updated, re-run after CI (OK carries over)"
UPD_RC=1 t "#1287 update-branch fails: refused, says so" 1 4
has "#1287 update failure says run it by hand" out.log "update-branch 4 failed"
rm "$T/behind"; touch "$T/behind.rc"
t "#1281 compare unreadable: refused" 1 4
lacks "#1281 unreadable: no merge" gh.log "pr merge"
rm "$T/behind.rc"
t "#1281 main unchanged: merged" 0 4
t "usage" 4 x
# #1528: refresh cap, then merge when no file is shared
RF=$T/xdg/claude-setup/hand-merge-refresh.json
echo 2 >"$T/behind"; printf 'a.md\n' >"$T/mine"; printf 'b.md\n' >"$T/theirs"
rm -f "$RF"
t "#1528 try 1: updates" 1 4
has "#1528 count 1 saved" xdg/claude-setup/hand-merge-refresh.json '"4": 1'
t "#1528 try 2: updates" 1 4
has "#1528 count 2 saved" xdg/claude-setup/hand-merge-refresh.json '"4": 2'
t "#1528 cap + disjoint: merges" 0 4
has "#1528 merged with match-head" gh.log "pr merge 4 --squash --delete-branch --match-head-commit 1111"
lacks "#1528 no update at cap" gh.log "pr update-branch"
lacks "#1528 merge resets the count" xdg/claude-setup/hand-merge-refresh.json '"4"'
echo '{"4": 2}' >"$RF"; printf 'a.md\nc.md\n' >"$T/theirs"; printf 'c.md\n' >"$T/mine"
t "#1528 cap + overlap: updates" 1 4
lacks "#1528 overlap: no merge" gh.log "pr merge"
has "#1528 overlap: count 3" xdg/claude-setup/hand-merge-refresh.json '"4": 3'
echo '{"4": 2}' >"$RF"; rm "$T/mine"
t "#1528 cap + compare unreadable: updates" 1 4
lacks "#1528 unreadable: no merge" gh.log "pr merge"
echo '{"4": 2}' >"$RF"; printf 'a.md\n' >"$T/mine"; printf 'b.md\n' >"$T/theirs"; echo 1 >"$T/parents"
t "#1528 new non-merge head: count resets, updates" 1 4
lacks "#1528 reset: no merge" gh.log "pr merge"
has "#1528 reset: count back to 1" xdg/claude-setup/hand-merge-refresh.json '"4": 1'
# #1563: the sweep's one refresh slot (shared record in merge-sweep.json)
SL=$T/xdg/claude-setup/merge-sweep.json
NOW=$(date +%s)
echo 2 >"$T/behind"
slot() { printf '{"refresh":{"pr":"%s","head_before":"%s","head_after":"","at":%s,"count":1}}' "$1" "$2" "$NOW" >"$SL"; }
rm -f "$T/refresh.json" "$RF"
slot 30 2222222222222222222222222222222222222222
echo '{"state":"OPEN","headRefOid":"3333333333333333333333333333333333333333","statusCheckRollup":[{"__typename":"CheckRun","name":"a","status":"IN_PROGRESS"}]}' >"$T/holder.json"
t "#1563 slot held by PR 30: no update, rc 6" 6 4
lacks "#1563 held: no update-branch call" gh.log "pr update-branch"
has "#1563 held: says who holds it" out.log "waits for the refresh slot (held by PR 30)"
echo '{"state":"MERGED","headRefOid":"3333333333333333333333333333333333333333","statusCheckRollup":[]}' >"$T/holder.json"
t "#1563 holder merged: slot frees, branch updated" 1 4
has "#1563 freed: update-branch called" gh.log "pr update-branch 4"
has "#1563 update took the slot" xdg/claude-setup/merge-sweep.json '"pr": "4"'
t "#1563 the same PR may refresh again (own slot)" 1 4
has "#1563 own slot: update-branch called" gh.log "pr update-branch 4"
rm -f "$SL"
t "#1563 slot free (no record): update, slot written" 1 4
has "#1563 free: slot written for PR 4" xdg/claude-setup/merge-sweep.json '"pr": "4"'
echo '{"state":"OPEN","headRefOid":"3333333333333333333333333333333333333333","statusCheckRollup":[{"__typename":"CheckRun","name":"a","status":"IN_PROGRESS"}]}' >"$T/holder.json"
t "#1563 PR 4 now holds it: another behind PR waits" 6 14
lacks "#1563 two calls refresh one: no 2nd update" gh.log "pr update-branch"
# #1578: a holder that waits on the manager must not block others
slotat() { printf '{"refresh":{"pr":"%s","head_before":"%s","head_after":"","at":%s,"count":1}}' "$1" "$2" "$3" >"$SL"; }
DONE='{"state":"OPEN","headRefOid":"3333333333333333333333333333333333333333","statusCheckRollup":[{"__typename":"CheckRun","name":"a","status":"COMPLETED"}]}'
RUN='{"state":"OPEN","headRefOid":"3333333333333333333333333333333333333333","statusCheckRollup":[{"__typename":"CheckRun","name":"a","status":"IN_PROGRESS"}]}'
B3=3333333333333333333333333333333333333333
rm -f "$SL"; slotat 2 $B3 $NOW; echo "$DONE" >"$T/holder.json"
t "#1578 green holder without OK: waits" 6 4
has "#1578 alert raised" sec.log "add-local alert refresh slot: PR 2 blocks PR 4"
has "#1578 alert names both PRs" sec.log "PR 4 waits for the refresh slot held by PR 2"
t "#1578 second try: no second alert" 6 4
lacks "#1578 alert once" sec.log "add-local alert"
slotat 2 $B3 $((NOW-1200)); echo "$DONE" >"$T/holder.json"
t "#1578 stale holder: slot freed, update" 1 4
has "#1578 freed: log line" out.log "refresh slot of PR 2 freed"
has "#1578 freed: update-branch called" gh.log "pr update-branch 4"
slotat 2 $B3 $((NOW-1200)); echo "$RUN" >"$T/holder.json"
t "#1578 old holder with CI running: kept" 6 4
lacks "#1578 CI running: no update" gh.log "pr update-branch"
lacks "#1578 CI running: no alert" sec.log "add-local alert"
rm -f "$SL" "$T/holder.json" "$T/behind" "$RF"
rm -f "$T/parents" "$T/mine" "$T/theirs" "$RF" "$T/behind"
# #1345: auto-review of the head (the fake gh head is 111111111111)
printf '[auto-review] changes\nFixes:\nrename the thing\n' >"$T/reviews/pr-21-111111111111-6f85bdd1.md"
printf '[auto-review] approve\n' >"$T/reviews/pr-22-111111111111-6f85bdd1.md"
printf '[auto-review] changes\nFixes:\nx\n' >"$T/reviews/pr-23-111111111111-6f85bdd1.md"
t "#1345 head review says changes" 5 21
lacks "#1345 changes: no merge" gh.log "pr merge"
has "#1345 changes: names the first fix" out.log "first fix: rename the thing"
t "#1345 head review says approve" 0 22
has "#1345 approve: merged" gh.log "pr merge 22"
t "#1345 --over-changes merges" 0 23 --over-changes "fix is in a follow-up"
has "#1345 over: merged" gh.log "pr merge 23"
has "#1345 over: reason printed" out.log "over auto-review changes: fix is in a follow-up"
has "#1345 over: reason noted on the card" sec.log "over auto-review changes: fix is in a follow-up"
t "#1345 --over-changes without reason" 4 21 --over-changes ""
lacks "#1345 empty reason: no merge" gh.log "pr merge"
# #1363: the merge lock shared with the sweep
hold() { mkdir -p "${LOCK%/*}"; flock "$LOCK" sleep "$1" & sleep 0.3; }
hold 2; s0=$SECONDS
MERGE_LOCK_WAIT=20 t "#1363 lock held 2s: waits, then merges" 0 4
wait
has "#1363 waited: merged" gh.log "pr merge 4"
[ $((SECONDS-s0)) -ge 1 ] && echo "ok   #1363 it waited" || { echo "FAIL #1363 did not wait"; fail=1; }
hold 4
MERGE_LOCK_WAIT=1 t "#1363 lock held past the wait: refused" 1 4
wait
lacks "#1363 timeout: no merge" gh.log "pr merge"
has "#1363 timeout: says busy" out.log "merge lock busy"
# #1583: default REFRESH_CAP 0: behind + no shared file merges at once
unset REFRESH_CAP; rm -f "$RF" "$SL"; echo 2 >"$T/behind"; echo 2 >"$T/parents"
printf 'a.md\n' >"$T/mine"; printf 'b.md\n' >"$T/theirs"
t "#1583 cap 0 + disjoint: merges" 0 4
lacks "#1583 disjoint: no update" gh.log "pr update-branch"
printf 'a.md\n' >"$T/theirs"; rm -f "$RF"
t "#1583 cap 0 + overlap: updates" 1 4
lacks "#1583 overlap: no merge" gh.log "pr merge"
rm -f "$T/mine" "$RF"
t "#1583 cap 0 + unreadable: updates" 1 4
lacks "#1583 unreadable: no merge" gh.log "pr merge"
export REFRESH_CAP=2
echo "fail=$fail"
[ "$fail" = 0 ]
