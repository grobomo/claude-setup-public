#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# #1500: while the refresh slot is held, a PR the list call already
# marks BEHIND gets no per-PR calls; one log line counts them.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
mkdir -p "$T/bin" "$T/rv" "$T/st"
H=$(printf '%040d' 7)
python3 - "$T/list.json" "$H" <<'PY'
import json, sys
p = lambda n: {"number": n, "headRefName": f"claude2/{n}-x",
               "headRefOid": sys.argv[2], "isDraft": False,
               "mergeStateStatus": "BEHIND", "mergeable": "MERGEABLE",
               "statusCheckRollup": [{"status": "COMPLETED",
                                      "conclusion": "SUCCESS"}]}
prs = [p(n) for n in (5, 6, 7, 8)]
prs[0]["statusCheckRollup"] = [{"status": "IN_PROGRESS"}]  # holder
json.dump(prs, open(sys.argv[1], "w"))
PY
cat >"$T/bin/gh" <<G
#!/bin/sh
echo "\$*" >>"$T/gh.log"
case "\$1 \$2" in "pr list") cat "$T/list.json" ;; *) echo '[]' ;; esac
G
printf '#!/bin/sh\necho "$*" >>%s/route.log\necho "[]"\n' "$T" >"$T/bin/route"
printf '#!/bin/sh\necho "[]"\n' >"$T/bin/board"
chmod +x "$T/bin/"*
export PATH=$T/bin:$PATH GH=$T/bin/gh BOARD=$T/bin/board
export ROUTE_PRS_CMD=$T/bin/route SECRETARY=/bin/true
export PR_REPO=o/p REVIEW_DIR=$T/rv STATE_DIR=$T/st XDG_STATE_HOME=$T/x
SW=$D/tools/route-merge-green-prs
# PR 5 holds the slot, its new CI runs (head_after = H, pending)
slot() { printf '{"refresh":{"pr":"5","head_before":"x","head_after":"%s","at":%s}}' "$H" "$(date +%s)" >"$T/st/merge-sweep.json"; }
# per-PR calls only: list, blockers (#2541: one labels=blocked api call) and flakes run once per sweep
calls() { grep -cvE "^pr list|^issue list|^repo view|actions/runs|labels=blocked" "$T/gh.log" || true; }
slot; : >"$T/gh.log"; out=$("$SW" 2>&1)
t "slot held: 3 behind PRs, 0 per-PR gh calls" '[ "$(calls)" = 0 ]'
t "slot held: no route-prs calls" '[ ! -s "$T/route.log" ]'
t "slot held: one skip line" '[ "$(grep -c "sweep: 3 PRs wait for the refresh slot (skipped)" <<<"$out")" = 1 ]'
t "slot held: holder PR 5 still handled" 'grep -q "PR 5 (#5" <<<"$out"'
# slot free: no PR is skipped, the oldest gets handled as before
rm -f "$T/st/merge-sweep.json"; : >"$T/gh.log"; out=$("$SW" 2>&1)
t "slot free: no skip line" '! grep -q "wait for the refresh slot (skipped)" <<<"$out"'
t "slot free: behind PRs make per-PR calls" '[ "$(calls)" -gt 0 ]'
t "slot free: every PR handled" '[ "$(grep -c "PR [5-8] (#" <<<"$out")" = 4 ]'
echo "pass $pass fail $fail"
[ "$fail" = 0 ]
