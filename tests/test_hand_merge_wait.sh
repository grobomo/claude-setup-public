#!/bin/bash
# #1557: tools/hand-merge-pr --wait. Fake gh with state files; REAL guard
# and sweep code. PR 7 is not protected (wiki file only), so no OK needed.
# Main "moves" for the first $MOVES compare calls (behind 3); then 0.
# update-branch makes a new head H2 (parents H1 + main). Rollup calls:
# n=1 green (first try), n=2 pending, n=3 green or red ($CI), n=4+ green.
# The pending rollup call probes the merge lock: it must be free (#1363).
# shellcheck disable=SC2016
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
M=$T/modules/claude/continuous-work
mkdir -p "$M" "$T/tools" "$T/.github" "$T/bin" "$T/rv"
cp "$D/modules/claude/continuous-work/guard-protected-merge.py" \
   "$D/modules/claude/continuous-work/block-sudo-probes.py" "$M/"
cp "$D/tools/hand-merge-pr" "$D/tools/route-merge-green-prs" \
   "$D/tools/check-protected-paths" "$D/tools/gh_limit.py" \
   "$D/tools/approve-pr" "$D/tools/steps-to-pending" "$D/tools/duty-ledger" \
   "$D/tools/merge_lock.py" "$D/tools/refresh_slot.py" "$D/tools/merge_batch_tokens.py" \
   "$D/tools/merge_batch_sweep.py" "$D/tools/merge_batch_bisect.py" \
   "$D/tools/atomic_write.py" "$T/tools/"
cp "$D/.github/CODEOWNERS" "$T/.github/"
LOCK=$T/xdg/claude-setup/merge.lock
cat >"$T/bin/gh" <<GH
#!/bin/bash
echo "\$*" >>"$T/gh.log"
H=\$(cat "$T/head")
bump() { n=\$(cat "$T/\$1" 2>/dev/null || echo 0); echo \$((n+1)) >"$T/\$1"; echo \$((n+1)); }
case "\$*" in
  "pr update-branch"*) echo 2222222222222222222222222222222222222222 >"$T/head"; exit 0 ;;
  "pr merge"*) exit 0 ;;
  *"--json statusCheckRollup"*)
    k=\$(bump roll)
    g='{"statusCheckRollup":[{"__typename":"CheckRun","name":"unit","status":"COMPLETED","conclusion":"SUCCESS"}]}'
    case \$k in
      1) echo "\$g" ;;
      2) if [ "\${SHAPE:-}" = empty ]; then echo '{"statusCheckRollup":[]}'
         elif [ "\${SHAPE:-}" = unread ]; then echo 'oops'; exit 1
         else echo '{"statusCheckRollup":[{"__typename":"CheckRun","name":"unit","status":"IN_PROGRESS","conclusion":""}]}'; fi
         python3 -I -c 'import fcntl,os,sys;fd=os.open(sys.argv[1],os.O_RDWR|os.O_CREAT);fcntl.flock(fd,fcntl.LOCK_EX|fcntl.LOCK_NB)' "$LOCK" 2>/dev/null && echo free >>"$T/probe" || echo held >>"$T/probe" ;;
      3) if [ "\${CI:-green}" = red ]; then echo '{"statusCheckRollup":[{"__typename":"CheckRun","name":"unit","status":"COMPLETED","conclusion":"FAILURE"}]}'; else echo "\$g"; fi ;;
      *) echo "\$g" ;;
    esac ;;
  *"--jq .headRefOid"*) echo "\$H" ;;
  *title,body*) python3 -I -c 'import json,sys;print(json.dumps(dict(zip(["title","body","headRefOid","state"],sys.argv[1:]))))' "#10 Do a thing" "## How to test
1. Look." "\$H" OPEN ;;
  *"json files"*) echo '{"files":[]}' ;;
  *compare/main...*) b=\$(bump cmp); [ \$b -le "\${MOVES:-1}" ] && echo 3 || echo 0 ;;
  *commits/2222*) echo "1111111111111111111111111111111111111111 aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" ;;
  *commits/*) echo 2 ;;
  *pulls/7/files) echo '[[{"filename":"wiki/x.md"}]]' ;;
  *pulls/7/reviews|*comments) echo '[[]]' ;;
  *) echo "{\"number\":7,\"headRefOid\":\"\$H\",\"url\":\"https://github.com/o/r/pull/7\"}" ;;
esac
GH
printf '#!/bin/sh\nexit 0\n' >"$T/bin/board"
cp "$T/bin/board" "$T/bin/secretary"; cp "$T/bin/board" "$T/bin/accept"
chmod +x "$T/bin/"*
export XDG_STATE_HOME=$T/xdg STATE_DIR=$T/st REVIEW_DIR=$T/rv WAIT_POLL=0.1
export GH=$T/bin/gh PATH=$T/bin:$PATH REPO=o/board PR_REPO=o/r
export BOARD=$T/bin/board SECRETARY=$T/bin/secretary ACCEPT_CMD=$T/bin/accept
export MANAGER_DUTIES_LOG=$T/duties.jsonl CLAUDECODE=1 CLAUDE_AGENT=claude
fail=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1 :: $out"; fail=1; fi; }
merged() { grep -q '^pr merge 7' "$T/gh.log"; }
run_w() { # name want "ENV=.." args...
  local name=$1 want=$2 e=$3; shift 3
  rm -rf "$T/gh.log" "$T/roll" "$T/cmp" "$T/probe" "$T/st"
  echo 1111111111111111111111111111111111111111 >"$T/head"
  # shellcheck disable=SC2086
  out=$(env $e python3 -I "$T/tools/hand-merge-pr" "$@" 2>&1); rc=$?
  if [ "$rc" = "$want" ]; then echo "ok   $name (rc $rc)"
  else echo "FAIL $name: want $want got $rc :: $out"; fail=1; fi
}

run_w "a: moved, CI green, merged in one call" 0 "MOVES=1" 7 --wait
chk "a: merged once, updated once" 'merged && [ "$(grep -c "^pr update-branch" "$T/gh.log")" = 1 ]'
chk "a: round line on stderr" 'grep -q "round 1/3: CI green, merging" <<<"$out"'
chk "d: merge lock free during the CI wait" '[ "$(cat "$T/probe")" = free ]'
run_w "e: empty rollup after update: keep waiting" 0 "MOVES=1 SHAPE=empty" 7 --wait
chk "e: merged only after a green row (4 rollup reads)" 'merged && [ "$(cat "$T/roll")" = 4 ]'
run_w "f: unreadable CI once: retried" 0 "MOVES=1 SHAPE=unread" 7 --wait
chk "f: merged after retry (4 rollup reads)" 'merged && [ "$(cat "$T/roll")" = 4 ]'
run_w "b: moved, CI red: stop" 1 "MOVES=1 CI=red" 7 --wait
chk "b: no merge, reason printed" '! merged && grep -q "CI failed (unit)" <<<"$out"'
run_w "c: rounds used up" 1 "MOVES=9" 7 --wait 1
chk "c: no merge, says rounds used up" '! merged && grep -q "1 rounds used up" <<<"$out"'
run_w "no --wait: old behaviour" 1 "MOVES=1" 7
chk "no --wait: no merge, no round line" '! merged && ! grep -q "^round" <<<"$out" && grep -q "re-run after CI" <<<"$out"'
run_w "--wait 7 means PR 7" 0 "MOVES=1" --wait 7
run_w "--wait 0 is usage" 4 "MOVES=1" 7 --wait 0
exit $fail
