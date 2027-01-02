#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Tests #4271: board add refuses an assign-of-1199 card with no VPS
# topic word, labels one that has it. Fake gh, no network.
# Usage: bash tests/test_assign_refuses_off_topic.sh
# shellcheck disable=SC2016,SC2034,SC2154
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export GH_LIMIT_DIR=$T/state GH=$T/gh BOARD_CONFIG=$T/board.env
export BOARD_SEEN=$T/seen.json BOARD_SNAPSHOT=$T/snap BOARD_CARDS_TTL=0
export SECRETARY_DB=$T/none.db STATE_DIR=$T/sd BOARD_QA=$T/qa.tsv
export BOARD_PRIOR=$T/prior.json REFLECT_ENV=$T/none.env LINK_REPO=
export MASTER_LOG_DIR=$T/ml MASTER_LOG_CMD=$ROOT/tools/master-log
export CLAUDE_AGENT=claude2 FAKE=$T
mkdir -p "$T/sd"
printf 'REPO=O/R\nPROJECT_OWNER=@me\nPROJECT=1\nDOING=1\n' > "$T/board.env"
pass=0; fail=0; out=
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
cat > "$T/gh" <<'STUB'
#!/usr/bin/env python3
import json, os, sys
a = sys.argv[1:]
open(os.environ["FAKE"] + "/calls", "a").write(" ".join(a) + "\n")
ST = {"id": "F", "options": [{"id": "o%d" % k, "name": n} for k, n in
      enumerate(["Queued", "Now", "Pending approval", "Verify", "Done"])]}
if a[:2] == ["issue", "list"]:
    print("[]")
elif a[:2] == ["issue", "create"]:
    print("https://github.com/O/R/issues/42")
elif a[:2] == ["project", "item-add"]:
    print(json.dumps({"id": "I42"}))
elif a[:2] == ["api", "graphql"]:
    q = a[a.index("-f") + 1]
    print(json.dumps({"data": {} if "mutation" in q else {"viewer": {"projectV2": {"id": "P", "field": ST}}}}))
STUB
chmod +x "$T/gh"
B="python3 -I $ROOT/tools/board"
run() { out=$("$@" 2>&1); rc=$?; : "$rc"; }
creates() { grep -c '^issue create' "$T/calls"; }

: > "$T/calls"
run $B add Queued "Planner feed shows stale rows" "Plan: fix the feed" --label assign-of-1199
check "P1 off-topic card refused, rc 1, nothing made" '[ $rc = 1 ] && grep -q "assign-of-1199 refused" <<<"$out" && [ "$(creates)" = 0 ]'
: > "$T/calls"
run $B add Queued "Restore a VPS from a peer" "Plan: do it" --label assign-of-1199
check "P2 VPS card labelled" '[ $rc = 0 ] && grep -q -- "--label assign-of-1199" "$T/calls"'
: > "$T/calls"
run $B add Queued "Planner feed shows stale rows" "Plan: fix" --label assign-of-5
check "P3 other assigned card has no topic list: allowed" '[ $rc = 0 ] && [ "$(creates)" = 1 ]'
F=$ROOT/tests/fixtures/assign-topic
for n in 3590 3612 3638 3771; do
  : > "$T/calls"
  run $B add Queued "$(head -n1 "$F/card-$n.txt")" "$(tail -n +2 "$F/card-$n.txt")" --label assign-of-1199
  check "P4 real off-topic card #$n (links in body) refused" '[ $rc = 1 ] && [ "$(creates)" = 0 ]'
done
: > "$T/calls"
run $B add Queued "$(head -n1 "$F/card-4267.txt")" "$(tail -n +2 "$F/card-4267.txt")" --label assign-of-1199
check "P5 real VPS card #4267 labelled" '[ $rc = 0 ] && grep -q -- "--label assign-of-1199" "$T/calls"'
: > "$T/calls"
run $B add Queued "Add a hostname setup guide" "ssh server install" --label assign-of-1199
check "P6 broad words alone (setup, ssh, server) refused" '[ $rc = 1 ]'
# P7 replay: real on-topic titles (truncated as the review quoted them)
# must all pass; the off-topic fixtures above must all be refused.
ok=0; refused=0; total=0
while IFS=$'\t' read -r n t; do
  total=$((total+1)); : > "$T/calls"
  run $B add Queued "#$n $t" "Files: none" --label assign-of-1199
  if [ $rc = 0 ]; then ok=$((ok+1)); else refused=$((refused+1)); fi
done < "$F/on-topic-titles.txt"
echo "replay: $total on-topic cards, refused $refused"
check "P7 no real on-topic card refused" '[ $refused = 0 ]'
# P8 (#4527) track-path pass: real console-runner cards name files, not
# topic words. Titles are the real ones quoted in the review of #3832.
tp() { printf 'Files: [%s](https://example.com/x/%s)' "$1" "$1"; }
for t in "log_sender.py check: a received copy that matches the local log" \
         "survey_summary.py: no survey ok line after a skipped logout"; do
  : > "$T/calls"
  run $B add Queued "$t" "$(tp modules/console-runner/log_sender.py)" --label assign-of-1199
  check "P8 console-runner Files: path passes ($t)" '[ $rc = 0 ] && grep -q -- "--label assign-of-1199" "$T/calls"'
done
: > "$T/calls"
run $B add Queued "Planner feed shows stale rows" "$(tp tools/board)" --label assign-of-1199
check "P9 router Files: path alone still refused" '[ $rc = 1 ]'
: > "$T/calls"
run $B add Queued "Planner feed stale" "see modules/console-runner/x.py in the diff" --label assign-of-1199
check "P10 track path outside a Files: line does not count" '[ $rc = 1 ]'
# P11-P12 (#4527, review fix 3): words the old list had. The ones that
# match router and test-tool cards (dnf, ansible, sshd, firewalld,
# selinux, "console" in a body) are dropped on purpose: refused alone.
# The plan-page names still pass through their stems.
for w in dnf ansible sshd firewalld selinux; do
  : > "$T/calls"
  run $B add Queued "Tune the $w settings" "Files: tools/board, $w notes" --label assign-of-1199
  check "P11 dropped word '$w' alone: refused on purpose" '[ $rc = 1 ] && [ "$(creates)" = 0 ]'
done
: > "$T/calls"
run $B add Queued "Planner feed stale" "the console runner does it" --label assign-of-1199
check "P11 'console' in the body only: refused on purpose" '[ $rc = 1 ]'
for w in new-customer-deploy customer-quickstart assisted-setup-consent customer-credential-drop terms-and-risks; do
  : > "$T/calls"
  run $B add Queued "Edit the $w page" "Files: wiki/plans/$w.md" --label assign-of-1199
  check "P12 plan page name '$w' still passes" '[ $rc = 0 ] && grep -q -- "--label assign-of-1199" "$T/calls"'
done
echo "$pass passed, $fail failed"; [ $fail = 0 ]
