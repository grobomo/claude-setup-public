#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# Tests for the serial merge train in tools/route-merge-green-prs
# (#1287, decision 0114): three green PRs that all lack the newest main.
# Only the lowest-numbered one is updated per tick; the others wait
# ("waits for the refresh slot", main's slot from #1357) until it has
# merged. Fake gh, board, secretary, route-prs and self-merge-pr
# (always says "merge").
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
ok() { echo "ok   $1"; pass=$((pass+1)); }
no() { echo "FAIL $1"; fail=$((fail+1)); }
t() { if eval "$2"; then ok "$1"; else no "$1"; fi; }
mkdir -p "$T/bin" "$T/tools" "$T/rv" "$T/st"
cp "$D/tools/route-merge-green-prs" "$D/tools/gh_limit.py" "$D/tools/atomic_write.py" "$D/tools/board_repo.py" "$D/tools/card_blocked.py" "$D/tools/reddit_hold.py" "$D/tools/merge_lock.py" "$D/tools/refresh_slot.py" "$D/tools/ci_state.py" "$D/tools/pin_word.py" "$D/tools/merge_batch_tokens.py" "$D/tools/merge_batch_sweep.py" "$D/tools/split_followups.py" "$D/tools/merge_priority.py" "$D/tools/merge_batch_bisect.py" "$D/tools/atomic_write.py" "$T/tools/"
cat >"$T/bin/gh" <<EOF
#!/bin/bash
echo "\$*" >>"$T/gh.log"
case "\$1 \$2" in
  "pr list") cat "$T/list.json" ;;
  "api --method") h=\${4##*...}; cat "$T/behind.\$h" 2>/dev/null || echo 0 ;;
  "pr update-branch") exit 0 ;;
  "pr merge") exit 0 ;;
  *) exit 1 ;;
esac
EOF
printf '#!/bin/sh\nexit 0\n' >"$T/bin/ok"
cp "$T/bin/ok" "$T/bin/secretary"; cp "$T/bin/ok" "$T/bin/board"; cp "$T/bin/ok" "$T/bin/accept"
printf '#!/bin/sh\n[ "$1" = --dry-run ] || echo "merge $*" >>"%s/merge.log"\nexit 0\n' "$T" >"$T/bin/self-merge"
printf '#!/bin/sh\necho "[]"\n' >"$T/bin/route-prs"
chmod +x "$T/bin/"*
export PATH=$T/bin:$PATH PR_REPO=o/p REVIEW_DIR=$T/rv STATE_DIR=$T/st GH_LIMIT_DIR=$T/gl XDG_STATE_HOME=$T/xdg  # #1363: test-only merge lock
export SECRETARY=$T/bin/secretary BOARD=$T/bin/board ACCEPT_CMD=$T/bin/accept
export SELF_MERGE_CMD=$T/bin/self-merge ROUTE_PRS_CMD=$T/bin/route-prs
export REFRESH_CAP=2  # train cases test refreshes; default 0 is in test_route_merge_green_prs (#1583)
export ROUTE_REVIEW=off  # #1931: never start the real reviewer
printf 'REPO=o/cards\n' >"$T/board.env"; export BOARD_CONFIG=$T/board.env
unset PUBLIC_REPO
SW=$T/tools/route-merge-green-prs
hd() { printf '%040d' "$1"; }
# list N...: open PRs, green CI, head = PR number zero-padded;
# a PR in $PEND has a running check
list() {
  python3 -I - "$T/list.json" "${PEND:-0}" "$@" <<'PY'
import json, sys
out, pend, nums = sys.argv[1], sys.argv[2], sys.argv[3:]
rows = []
for n in nums:
    st = "IN_PROGRESS" if n == pend else "COMPLETED"
    rows.append({"number": int(n), "headRefName": f"claude3/{n}-x", "headRefOid": "%040d" % int(n),
                 "isDraft": False, "mergeable": "MERGEABLE", "mergeStateStatus": "CLEAN",
                 "statusCheckRollup": [{"__typename": "CheckRun", "status": st, "conclusion": "SUCCESS"}]})
json.dump(rows, open(out, "w"))
PY
}
behind() { echo "$2" >"$T/behind.$(hd "$1")"; }
go() { : >"$T/gh.log"; : >"$T/merge.log"; out=$("$SW" 2>&1); rc=$?; }
upd() { grep -c '^pr update-branch' "$T/gh.log"; }

