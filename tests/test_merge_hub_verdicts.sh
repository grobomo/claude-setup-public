#!/bin/bash
# shellcheck disable=SC2016,SC2034,SC2119,SC2120,SC2317  # checks are eval strings
# #1866: the router on hub verdicts (review switch). Fixture = the old test.
# protected-path checker (+ CODEOWNERS) run from a temp tools/ copy,
# so green / pending / DIRTY / protected / review cases go through
# the same gates a worker's self-merge uses.
set -u
export HUB_AGENT_TOKEN=merger  # test-mode hub: the token names the agent (#2649)
export FILES_GIT_REMOTE=off  # #1587: these cases use the fake gh compare
export REVIEW_GATE=block  # old cases; #948 block unsets it
unset PUBLIC_REPO  # #777: the caller's PUBLIC_REPO beats board.env in the sweep
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
ok() { echo "ok   $1"; pass=$((pass+1)); }
no() { echo "FAIL $1"; fail=$((fail+1)); }
t() { if eval "$2"; then ok "$1"; else no "$1"; fi; }
H=0123456789abcdef0123456789abcdef01234567
H2=fedcba9876543210fedcba9876543210fedcba98
mkdir -p "$T/bin" "$T/tools" "$T/.github" "$T/rv" "$T/st"
cp "$D/tools/route-merge-green-prs" "$D/tools/self-merge-pr" \
  "$D/tools/check-protected-paths" "$D/tools/gh_limit.py" "$D/tools/atomic_write.py" \
  "$D/tools/merge_lock.py" "$D/tools/refresh_slot.py" "$D/tools/ci_state.py" "$D/tools/pin_word.py" "$D/tools/merge_batch_tokens.py" "$D/tools/merge_batch_sweep.py" "$D/tools/split_followups.py" "$D/tools/merge_priority.py" "$D/tools/merge_batch_bisect.py" "$D/tools/atomic_write.py" "$D/tools/board_repo.py" "$D/tools/card_blocked.py" "$D/tools/reddit_hold.py" "$T/tools/"
cp "$D/.github/CODEOWNERS" "$T/.github/"
# review-worker-pr must never run: the sweep reads saved reviews
printf '#!/bin/sh\necho ran >>"%s/review.ran"\nexit 2\n' "$T" >"$T/tools/review-worker-pr"
cat >"$T/bin/gh" <<EOF
#!/bin/bash
echo "\$*" >>"$T/gh.log"
case "\$*" in "api repos/"*"/labels?per_page=100") cat "$T/labels.json" 2>/dev/null || echo '[]'; exit 0 ;; *"issues?labels=blocked&"*) echo '[]'; exit 0 ;; esac  # #2541
case "\$1 \$2" in
  "pr list") case "\$*" in *"state merged"*) cat "$T/merged.json" 2>/dev/null || echo '[]' ;; *) cat "$T/list.json" ;; esac ;;
  "pr view") case "\$*" in *"json files"*) cat "$T/prfiles.txt" 2>/dev/null ;; *"json comments"*) cat "$T/ok.json" ;; *"json body") cat "$T/body.json" ;; *comments*) cat "$T/comments.json" ;; *) cat "$T/view.json" ;; esac ;;
  "issue list") cat "$T/issues.json" ;;
  "api --paginate") case "\$4" in *check-runs*) cat "$T/runs.json" ;; *) cat "$T/files.json" ;; esac ;;
  "api repos/"*/status) echo '{"state":"pending","statuses":[]}' ;;
  "api repos/"*/pulls/[0-9]*) cat "$T/view.json" ;;
  "api --method") case "\$*" in *".files[]"*) case "\$*" in *compare/main...*) cat "$T/prf" ;; *) cat "$T/mainf" ;; esac; exit 0 ;; *"/reviews"*) cat "$T/rev.count" 2>/dev/null || echo 0; exit 0 ;; esac; if [ -e "$T/behind.rc" ]; then exit 1; fi; cat "$T/behind" 2>/dev/null || echo 0 ;;
  "pr update-branch") exit "\${UPD_RC:-0}" ;;
  "pr merge") exit 0 ;;
  "pr close") [ -e "$T/close.rc" ] && exit 1; exit 0 ;;
  "api repos/"*/compare/main...*) echo "abc1234def5678abc1234def5678abc1234def56" ;;
  *) exit 1 ;;
