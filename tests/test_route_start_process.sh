#!/bin/bash
# shellcheck disable=SC2034,SC2016  # vars are read in eval'd check strings
# #1246 (plan label-processes items 3, 4): route-start embeds the
# card's process in the start, wake, fix and CI-fix prompts, records
# version + hash in ROUTE_OUT/N.process, refuses two process labels,
# ignores a process label set by a worker. Each prompt: local and
# ROUTE_PROMPT_ONLY (remote). RS=path overrides route-start (mutations).
ROOT=$(cd "$(dirname "$0")/.." && pwd)
RS=${RS:-$ROOT/tools/route-start}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
mkdir -p "$T/bin" "$T/tree/wiki/processes" "$T/ro"
mkproc() { # NAME VERSION
printf '# Process: %s\nVersion: %s\nUse when: a test card\nSingle: no\nFirst: no\n## Steps\n1. Do it.\n   Check: done.\n## Helpers\nnone\n## Limits\nnone\n## Evidence\n- thing\n## Done when\nall done\n' "$1" "$2" >"$T/tree/wiki/processes/$1.md"; }
mkproc alpha 3; mkproc beta 1
cat >"$T/bin/gh" <<'GH'
#!/bin/bash
echo "$*" >>"$T/gh.log"
case "$1 $2" in
  "api user") echo owner ;;
  "api repos/o/r/issues/7/events?per_page=100") cat "$T/events.tsv" ;;
  "issue view") cat "$T/issue.json" ;;
  "issue edit"|"issue comment") ;;
  "pr view") echo '{"number":5,"state":"OPEN","baseRefName":"main","headRefName":"claude2/7-x","isCrossRepository":false}' ;;
  *) exit 1 ;;
esac
GH
printf '#!/bin/bash\necho "[{\\"url\\":\\"https://github.com/o/p/pull/5\\",\\"fix\\":\\"$FIXKIND\\"}]"\n' >"$T/bin/prs"
printf '#!/bin/bash\necho "a wake item"\necho "ITEMS "\n' >"$T/bin/sec"
chmod +x "$T/bin/"*
printf 'REPO=o/r\nPUBLIC_REPO=o/p\n' >"$T/board.env"
export T GH=$T/bin/gh BOARD_CONFIG=$T/board.env BOARD_CMD="" ROUTE_OUT=$T/ro \
  ROUTE_OWNER=owner STATE_DIR=$T/st SECRETARY_DB=$T/none.db PROCESS_ROOT=$T/tree \
  ROUTE_PRS_CMD=$T/bin/prs ROUTE_SECRETARY_CMD=$T/bin/sec ROUTE_SCOPE=none
URL=https://github.com/o/p/pull/5
card() { printf '{"state":"OPEN","title":"t","body":"b","labels":[%s],"comments":[]}' "$1" >"$T/issue.json"; }
ev() { printf '%s\n' "$@" >"$T/events.tsv"; : >"$T/gh.log"; }
L() { printf '{"name":"%s"}' "$1"; }
run() { python3 -I "$RS" claude2 7 "$@" 2>&1; }  # local-style prompt via PROMPT_ONLY=1