# tick 1: 21, 22, 23 all behind main
PEND=0 list 21 22 23; behind 21 1; behind 22 1; behind 23 1; go
t "tick 1: ok exit" '[ $rc = 0 ]'
t "tick 1: only one PR updated" '[ "$(upd)" = 1 ]'
t "tick 1: the lowest number" 'grep -qx "pr update-branch 21 -R o/p" "$T/gh.log"'
t "tick 1: others wait, name the train PR" 'grep -q "PR 22 (#22, claude3): behind main, waits for the refresh slot (held by PR 21" <<<"$out" && grep -q "PR 23 (#23, claude3): behind main, waits for the refresh slot (held by PR 21" <<<"$out"'
t "tick 1: nothing merged" '! grep -q merge "$T/merge.log"'
# tick 2: 21 updated, CI pending; 22 and 23 still behind
behind 21 0; PEND=21 list 21 22 23; go
t "tick 2: no update while the train PR runs CI" '[ "$(upd)" = 0 ]'
t "tick 2: still waiting" 'grep -q "PR 22 (#22, claude3): behind main, waits for the refresh slot (held by PR 21" <<<"$out"'
# tick 3: 21 green, not behind: it merges; 22 and 23 still wait (21 still open in this tick's list)
PEND=0 list 21 22 23; go
t "tick 3: PR 21 merged" 'grep -q -- "--saved-review 21" "$T/merge.log"'
t "tick 3: no update while 21 is open" '[ "$(upd)" = 0 ]'
# tick 4: 21 gone, main moved for 22 and 23: only 22 updated
behind 22 2; behind 23 2; PEND=0 list 22 23; go
t "tick 4: 22 updated, 23 waits" 'grep -qx "pr update-branch 22 -R o/p" "$T/gh.log" && [ "$(upd)" = 1 ] && grep -q "PR 23 (#23, claude3): behind main, waits for the refresh slot (held by PR 22" <<<"$out"'
behind 22 0; PEND=22 list 22 23; go
t "tick 5: 22 running CI, 23 waits" '[ "$(upd)" = 0 ]'
PEND=0 list 22 23; go
t "tick 6: 22 merged" 'grep -q -- "--saved-review 22" "$T/merge.log"'
behind 23 3; PEND=0 list 23; go
t "tick 7: 23 updated" 'grep -qx "pr update-branch 23 -R o/p" "$T/gh.log"'
behind 23 0; PEND=0 list 23; go
t "tick 8: 23 merged: three PRs merged with no manual refresh" 'grep -q -- "--saved-review 23" "$T/merge.log"'

# a train PR that went red (or vanished) frees the train
rm -rf "$T/st/"*
PEND=0 list 31 32; behind 31 1; behind 32 1; go
python3 -I - "$T/list.json" <<'PY'
import json, sys
p = sys.argv[1]; rows = json.load(open(p))
rows[0]["headRefOid"] = "f" * 40  # the update made a new head
rows[0]["statusCheckRollup"][0]["conclusion"] = "FAILURE"
json.dump(rows, open(p, "w"))
PY
behind 31 0; go
t "red train PR: next PR is updated" 'grep -qx "pr update-branch 32 -R o/p" "$T/gh.log"'
# expiry
python3 -I - "$T/st/merge-sweep.json" <<'PY'
import json, sys
p = sys.argv[1]; d = json.load(open(p)); d["refresh"] = {"pr": "33", "head_before": "x", "head_after": "", "at": 1}
json.dump(d, open(p, "w"))
PY
PEND=33 list 33 34; behind 34 1; go
t "stale train claim (older than 90 min) is ignored" 'grep -qx "pr update-branch 34 -R o/p" "$T/gh.log"'

echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