esac
EOF
printf '#!/bin/sh\necho "$*" >>"%s/say.log"\nexit "${SAY_RC:-0}"\n' "$T" >"$T/bin/secretary"
cat >"$T/bin/board" <<EOF
#!/bin/sh
echo "\$*" >>"$T/board.log"
[ "\$3" = --test ] && cp "\$4" "$T/steps.txt"
[ "\$1" = add ] && [ "\$4" = -F ] && cp "\$5" "$T/mstep.txt"
[ "\$1" = cards-json ] && cat "$T/cards.json"
exit "\${BOARD_RC:-0}"
EOF
chmod +x "$T/bin/"* "$T/tools/"*
export PATH=$T/bin:$PATH PR_REPO=o/p REVIEW_DIR=$T/rv STATE_DIR=$T/st
export GH_LIMIT_DIR=$T/gl
export REFRESH_CAP=2  # old slot cases; #1583 block tests default 0
export XDG_STATE_HOME=$T/xdg  # #1363: test-only merge lock
LOCK=$T/xdg/claude-setup/merge.lock
# the card repo (board.env REPO) differs from the PR repo (PR_REPO above)
printf 'REPO=o/cards\n' >"$T/board.env"; export BOARD_CONFIG=$T/board.env
export SECRETARY=$T/bin/secretary BOARD=$T/bin/board
printf '#!/bin/sh\necho "$*" >>"%s/acc.log"\necho "accept: wiki/decisions/0099-x.md: accepted on merge of PR $1"\n' "$T" >"$T/bin/accept"
chmod +x "$T/bin/accept"
export ACCEPT_CMD=$T/bin/accept
SW=$T/tools/route-merge-green-prs
# #791: fake route-prs; RP_JSON is its reply, RP_RC its exit code
printf '#!/bin/sh\necho "$*" >>"%s/rp.log"\n[ -n "$RP_JSON" ] && printf "%%s\\n" "$RP_JSON"\nexit "${RP_RC:-0}"\n' "$T" >"$T/bin/route-prs"
chmod +x "$T/bin/route-prs"
export ROUTE_PRS_CMD=$T/bin/route-prs
# #1441: fake rerun-network-flakes; counts calls in flk.log, prints
# its lines only when flk.say exists (a quiet pass logs nothing)
printf '#!/bin/sh\necho x >>"%s/flk.log"\n[ -e "%s/flk.say" ] || exit 0\necho "rerun: run 9 b ci (build)"\necho "real: run 8 b ci: unit: boom"\n' "$T" "$T" >"$T/bin/flk"
chmod +x "$T/bin/flk"; export RERUN_FLAKES_CMD=$T/bin/flk
export RP_JSON='[{"number":12,"changes":false}]'