for mode in remote local; do
  if [ $mode = remote ]; then export ROUTE_PROMPT_ONLY=1; else unset ROUTE_PROMPT_ONLY
    # local: the worker is a fake that copies its prompt
    printf '#!/bin/bash\ncat >"$T/seen"\n' >"$T/bin/aw"; chmod +x "$T/bin/aw"
    export AS_WORKER=$T/bin/aw; fi
  get() { if [ $mode = remote ]; then cat; else sleep 0.5; cat "$T/ro/7.prompt"; fi; }
  rm -f "$T/ro/7.process"*
  card "$(L alpha)"; ev "labeled	alpha	owner"
  out=$(run | get)
  check "$mode start: process embedded with name, version, hash" \
    'grep -q "line: Process: alpha v3 (" <<<"$out" && grep -q "^PROCESS alpha begin" <<<"$out" && grep -q "1. Do it." <<<"$out"'
  check "$mode start: after the rules, before the DATA fence" \
    'a=$(grep -n "^PROCESS alpha begin" <<<"$out" | cut -d: -f1); b=$(grep -n "^DATA-.* begin" <<<"$out" | cut -d: -f1); r=$(grep -n "^Boundaries" <<<"$out" | cut -d: -f1); [ "$r" -lt "$a" ] && [ "$a" -lt "$b" ]'
  check "$mode start: worker told never to edit labels, one ### per Evidence item" \
    'grep -q "Never add, remove or edit labels" <<<"$out" && grep -q "own \"### \" heading" <<<"$out"'
  h=$(python3 -I -c "
import sys; sys.path.insert(0,'$ROOT/tools'); import worker_card as w
print(w.load_process('alpha','$T/tree')['hash'])")
  check "$mode start: state file has name, version, hash" '[ "$(cat $T/ro/7.process)" = "alpha v3 $h" ]'
  check "$mode start: exact text kept for later prompts" 'cmp -s $T/ro/7.process.md $T/tree/wiki/processes/alpha.md'

  # fix (send-back) and CI-fix reuse the recorded version, even if the file changed
  mkproc alpha 4
  for kind in conflict ci; do
    FIXKIND=$kind out=$(FIXKIND=$kind run --fix $URL | get)
    check "$mode fix ($kind): embeds the recorded v3 text" \
      'grep -q "line: Process: alpha v3 (" <<<"$out" && grep -q "^Version: 3" <<<"$out" && grep -q "needs a fix" <<<"$out"'
  done
  out=$(run --wake $URL | get)
  check "$mode wake: embeds the recorded v3 text" 'grep -q "line: Process: alpha v3 (" <<<"$out" && grep -q "a wake item" <<<"$out"'
  mkproc alpha 3
  FIXKIND=ci out=$(FIXKIND=ci run --fix $URL | get)
  check "$mode fix: file back to v3, still the recorded text" 'grep -q "^Version: 3" <<<"$out"'
  rm -f "$T/ro/7.process"*
  FIXKIND=ci out=$(FIXKIND=ci run --fix $URL | get)
  check "$mode fix: no recorded process (old card): no process embedded (item 10)" '! grep -q "^PROCESS" <<<"$out"'
done

export ROUTE_PROMPT_ONLY=1
card "$(L alpha),$(L beta)"; ev "labeled	alpha	owner" "labeled	beta	owner"
out=$(run); rc=$?
check "two process labels: not started, rc 2, names both" '[ $rc = 2 ] && grep -q "two processes: alpha, beta" <<<"$out"'
check "two process labels: manager label + one comment" \
  '[ "$(grep -c "^issue edit 7 .*--add-label manager" $T/gh.log)" = 1 ] && [ "$(grep -c "^issue comment 7 .*alpha, beta" $T/gh.log)" = 1 ]'

card "$(L alpha)"; ev "labeled	alpha	claude4"; rm -f "$T/ro/7.process"
out=$(run); rc=$?
check "label last set by a worker: ignored, logged, no process" \
  '[ $rc = 0 ] && grep -q "process label alpha ignored: set by worker claude4" <<<"$out" && ! grep -q "^PROCESS" <<<"$out" && [ ! -e $T/ro/7.process ]'
card "$(L alpha)"; ev "labeled	alpha	claude4" "unlabeled	alpha	owner" "labeled	alpha	owner"
out=$(run)
check "worker set it, the user set it again later: counts" 'grep -q "^PROCESS alpha begin" <<<"$out"'
card "$(L alpha),$(L beta)"; ev "labeled	alpha	owner" "labeled	beta	claude4"
out=$(run); rc=$?
check "second label set by a worker: one process left, starts with alpha" '[ $rc = 0 ] && grep -q "^PROCESS alpha begin" <<<"$out"'
card "$(L worker-ok)"; ev
out=$(run); : >"$T/gh.log"; out=$(run)
check "no process label: no embed, no events call" '! grep -q "^PROCESS" <<<"$out" && ! grep -q events "$T/gh.log"'
card "$(L alpha)"; ev "labeled	alpha	owner"; printf 'not a process\n' >"$T/tree/wiki/processes/alpha.md"
out=$(run); rc=$?
check "bad process file: fails open, starts without process" '[ $rc = 0 ] && ! grep -q "^PROCESS" <<<"$out"'
echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