# pr LIST_EXTRA: one open PR 12 on claude3/324-x, head $HD
pr() {
  echo '[{"number":12,"headRefName":"claude3/324-x","headRefOid":"'"$HD"'","isDraft":false,"mergeable":"MERGEABLE","mergeStateStatus":"CLEAN","statusCheckRollup":[{"__typename":"CheckRun","status":"COMPLETED","conclusion":"SUCCESS"}]'"${1:-}"'}]' >"$T/list.json"
  echo '{"title":"#324 x","state":"open","draft":false,"head":{"ref":"claude3/324-x","sha":"'"$HD"'"}}' >"$T/view.json"
}
# ci CONCLUSION: one REST check-runs page for the head (#1374)
ci() { echo '[{"check_runs":[{"name":"tests","status":"completed","conclusion":"'"$1"'"}]}]' >"$T/runs.json"; }
review() { printf '[auto-review] %s (PR 12, head %s)\n' "$1" "${HD:0:7}" >"$T/rv/pr-12-${HD:0:12}-e3b0c442.md"; }
reset() {
  rm -f "$T/merged.json" "$T/behind" "$T/behind.rc" "$T"/*.log "$T/review.ran" "$T/body.json" "$T/comments.json" "$T/steps.txt" "$T/rv/"*; rm -rf "$T/st/"*
  HD=$H; pr
  ci success
  echo '[[{"filename":"tools/new-tool"}]]' >"$T/files.json"
  review no-blocking-findings
  echo '{"comments":[],"reviews":[]}' >"$T/comments.json"
  hubreset  # each case starts with an empty hub
}
# no per-PR key in the state (blockers_at is the throttle stamp, #690)
nopr() { python3 -I -c 'import json,sys;d=json.load(open(sys.argv[1]));d.pop("blockers_at",0);d.pop("flakes_at",0);d.pop("cursor",0);d.pop("heal_at",0);d.pop("healed",0);sys.exit(1 if d else 0)' "$T/st/merge-sweep.json"; }
go() { out=$("$SW" "$@" 2>&1); rc=$?; }
merged() { grep -q '^pr merge' "$T/gh.log" 2>/dev/null; }
says() { [ "$( { wc -l <"$T/say.log"; } 2>/dev/null || echo 0)" -eq "$1" ]; }

# the switch and the hub reader live under modules/ next to tools/
mkdir -p "$T/modules"
cp -r "$D/modules/cutover" "$D/modules/phase5" "$D/modules/hub" "$T/modules/"
export STATE_DIR=$T/st HUB_SOCKET=$T/hub.sock
mkdir -p "$T/hubdir"
python3 "$D/modules/hub/stub/hub-stub.py" --socket "$HUB_SOCKET" --test-mode >"$T/hub.log" 2>&1 &
HUBPID=$!
trap 'kill $HUBPID 2>/dev/null; rm -rf "$T"' EXIT
python3 -I "$D/tests/harness/waitsock.py" "$HUB_SOCKET" || { echo "no hub stub"; exit 77; }
verdict() { python3 -I -c '
import sys; sys.path.insert(0, sys.argv[4])
import hubclient
print(hubclient.call(sys.argv[1], "POST", "/verdicts", {"sha": sys.argv[2], "verdict": sys.argv[3]})[0])
' "$HUB_SOCKET" "$1" "$2" "$D/tests/harness" >/dev/null; }
hubreset() { python3 -I -c '
import sys; sys.path.insert(0, sys.argv[2])
import hubclient
hubclient.call(sys.argv[1], "POST", "/_test/reset", {})
' "$HUB_SOCKET" "$D/tests/harness"; }
word() { mkdir -p "$T/st/cutover"; printf '%s\n' "$1" >"$T/st/cutover/review"; }
# reset() wipes $T/st: set the word after it

# 1. old (and no word at all): hub is never asked, merged as before
reset; go
t "no switch file = old: merged" 'merged'
reset; word old; verdict "$H" reject; go
t "old: a hub reject changes nothing" 'merged'

# 2. new: only an ok verdict for THIS head sha merges
reset; word new; go
t "new, no verdict: not merged, says waiting" '! merged && grep -q "waiting for a hub verdict ok" <<<"$out"'
reset; word new; verdict "$H2" approve; go
t "new, approve for ANOTHER sha: not merged" '! merged'
reset; word new; verdict "$H" reject; go
t "new, reject for this sha: not merged" '! merged'
reset; word new; verdict "$H" approve; go
t "new, approve for this sha: merged" 'merged && grep -q "all gates passed, merged" <<<"$out"'
reset; word new; verdict "$H" approve; review blocking; go
t "new + ok but a sweep gate says no: not merged" '! merged'
reset; word retired; verdict "$H" approve; go
t "retired acts like new: ok merges" 'merged'
reset; word new; verdict "$H" approve; HUB_SOCKET=$T/dead.sock go
t "new, hub down: fails closed" '! merged'
reset; word new; verdict "$H" approve; mv "$T/modules/phase5/merge_hub.py" "$T/mh.bak"; go
t "new, hub reader missing: not merged" '! merged && grep -q "hub reader is missing" <<<"$out"'
mv "$T/mh.bak" "$T/modules/phase5/merge_hub.py"

# 3. shadow: merges like old; --dry-run writes the ledger line
reset; word shadow; go
t "shadow, no verdict: merged like old" 'merged'
reset; word shadow; verdict "$H" approve; go --dry-run
t "shadow dry-run, agree: match row, no merge" '! merged && grep -q "shadow merge row: match" <<<"$out" && grep -q "\"class\": \"match\"" "$T/st/cutover/shadow-merge.jsonl"'
reset; word shadow; go --dry-run
t "shadow dry-run, hub silent: missing row" 'grep -q "shadow merge row: missing" <<<"$out"'
reset; word shadow; verdict "$H" approve; review blocking; go --dry-run
t "shadow dry-run, hub ok, gates refuse: unsafe row" 'grep -q "shadow merge row: unsafe" <<<"$out"'
reset; word old; go --dry-run
t "old dry-run: no ledger line" '[ ! -e "$T/st/cutover/shadow-merge.jsonl" ]'

# the reader keeps its own sha check (a hub that returns other rows)
t "reader ignores a row for another sha" 'python3 -I -c "
import importlib.util,sys
sp=importlib.util.spec_from_file_location(\"m\",sys.argv[1]); m=importlib.util.module_from_spec(sp); sp.loader.exec_module(m)
v=[{\"sha\":\"old\",\"verdict\":\"approve\",\"at\":9}]
sys.exit(0 if m.newest_answer(v,\"new\") is None and m.newest_answer(v,\"old\")==\"ok\" else 1)
" "$D/modules/phase5/merge_hub.py"'

# a hub that answers garbage: closed, and the sweep still merges (shadow)
cat >"$T/garbage-hub.py" <<'PYE'
import socket, sys
s = socket.socket(socket.AF_UNIX); s.bind(sys.argv[1]); s.listen(5)
while True:
    c, _ = s.accept()
    try:
        c.recv(4096); c.sendall(b"garbage\r\n\r\n")
    except OSError:
        pass
    c.close()
PYE
python3 -I "$T/garbage-hub.py" "$T/bad.sock" & BADPID=$!
python3 -I "$D/tests/harness/waitsock.py" "$T/bad.sock"
t "garbage reply: hub_ok is False, no raise" 'python3 -I -c "
import importlib.util,sys
sp=importlib.util.spec_from_file_location(\"m\",sys.argv[1]); m=importlib.util.module_from_spec(sp); sp.loader.exec_module(m)
sys.exit(0 if m.hub_ok(\"abc\", sys.argv[2]) is False else 1)
" "$D/modules/phase5/merge_hub.py" "$T/bad.sock"'
reset; word shadow; HUB_SOCKET=$T/bad.sock go
t "shadow, hub sends garbage: sweep still merges" 'merged'
kill $BADPID 2>/dev/null

echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
