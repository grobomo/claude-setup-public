#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# Tests for tools/route-merge-green-prs (#324): the manager's merge
# sweep. Fake gh, secretary and board; the REAL self-merge-pr and
# protected-path checker (+ CODEOWNERS) run from a temp tools/ copy,
# so green / pending / DIRTY / protected / review cases go through
# the same gates a worker's self-merge uses.
set -u
export FILES_GIT_REMOTE=off  # #1587: these cases use the fake gh compare
export REVIEW_GATE=block  # old cases; #948 block unsets it
export PAIN_CMD=true  # #2054: secretary raises pain (#1989); no real call
export ROUTE_NO_SYSTEMD_RUN=1  # #2048: tests never start real units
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
  "$D/tools/merge_lock.py" "$D/tools/refresh_slot.py" "$D/tools/merge_batch_tokens.py" "$D/tools/merge_batch_sweep.py" "$D/tools/merge_priority.py" "$D/tools/merge_batch_bisect.py" "$D/tools/atomic_write.py" "$D/tools/board_repo.py" "$D/tools/card_blocked.py" "$D/tools/reddit_hold.py" "$T/tools/"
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
  "api --method") case "\$*" in *".files[]"*) case "\$*" in *compare/main...*) cat "$T/prf" ;; *) cat "$T/mainf" ;; esac; exit 0 ;; *"/reviews"*) [ -e "$T/rev.rc" ] && exit 1; cat "$T/rev.count" 2>/dev/null || echo 0; exit 0 ;; esac; if [ -e "$T/behind.rc" ]; then exit 1; fi; cat "$T/behind" 2>/dev/null || echo 0 ;;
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
[ "\$1" = add ] && [ -n "\${BOARD_ERR:-}" ] && echo "\$BOARD_ERR" >&2
[ "\$1" = verify ] && [ -n "\${BOARD_VERR:-}" ] && printf '%b' "\$BOARD_VERR" >&2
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
}
# no per-PR key in the state (blockers_at is the throttle stamp, #690)
nopr() { python3 -I -c 'import json,sys;d=json.load(open(sys.argv[1]));d.pop("blockers_at",0);d.pop("flakes_at",0);d.pop("cursor",0);d.pop("heal_at",0);d.pop("steps_scan_at",0);d.pop("healed",0);sys.exit(1 if d else 0)' "$T/st/merge-sweep.json"; }
go() { out=$("$SW" "$@" 2>&1); rc=$?; }
merged() { grep -q '^pr merge' "$T/gh.log" 2>/dev/null; }
says() { [ "$( { wc -l <"$T/say.log"; } 2>/dev/null || echo 0)" -eq "$1" ]; }

reset; go
t "green: exit 0, merged" '[ $rc = 0 ] && merged'
t "green: squash, head pinned" 'grep -qx "pr merge 12 -R o/p --squash --match-head-commit $H" "$T/gh.log"'
t "green, no body: still verify, --no-test" 'grep -q "^verify 324 --no-test " "$T/board.log"'
t "green, no body: secretary alert queued" 'grep -q "^add-local alert #324 merged, needs test steps " "$T/say.log"'
t "green: plain log line" 'grep -q "merge-sweep: PR 12 (#324, claude3): all gates passed, merged" <<<"$out"'
t "#765 green: decisions accept step ran for PR 12" 'grep -qx "12 -R o/p" "$T/acc.log" && grep -q "PR 12 (#324, claude3): accept: wiki/decisions/0099-x.md: accepted" <<<"$out"'
t "green: no review run, no comment" '[ ! -e "$T/review.ran" ] && ! grep -q "^say " "$T/say.log"'

# #1281: main moved after the PR's CI ran -> update the branch, no merge
reset; echo 3 >"$T/behind"; go
t "#1281 behind main: no merge" '[ $rc = 0 ] && ! merged'
t "#1281 behind main: update-branch called" 'grep -qx "pr update-branch 12 -R o/p" "$T/gh.log"'
t "#1281 behind main: compare against main" 'grep -q "repos/o/p/compare/main...$H" "$T/gh.log"'
t "#1281 behind main: no verify, says why" '! grep -q "^verify" "$T/board.log" 2>/dev/null && grep -q "main moved (3 commits)" <<<"$out"'
reset; echo 3 >"$T/behind"; go --dry-run
t "#1281 behind main, dry run: no update-branch, no merge" '! merged && ! grep -q update-branch "$T/gh.log" && grep -q "would update the branch" <<<"$out"'
reset; echo 3 >"$T/behind"; review blocking; go
t "#1281 behind but a gate says no: no update-branch" '! merged && ! grep -q update-branch "$T/gh.log"'
reset; touch "$T/behind.rc"; go
t "#1281 compare unreadable: no merge, no update" '! merged && ! grep -q update-branch "$T/gh.log" && grep -q "cannot tell if main moved" <<<"$out"'
reset; echo 3 >"$T/behind"; UPD_RC=1 go
t "#1281 update-branch fails: no merge, says so" '! merged && grep -q "update-branch failed" <<<"$out"'
reset; echo 0 >"$T/behind"; go
t "#1281 main unchanged: merged, no update" 'merged && ! grep -q update-branch "$T/gh.log"'

# #451: PR body with a How to test section -> board verify --test
reset
echo '{"body":"## Plan\nx\n\n## How to test\n\nRun:\n  tools/foo\n\n### Detail\nsee out\n\n## Diff\nstat"}' >"$T/body.json"
go
t "body section: verify --test, no --no-test" 'grep -q "^verify 324 --test " "$T/board.log" && ! grep -q -- --no-test "$T/board.log"'
t "body section: steps are the section only" 'grep -q "tools/foo" "$T/steps.txt" && grep -q "### Detail" "$T/steps.txt" && ! grep -q "stat" "$T/steps.txt" && ! grep -q "Plan" "$T/steps.txt"'
t "body section: no alert" '! grep -q add-local "$T/say.log" 2>/dev/null'
reset; echo '{"body":"## How to test\n\n"}' >"$T/body.json"; go
t "empty section counts as missing" 'grep -q "^verify 324 --no-test " "$T/board.log" && grep -q add-local "$T/say.log"'

# #911: a body line "#909 ..." is text, not a heading
reset
echo '{"body":"## How to test\n\nfirst\n#909 must deploy first\nlast\n\n## Diff\nstat"}' >"$T/body.json"; go
t "#911 test section keeps a #123 line" 'grep -q "^#909 must deploy first" "$T/steps.txt" && grep -q "^last" "$T/steps.txt" && ! grep -q "stat" "$T/steps.txt"'
reset; echo '{"body":"## Needs the manager\n\nstep one\n#909 first\nstep two\n\n## Diff\nstat"}' >"$T/body.json"; echo '[]' >"$T/issues.json"; go
t "#911 manager section keeps a #123 line" 'grep -q "^add Queued Manager step" "$T/board.log" && grep -q "^#909 first" "$T/mstep.txt" && grep -q "^step two" "$T/mstep.txt" && ! grep -q "stat" "$T/mstep.txt"'

# #803: worker PR titled "(part of #N)": merged, card not verified
reset; sed -i 's|"number":12,|"number":12,"title":"#324 Part one (part of #324)",|' "$T/list.json"; go
t "#803 worker (part of #N): merged, no verify, note" 'merged && ! grep -q "^verify" "$T/board.log" 2>/dev/null && grep -q "PR 12 (#324, claude3): merged; no card verified (part of #324: the card stays open)" <<<"$out"'
reset; sed -i 's|"number":12,|"number":12,"title":"#324 Part one (PR 1 of 2)",|' "$T/list.json"; go
t "#1756 worker (PR 1 of 2): merged, no verify, note" 'merged && ! grep -q "^verify" "$T/board.log" 2>/dev/null && grep -q "PR 1 of 2: #324 stays open" <<<"$out"'
reset; sed -i 's|"number":12,|"number":12,"title":"#324 Whole card",|' "$T/list.json"; go
t "#803 worker plain title: merged and verified" 'merged && grep -q "^verify 324 " "$T/board.log"'

# #1099: after a merge the sweep runs steps-to-pending --pr N (after verify);
# not when nothing merged
printf '#!/bin/sh\necho "$*" >>"%s/sp.log"\n[ "$STEPS_RC" ] && exit "$STEPS_RC"\ncase "$*" in --scan*) [ "$SCAN_SAY" ] && echo "#2058: moved"; exit 0;; esac\necho "#324: has steps, moved"\n' "$T" >"$T/bin/steps-to-pending"
chmod +x "$T/bin/steps-to-pending"; export STEPS_PENDING_CMD=$T/bin/steps-to-pending  # stays set: the #2079 hourly scan calls it
reset; rm -f "$T/sp.log"; go
t "#1099 merged: steps-to-pending --pr 12 -R o/p" 'merged && grep -qx -- "--pr 12 -R o/p" "$T/sp.log" && grep -q "PR 12 (#324, claude3): #324: has steps, moved" <<<"$out"'
reset; rm -f "$T/sp.log"; go --dry-run
t "#1099 dry run: no steps-to-pending" '[ ! -e "$T/sp.log" ]'
reset; rm -f "$T/sp.log"; STEPS_RC=2 go
t "#1099 helper fails: merge still counts, logged" 'merged && grep -q "steps-to-pending failed (rc 2)" <<<"$out"'

# #911: "Needs the manager" section -> one manager card after merge
MB='{"body":"## Plan\nx\n\n## Needs the manager\n\nApply the patch below.\n\n### Patch\nYAML\n\n## How to test\n\nstep"}'
reset; echo "$MB" >"$T/body.json"; echo '[]' >"$T/issues.json"; go
t "#911 section: one card, manager label, -F body" 'grep -q "^add Queued Manager step from PR 12: " "$T/board.log" && grep -q -- "--label manager" "$T/board.log" && [ "$(grep -c "^add Queued" "$T/board.log")" = 1 ]'
t "#911 section: merged, log line" 'merged && grep -q "manager step card opened" <<<"$out"'
reset; echo "$MB" >"$T/body.json"
echo '[{"title":"Manager step from PR 12: "}]' >"$T/issues.json"; go
t "#911 card already open: none added" 'merged && ! grep -q "^add Queued" "$T/board.log" && grep -q "already open" <<<"$out"'
reset; echo "$MB" >"$T/body.json"; echo '[{"title":"Manager step from PR 12: other"}]' >"$T/issues.json"; go
t "#911 other title open: card added" 'grep -q "^add Queued" "$T/board.log"'
reset; echo '{"body":"## Plan\nx\n\n## How to test\n\nstep"}' >"$T/body.json"; echo '[]' >"$T/issues.json"; go
t "#911 no section: no card" 'merged && ! grep -q "^add " "$T/board.log"'
reset; echo "$MB" >"$T/body.json"; echo '[]' >"$T/issues.json"; review changes; go
t "#911 merge refused: no card" '! merged && ! grep -q "^add " "$T/board.log" 2>/dev/null'
reset; echo '{"body":"## Plan\nx\n\n## Manager step (gsu)\n\nrun it\n\n## How to test\n\nstep"}' >"$T/body.json"; echo '[]' >"$T/issues.json"; go
t "#1961 Manager step heading: one card" '[ "$(grep -c "^add Queued" "$T/board.log")" = 1 ] && grep -q -- "--label manager" "$T/board.log"'
# #2354: a section that says Nothing/None opens no card
for W in "Nothing. One note: see PR" "None" "No manager step needed"; do
reset; echo '{"body":"## Needs the manager\n\n'"$W"'\n\n## Diff\nstat"}' >"$T/body.json"; echo '[]' >"$T/issues.json"; go
t "#2354 section '$W': no card, one log line" '! grep -q "^add Queued" "$T/board.log" 2>/dev/null && [ "$(grep -c "no card" <<<"$out")" = 1 ]'
done
reset; echo '{"body":"# Needs the manager\nx"}' >"$T/body.json"; echo '[]' >"$T/issues.json"; go
t "#911 one-hash heading: no card" '! grep -q "^add " "$T/board.log"'

reset; go --dry-run
t "dry run: no merge, no verify" '[ $rc = 0 ] && ! merged && [ ! -e "$T/board.log" ] && grep -q "would merge" <<<"$out"'

reset; pr ',"x":1'; sed -i 's/"COMPLETED","conclusion":"SUCCESS"/"IN_PROGRESS"/' "$T/list.json"; go
t "pending: no merge, no gate run" '[ $rc = 0 ] && ! merged && ! grep -qE "pr view|/pulls/12$" "$T/gh.log"'
t "pending: says so, no comment" 'grep -q "CI still running" <<<"$out" && says 0'

reset; sed -i 's/"CLEAN"/"DIRTY"/' "$T/list.json"; go
t "DIRTY: no merge, no comment" '! merged && says 0'
t "DIRTY: hands back to worker" 'grep -q "conflict, not merged; its worker rebases it" <<<"$out"'
reset; sed -i 's/"MERGEABLE"/"CONFLICTING"/' "$T/list.json"; go
t "CONFLICTING: no merge" '! merged && grep -q conflict <<<"$out"'

# #698: a conflict is only "its worker rebases it" if the router tracks the card
hb() { echo '{"time":1,"routes":'"$1"'}' >"$T/st/router-heartbeat.json"; }
reset; sed -i 's/"CLEAN"/"DIRTY"/' "$T/list.json"; hb '[{"card":324,"worker":"claude3","state":"running","pr":""}]'; go
t "conflict, routed: old message, no alert" 'grep -q "its worker rebases it" <<<"$out" && says 0'
reset; sed -i 's/"CLEAN"/"DIRTY"/' "$T/list.json"; hb '[{"card":999,"worker":"claude3","state":"running","pr":""}]'; go
t "conflict, no route: log line" '! merged && grep -q "conflict, no route: manager must unhold the card or close" <<<"$out" && ! grep -q "its worker rebases" <<<"$out"'
t "conflict, no route: one alert" 'says 1 && grep -q "add-local alert PR 12: conflict, no route" "$T/say.log"'
go
t "conflict, same head again: no second alert" 'says 1 && grep -q "already alerted" <<<"$out"'
HD=$H2; pr; sed -i 's/"CLEAN"/"DIRTY"/' "$T/list.json"; go
t "conflict, new head: alert again" 'says 2'
go --dry-run
t "conflict, no route, dry run: no alert" 'says 2'
reset; sed -i 's/"CLEAN"/"DIRTY"/' "$T/list.json"; echo '{bad' >"$T/st/router-heartbeat.json"; go
t "conflict, heartbeat unreadable: assume routed" 'says 0 && grep -q "its worker rebases it" <<<"$out"'
reset; sed -i 's/"CLEAN"/"DIRTY"/' "$T/list.json"; hb '[]'; SAY_RC=1 go
t "conflict, no route, alert fails: retried" 'says 1 && ! grep -q noroute "$T/st/merge-sweep.json"'
go; t "alert retry: tried again" 'says 2'
reset; sed -i 's/"CLEAN"/"DIRTY"/' "$T/list.json"; hb '[]'; go
echo '[]' >"$T/list.json"; go
t "closed PR: no-route key forgotten" '! grep -q noroute "$T/st/merge-sweep.json"'

reset; sed -i 's/"isDraft":false/"isDraft":true/' "$T/list.json"; go
t "draft: skipped" '! merged && grep -q "draft, skipped" <<<"$out" && says 0'

reset; echo '[[{"filename":"tools/hand-merge-pr"}]]' >"$T/files.json"; go
t "protected: no merge" '[ $rc = 0 ] && ! merged'
t "protected: one comment on the PR" 'says 1 && grep -q "^say --no-ask --as L4 router o/p#12 Merge sweep: not merged at commit ${H:0:7}: protected path: tools/hand-merge-pr" "$T/say.log"'
go
t "protected again, same head: no 2nd comment" 'says 1 && grep -q "already commented" <<<"$out"'
HD=$H2; pr; review no-blocking-findings; go
t "protected, new head: comments again" 'says 2 && ! merged'

reset; review changes; go
t "review blocking: no merge, comment" '! merged && says 1 && grep -q "self-review: changes" "$T/say.log"'
t "review blocking: no local path in comment" '! grep -q "$T" "$T/say.log"'
go; t "review blocking twice: one comment" 'says 1'
reset; review needs-main-review; go
t "needs-main-review: no merge" '! merged && says 1'
t "#606 needs-main-review: comment says how to approve" 'grep -q "the manager runs tools/approve-pr 12" "$T/say.log"'
reset; review needs-main-review
echo '{"comments":[{"author":{"login":"boss"},"body":"[L4 claude] Manager: OK (head '"${HD:0:7}"')"}]}' >"$T/comments.json"; go
t "#606 forged Manager OK comment: no merge" '! merged'
reset; review needs-main-review
echo "manager-ok #12 $HD" >"$T/rv/pr-12-${HD:0:12}.ok"; chmod 600 "$T/rv/pr-12-${HD:0:12}.ok"; go
t "#606 needs-main-review + approve-pr file: merged" 'merged && grep -q "all gates passed, merged" <<<"$out" && ! grep -q "not merged" "$T/say.log" 2>/dev/null'

# #1317: an older .ok of the PR -> the sweep asks carry-pr-ok first; the
# carried file then lets needs-main-review merge. Fake carry: writes it.
printf '#!/bin/sh\necho "$*" >>"%s/carry.log"\n[ "$CARRY_RC" = 0 ] && printf "manager-ok #12 %%s\\n" "$2" >"%s/rv/pr-12-$(echo "$2" | cut -c1-12).ok" && chmod 600 "%s/rv/pr-12-$(echo "$2" | cut -c1-12).ok" && echo "carry-pr-ok: PR 12: OK carried"\nexit "$CARRY_RC"\n' "$T" "$T" "$T" >"$T/bin/carry"
chmod +x "$T/bin/carry"; export CARRY_OK_CMD=$T/bin/carry
reset; rm -f "$T/carry.log"; review needs-main-review
echo "manager-ok #12 $H2" >"$T/rv/pr-12-${H2:0:12}.ok"; chmod 600 "$T/rv/pr-12-${H2:0:12}.ok"
CARRY_RC=0 go
t "#1317 old .ok carried: carry asked, merged" 'grep -q "^12 $HD$" "$T/carry.log" && grep -q "OK carried" <<<"$out" && merged'
reset; rm -f "$T/carry.log"; review needs-main-review
echo "manager-ok #12 $H2" >"$T/rv/pr-12-${H2:0:12}.ok"; chmod 600 "$T/rv/pr-12-${H2:0:12}.ok"
CARRY_RC=1 go
t "#1317 no carry: not merged (old behaviour)" '[ -s "$T/carry.log" ] && ! merged'
reset; rm -f "$T/carry.log" "$T/rv/"*.ok; review needs-main-review; CARRY_RC=0 go
t "#1317 no older .ok: carry not run" '[ ! -e "$T/carry.log" ]'
unset CARRY_OK_CMD

reset; rm -f "$T/rv/"*; go
t "no review yet: wait, no comment" '! merged && says 0 && grep -q "cannot decide yet" <<<"$out"'
t "no review yet: reviewer not run" '[ ! -e "$T/review.ran" ]'

reset; ci failure; go
t "red CI: no merge, one comment" '! merged && says 1'

reset; echo '[[{"filename":"tools/hand-merge-pr"}]]' >"$T/files.json"; SAY_RC=1 go
t "comment fails: retried next tick" 'says 1 && nopr'
go; t "comment retry: posted" 'says 2'

reset; echo '[[{"filename":"tools/hand-merge-pr"}]]' >"$T/files.json"; go
echo '[]' >"$T/list.json"; go
t "closed PR: forgotten from state" 'nopr'

reset; sed -i "s#claude3/324-x#feature/324-x#" "$T/list.json" "$T/view.json"; go
t "non-worker branch, no .ok: silent, not merged (#732)" '[ $rc = 0 ] && ! merged && [ -z "$out" ]'
reset; sed -i "s#claude3/324-x#claude3-324-x#" "$T/list.json" "$T/view.json"; go
t "no claudeN/ prefix: ignored (no OK)" '! merged && [ -z "$out" ]'

reset; touch "$T/st/STOP-ALL"; go
t "STOP-ALL: nothing" '[ $rc = 0 ] && [ ! -e "$T/gh.log" ]'
reset; echo oops >"$T/list.json"; go
t "gh list broken: exit 1" '[ $rc = 1 ] && ! merged'
reset; go extra; t "usage: exit 2" '[ $rc = 2 ] && ! merged'
reset; PR_REPO='bad repo' BOARD_CONFIG=/nonexistent go
t "bad repo: exit 2" '[ $rc = 2 ] && ! merged'

# #714: REPO (card repo) never picks the PR repo
printf 'REPO=o/cards\nPUBLIC_REPO=x/pub\n' >"$T/b714.env"
reset; PR_REPO='' REPO=other/board BOARD_CONFIG=$T/b714.env go --dry-run
t "#714 sweep lists PRs of PUBLIC_REPO" 'grep -q "^pr list -R x/pub " "$T/gh.log" && ! grep -q -- "-R other/board" "$T/gh.log"'

# #690: manager OK as a comment on a PR the router will not merge
okj() { # $1 comment body, $2 review body (or empty)
  rv='[]'; [ -n "${2:-}" ] && rv='[{"commit":{"oid":"'"$HD"'"},"body":"'"$2"'"}]'
  echo '{"commits":[{"oid":"'"$HD"'","committedDate":"2026-12-15T01:00:00Z"}],"comments":[{"createdAt":"2026-12-15T00:50:00Z","body":"Manager: OK"},{"createdAt":"2026-12-15T01:29:00Z","body":"'"$1"'"}],"reviews":'"$rv"'}' >"$T/ok.json"
}
reset; review needs-main-review; okj "Manager: OK, merge it"; go
t "OK comment, needs-main-review: one alert" '[ "$(grep -c "OK is a comment" "$T/say.log")" = 1 ] && grep -q "Run tools/approve-pr 12; the sweep then merges it" "$T/say.log"'
go; t "same head twice: still one alert" '[ "$(grep -c "OK is a comment" "$T/say.log")" = 1 ]'
HD=$H2; pr; review needs-main-review; okj "Manager: OK"; go
t "new head: alerts again" '[ "$(grep -c "OK is a comment" "$T/say.log")" = 2 ]'
reset; review needs-main-review; okj "Manager: OK" "Manager: OK, reviewed"; go
t "formal review OK: no alert" '! grep -q "OK is a comment" "$T/say.log"'
reset; review needs-main-review; okj "Manager: OK"; printf 'manager-ok #12 %s\n' "$HD" >"$T/rv/pr-12-${HD:0:12}.ok"; go
t "approve-pr file exists for head: no alert" '! grep -q "OK is a comment" "$T/say.log"'
reset; review needs-main-review; okj "looks fine, but not yet"; go
t "newest comment is not OK: no alert" '! grep -q "OK is a comment" "$T/say.log"'
reset; review needs-main-review; okj "Manager: OK"; sed -i 's/2026-12-15T01:29:00Z/2026-12-15T00:40:00Z/' "$T/ok.json"; go
t "OK older than head: no alert" '! grep -q "OK is a comment" "$T/say.log"'
reset; review changes; okj "Manager: OK"; go
t "plain blocking review: no alert" '! grep -q "OK is a comment" "$T/say.log"'
reset; rm -f "$T/rv/"*; echo "too big" >"$T/rv/pr-12-${HD:0:12}-e3b0c442.refused"; okj "Manager: OK"; go
t "auto-review refused: alert" '[ "$(grep -c "OK is a comment" "$T/say.log")" = 1 ]'
reset; okj "thanks"; rm -f "$T/rv/"*; echo "empty or too long fix" >"$T/rv/pr-12-${HD:0:12}-e3b0c442.refused"; go
t "#633 refused, no OK comment: one refused alert" '[ "$(grep -c "auto-review refused" "$T/say.log")" = 1 ] && grep -q "run tools/approve-pr 12" "$T/say.log" && ! merged'
go; t "#633 refused, same head: still one alert" '[ "$(grep -c "auto-review refused" "$T/say.log")" = 1 ]'
HD=$H2; pr; echo x >"$T/rv/pr-12-${HD:0:12}-e3b0c442.refused"; go; t "#633 refused, new head: alerts again" '[ "$(grep -c "auto-review refused" "$T/say.log")" = 2 ]'
reset; echo x >"$T/rv/pr-12-${HD:0:12}-e3b0c442.refused"; rm -f "$T/rv/"*.md; echo "manager-ok #12 $HD" >"$T/rv/pr-12-${HD:0:12}.ok"; go
t "#633 refused + approve-pr file: merged, no alert" 'merged && ! grep -q "auto-review refused" "$T/say.log"'
reset; rm -f "$T/rv/"*; echo x >"$T/rv/pr-12-${HD:0:12}-e3b0c442.refused"; okj "Manager: OK"; go
t "#633 refused + OK comment: only the OK alert" '[ "$(grep -c "OK is a comment" "$T/say.log")" = 1 ] && ! grep -q "auto-review refused" "$T/say.log"'
reset; rm -f "$T/rv/"*; echo x >"$T/rv/pr-12-${HD:0:12}-e3b0c442.refused"; go --dry-run
t "#633 dry run: no refused alert" '! grep -q "auto-review refused" "$T/say.log" 2>/dev/null'
reset; rm -f "$T/rv/"*; okj "Manager: OK"; go
t "no review, not refused: no alert" '! grep -q "OK is a comment" "$T/say.log"'
reset; review needs-main-review; okj "Manager: OK"; go --dry-run
t "dry run: no alert" '! grep -q "OK is a comment" "$T/say.log" 2>/dev/null'

reset; echo '[[{"filename":"tools/hand-merge-pr"}]]' >"$T/files.json"; okj "Manager: OK"; go
t "protected + OK comment: one alert" '[ "$(grep -c "OK is a comment" "$T/say.log")" = 1 ] && ! merged'
go; t "protected + OK, same head: still one alert" '[ "$(grep -c "OK is a comment" "$T/say.log")" = 1 ]'

# #690: Queued cards that wait for an open PR
reset; echo '[{"number":653,"status":"Queued"},{"number":700,"status":"Now"}]' >"$T/cards.json"
echo '[{"number":653,"body":"do it after #650 (PR 12)"},{"number":700,"body":"after #1 (PR 12)"},{"number":654,"body":"after #2 (PR 99)"}]' >"$T/issues.json"
sed -i 's/"MERGEABLE"/"CONFLICTING"/' "$T/list.json"; go
t "blockers: one alert naming PR and card" '[ "$(grep -c "PRs blocking Queued cards" "$T/say.log")" = 1 ] && grep -q "PR 12 (waits: #653)" "$T/say.log" && ! grep -q "#700" "$T/say.log"'
t "blockers: cards read from the card repo, not the PR repo" 'grep -q "^issue list -R o/cards" "$T/gh.log" && ! grep -q "^issue list -R o/p" "$T/gh.log"'
go; t "blockers: 2nd run within 30 min: one issue list call" '[ "$(grep -c "^issue list" "$T/gh.log")" = 1 ]'
python3 -I -c 'import json,sys;p=sys.argv[1];d=json.load(open(p));d.pop("blockers_at");json.dump(d,open(p,"w"))' "$T/st/merge-sweep.json"
go; t "blockers unchanged after throttle: read again, no 2nd alert" '[ "$(grep -c "^issue list" "$T/gh.log")" = 2 ] && [ "$(grep -c "PRs blocking" "$T/say.log")" = 1 ]'
mkdir -p "$T/gl"; echo $(( $(date +%s) + 600 )) >"$T/gl/blocked-until"
python3 -I -c 'import json,sys;p=sys.argv[1];d=json.load(open(p));d.pop("blockers_at");json.dump(d,open(p,"w"))' "$T/st/merge-sweep.json"
go; t "gh backoff active: no issue list call" '[ "$(grep -c "^issue list" "$T/gh.log")" = 2 ]'
rm -f "$T/gl/blocked-until"

# #805: protected + valid .ok -> one alert per head
al() { cat "$T/say.log" 2>/dev/null | grep -c "approved but protected"; }
reset; rm -f "$T/rv/"*; echo '[[{"filename":"tools/hand-merge-pr"}]]' >"$T/files.json"; go
t "#805 protected, no .ok: no alert" '[ "$(al)" = 0 ]'
mok12() { echo "manager-ok #12 $HD" >"$T/rv/pr-12-${HD:0:12}.ok"; chmod 600 "$T/rv/pr-12-${HD:0:12}.ok"; }
mok12; go
t "#805 protected + .ok: one alert" '[ "$(al)" = 1 ] && grep -q "run tools/approve-pr 12 REASON" "$T/say.log" && ! merged'
go; t "#805 same head: no 2nd alert" '[ "$(al)" = 1 ]'
HD=$H2; pr; review no-blocking-findings; mok12; go
t "#805 new head: alerts again" '[ "$(al)" = 2 ]'
# #1367: .ok for an OLDER head, head moved (manager pushed): still alert
reset; rm -f "$T/rv/"*; echo '[[{"filename":"tools/hand-merge-pr"}]]' >"$T/files.json"
echo "manager-ok #12 old" >"$T/rv/pr-12-aaaaaaaaaaaa.ok"; chmod 600 "$T/rv/pr-12-aaaaaaaaaaaa.ok"; go
t "#1367 .ok only for an old head: one alert, says head moved" '[ "$(al)" = 1 ] && grep -q "head moved after your OK" "$T/say.log"'
reset; rm -f "$T/rv/"*; echo '[[{"filename":"tools/hand-merge-pr"}]]' >"$T/files.json"
echo "manager-ok #99 old" >"$T/rv/pr-99-aaaaaaaaaaaa.ok"; go
t "#1367 .ok of another PR: no alert" '[ "$(al)" = 0 ]'
reset; rm -f "$T/rv/"*; mok12; echo '[[{"filename":"tools/hand-merge-pr"}]]' >"$T/files.json"; go --dry-run
t "#805 dry run: no alert" '[ "$(al)" = 0 ]'

# #1334: protected + hand-merge-pr passes -> merged by it, no alert
printf '#!/bin/sh\necho "$@" >>"%s/hm.log"\nexit "${HM_RC:-0}"\n' "$T" >"$T/bin/hm"; chmod +x "$T/bin/hm"
export HAND_MERGE_CMD=$T/bin/hm; echo 1 >"$T/rev.count"
reset; rm -f "$T/rv/"* "$T/hm.log"; mok12; echo '[[{"filename":"tools/hand-merge-pr"}]]' >"$T/files.json"; HM_RC=0 go
t "#1334 protected, guard passes: hand-merge called once" '[ "$(cat "$T/hm.log")" = 12 ] && grep -q "merged by hand-merge-pr" <<<"$out" && [ "$(al)" = 0 ]'
reset; rm -f "$T/rv/"* "$T/hm.log"; mok12; echo '[[{"filename":"tools/hand-merge-pr"}]]' >"$T/files.json"; HM_RC=1 go
t "#1334 protected, guard refuses: alert as before" '[ "$(cat "$T/hm.log")" = 12 ] && [ "$(al)" = 1 ]'
reset; rm -f "$T/rv/"* "$T/hm.log"; mok12; echo '[[{"filename":"tools/hand-merge-pr"}]]' >"$T/files.json"; HM_RC=0 go --dry-run
t "#1334 dry run: hand-merge not called" '[ ! -e "$T/hm.log" ]'
echo 0 >"$T/rev.count"
reset; rm -f "$T/rv/"* "$T/hm.log"; mok12; echo '[[{"filename":"tools/hand-merge-pr"}]]' >"$T/files.json"; HM_RC=1 go
t "#1334 protected, no OK review: hand-merge not called" '[ ! -e "$T/hm.log" ] && [ "$(al)" = 1 ]'
echo 1 >"$T/rev.count"
reset; rm -f "$T/rv/"* "$T/hm.log"; mok12; echo '[[{"filename":"tools/hand-merge-pr"}]]' >"$T/files.json"; HM_RC=1 go; HM_RC=1 go
t "#1334 same head twice: hand-merge called once" '[ "$(wc -l <"$T/hm.log")" = 1 ]'
# #1444: protected + Manager: OK + behind main -> refresh, no hand step yet
reset; rm -f "$T/rv/"* "$T/hm.log"; mok12; echo 3 >"$T/behind"; echo '[[{"filename":"tools/hand-merge-pr"}]]' >"$T/files.json"; go
t "#1444 approved protected behind: update-branch" 'grep -qx "pr update-branch 12 -R o/p" "$T/gh.log" && ! merged && [ ! -e "$T/hm.log" ]'
t "#1444 approved protected behind: holds the slot" 'grep -q "\"pr\": \"12\", \"head_before\": \"$H\"" "$T/st/merge-sweep.json" && grep -q "branch updated" <<<"$out"'
echo 0 >"$T/rev.count"
reset; rm -f "$T/rv/"* "$T/hm.log"; echo 3 >"$T/behind"; echo '[[{"filename":"tools/hand-merge-pr"}]]' >"$T/files.json"; go
t "#1444 unapproved protected behind: no update-branch" '! grep -q update-branch "$T/gh.log" && ! merged && grep -q "protected path" <<<"$out"'
# #2074: a wait (rc 6) is retried on the next tick and the refusal is logged; a hard refusal marks the head
printf '#!/bin/sh\necho "$@" >>"%s/hm.log"\nif [ ! -e "%s/hm.once" ]; then touch "%s/hm.once"; echo "not merged: behind main, waits for the refresh slot (held by PR 9); re-run later" >&2; exit 6; fi\nexit 0\n' "$T" "$T" "$T" >"$T/bin/hm2"; chmod +x "$T/bin/hm2"
echo 1 >"$T/rev.count"
reset; rm -f "$T/rv/"* "$T/hm.log" "$T/hm.once"; mok12; echo '[[{"filename":"tools/hand-merge-pr"}]]' >"$T/files.json"
HAND_MERGE_CMD=$T/bin/hm2 go; first=$out; HAND_MERGE_CMD=$T/bin/hm2 go
t "#2074 rc 6 once, then 0: second tick merges, first refusal logged" '[ "$(wc -l <"$T/hm.log")" = 2 ] && grep -q "refused (rc 6): not merged: behind main, waits for the refresh slot" <<<"$first" && grep -q "merged by hand-merge-pr" <<<"$out"'
# #3204: a new Manager OK on the same head retries hand-merge-pr; the mark is head:count
printf '#!/bin/sh\necho "$@" >>"%s/hm.log"\necho "not merged: no Manager: OK on this head" >&2\nexit 1\n' "$T" >"$T/bin/hm3"; chmod +x "$T/bin/hm3"
export HAND_MERGE_CMD=$T/bin/hm3
hmn() { [ -e "$T/hm.log" ] && wc -l <"$T/hm.log" || echo 0; }
reset; rm -f "$T/rv/"* "$T/hm.log" "$T/rev.rc"; mok12; echo '[[{"filename":"tools/hand-merge-pr"}]]' >"$T/files.json"
echo 1 >"$T/rev.count"; go
t "#3204 count 1: hand-merge called once" '[ "$(hmn)" = 1 ]'
go
t "#3204 same head, count 1: not called again" '[ "$(hmn)" = 1 ]'
echo 2 >"$T/rev.count"; go
t "#3204 same head, count 2: called again" '[ "$(hmn)" = 2 ]'
go
t "#3204 same head, count 2 again: not called" '[ "$(hmn)" = 2 ]'
echo 0 >"$T/rev.count"; go
t "#3204 count 0: not called" '[ "$(hmn)" = 2 ]'
echo 3 >"$T/rev.count"; touch "$T/rev.rc"; go
t "#3204 reviews call fails: not called" '[ "$(hmn)" = 2 ]'
rm -f "$T/rev.rc"; unset HAND_MERGE_CMD; rm -f "$T/rev.count"

# #732: manager branch PRs merge only with a valid .ok for the head
mgr() {  # mgr TITLE: PR 12 on branch fix-x, title TITLE, head $HD
  reset; rm -f "$T/rv/"*
  sed -i 's|claude3/324-x|fix-x|; s|"number":12,|"number":12,"title":"'"$1"'",|' "$T/list.json"
  sed -i 's#claude3/324-x#fix-x#' "$T/view.json"
}
mok() { echo "manager-ok #12 $HD" >"$T/rv/pr-12-${HD:0:12}.ok"; chmod 600 "$T/rv/pr-12-${HD:0:12}.ok"; }
mgr "#507 Fix thing"; mok; go
t "manager PR + .ok: merged, head pinned" '[ $rc = 0 ] && grep -qx "pr merge 12 -R o/p --squash --match-head-commit $H" "$T/gh.log"'
t "manager PR: no review run, no comment" '[ ! -e "$T/review.ran" ] && ! grep -q "^say " "$T/say.log" 2>/dev/null'
t "manager PR: card 507 verified" 'grep -q "^verify 507 --no-test " "$T/board.log"'
t "manager PR: plain log line" 'grep -q "PR 12 (manager): manager OK, all gates passed, merged" <<<"$out"'
t "#765 manager PR: decisions accept step ran" 'grep -qx "12 -R o/p" "$T/acc.log"'
mgr "#507 Fix thing"; go
t "#765 not merged: no accept step" '[ ! -e "$T/acc.log" ]'
t "manager PR, no .ok: skipped silently" '! merged && ! grep -q "PR 12 (manager)" <<<"$out" && ! grep -q "^say " "$T/say.log" 2>/dev/null'
mgr "#507 Fix thing"; mok; HD=$H2; sed -i "s#$H#$H2#" "$T/list.json" "$T/view.json"; go
t "manager PR, head moved after .ok: skipped silently" '! merged && ! grep -q "PR 12 (manager)" <<<"$out"'
mgr "#507 Fix thing"; mok; chmod 660 "$T/rv/pr-12-${HD:0:12}.ok"; go
t "manager PR, .ok group-writable: skipped" '! merged'
mgr "#507 Fix thing"; mok; echo '[[{"filename":"tools/hand-merge-pr"}]]' >"$T/files.json"; go
t "manager PR + .ok, protected: not merged, one log line, no comment" '! merged && [ "$(grep -c "manager OK but not merged" <<<"$out")" = 1 ] && grep -q "protected path" <<<"$out" && ! grep -q "^say " "$T/say.log" 2>/dev/null'
t "#805 manager PR + .ok, protected: one alert" '[ "$(al)" = 1 ]'
go; t "#805 manager PR, same head: still one alert" '[ "$(al)" = 1 ]'
mgr "#507 Fix thing"; mok; ci failure; go
t "manager PR + .ok, CI red: not merged, no comment" '! merged && ! grep -q "^say " "$T/say.log" 2>/dev/null'
mgr "#507 Fix thing"; mok; sed -i 's/"MERGEABLE"/"CONFLICTING"/' "$T/list.json"; go
t "manager PR + .ok, conflict: not merged" '! merged'
mgr "#507 Fix thing"; mok; sed -i 's/"isDraft":false,"mergeable"/"isDraft":true,"mergeable"/' "$T/list.json"; go
t "manager PR + .ok, draft: not merged" '! merged'
mgr "#601 Part two (part of #601)"; mok; go
t "manager PR (part of #N), M == N: merged, no verify, note" 'merged && ! grep -q "^verify" "$T/board.log" 2>/dev/null && grep -q "part of #601" <<<"$out"'
mgr "Part two (part of #601)"; mok; go
t "#1760 manager PR (part of #N), no lead: no verify" 'merged && ! grep -q "^verify" "$T/board.log" 2>/dev/null && grep -q "part of #601" <<<"$out"'
mgr "#600 Part two (part of #601)"; mok; go
t "#1760 manager PR #M (part of #N): verify M only" 'merged && grep -q "^verify 600 " "$T/board.log" && ! grep -q "^verify 601" "$T/board.log"'
mgr "#507 Fix thing"; mok; go --dry-run
t "manager PR dry run: no merge, no verify" '! merged && ! grep -q "^verify" "$T/board.log" 2>/dev/null && grep -q "would merge" <<<"$out"'
mgr "x"; mok; sed -i 's#fix-x#claude3/oddname#' "$T/list.json" "$T/view.json"; go
t "odd claudeN branch is not a manager branch" '! merged'

# #791: a PR the manager sent back is not merged
reset; RP_JSON='[{"number":12,"changes":true}]' go
t "sent back: not merged, logged, no comment" '! merged && grep -q "sent back by manager, waiting for a fix push" <<<"$out" && ! grep -q "not merged at commit" "$T/say.log" 2>/dev/null'
t "sent back: asked route-prs for this worker and card" 'grep -qx "claude3 324" "$T/rp.log"'
reset; RP_JSON='[{"number":12,"changes":false}]' go
t "changes cleared by a push: merged" 'merged'
reset; RP_JSON='[{"number":99,"changes":true}]' go
t "another PR sent back: this one merges" 'merged'
reset; RP_RC=1 go
t "route-prs fails: not merged, log, exit 0" '! merged && [ $rc = 0 ] && grep -q "cannot read route-prs" <<<"$out"'
reset; RP_JSON='[{"number":12,"changes":true}]' go --dry-run
t "sent back, dry run: no merge" '! merged && grep -q "sent back" <<<"$out"'

# #840: a body-only fix clears an auto-review send-back
# fake grade-worker-pr: GRADE_RC is its exit code
printf '#!/bin/sh\necho "$REPO $*" >>"%s/grade.log"\nexit "${GRADE_RC:-0}"\n' "$T" >"$T/bin/grade"
chmod +x "$T/bin/grade"; export GRADE_CMD=$T/bin/grade
# ask LINE [FIXES]: RP_JSON where the send-back is an auto-review
ask() {
  a="[claude] Manager review (auto)\n<!-- manager: changes -->\n\n[auto-review] changes (PR 12, head 0123456)\n\nMachine checks (grade-worker-pr):\n    $1\n${2:-}"
  RP_JSON=$(python3 -I -c 'import json,sys;print(json.dumps([{"number":12,"changes":True,"ask":sys.argv[1].replace("\\n","\n")}]))' "$a")
}
BODYF="grade 4/7: tests ok, mutation FAIL, ascii ok, width ok, lesson FAIL, source ok, size ok"
reset; ask "$BODYF"; GRADE_RC=0 go
t "body-only fix, grade 7/7: cleared and merged" 'merged && grep -q "body checks only" <<<"$out"'
t "body-only fix: grader got the PR repo and number" 'grep -qx "o/p 12" "$T/grade.log"'
reset; ask "$BODYF"; GRADE_RC=1 go
t "body checks still fail: waits" '! merged && grep -q "waiting for a fix push" <<<"$out"'
reset; ask "grade 6/7: tests FAIL, mutation ok, ascii ok, width ok, lesson ok, source ok, size ok"; GRADE_RC=0 go
t "tests failed: waits, grader not even run" '! merged && grep -q "waiting for a fix push" <<<"$out" && [ ! -e "$T/grade.log" ]'
reset; ask "grade 5/7: tests FAIL, mutation ok, ascii ok, width ok, lesson FAIL, source ok, size ok"; GRADE_RC=0 go
t "tests and lesson failed: waits" '! merged && [ ! -e "$T/grade.log" ]'
# real PR 625 review: lesson-only fail, Fixes: about the body
P625="grade 6/7: tests ok, mutation ok, ascii ok, width ok, lesson FAIL, source ok, size ok"
F625="Fixes:\n1. Add a line to the PR body naming the lesson file."
reset; ask "$P625" "$F625"; GRADE_RC=0 go
t "PR 625 review (lesson FAIL + body Fixes), grade passes: cleared" 'merged && grep -q "body checks only" <<<"$out"'
reset; ask "$P625" "$F625"; GRADE_RC=1 go
t "PR 625 review, grade still fails: waits" '! merged && grep -q "waiting for a fix push" <<<"$out"'
reset; RP_JSON='[{"number":12,"changes":true,"ask":"Please change X.\nlesson FAIL"}]' GRADE_RC=0 go
t "manager's own comment (not auto-review): waits" '! merged && [ ! -e "$T/grade.log" ]'
reset; ask "$BODYF"; GRADE_RC=0 go --dry-run
t "body-only fix, dry run: would merge, no merge" '! merged && grep -q "would merge" <<<"$out"'

# #948: by default an auto-review send-back is advisory
unset REVIEW_GATE
reset; ask "$P625" "$F625"; GRADE_RC=1 go
t "#948 auto-review changes, grade fails: merged" 'merged && grep -q "advisory (#948)" <<<"$out"'
reset; RP_JSON='[{"number":12,"changes":true,"ask":"Please change X."}]' go
t "#948 manager's own send-back: still waits" '! merged && grep -q "waiting for a fix push" <<<"$out"'
export REVIEW_GATE=block

# #949: merged PR with a "changes" review -> one follow-up card.
# The review gate is advisory by default (#948), so the real
# self-merge-pr merges a "changes" PR and the card follows.
unset REVIEW_GATE
fixes() { printf '[auto-review] changes (PR 12, head %s)\n\nMachine checks (grade-worker-pr):\n    grade 7/7\n\nFixes:\n%b' "${HD:0:7}" "$1" >"$T/rv/pr-12-${HD:0:12}-e3b0c442.md"; }
FX='1. Fix the `git diff --stat` block in the PR body. It must list x.\n2. Add a test for the empty case in tools/foo.\n3. Confirm the cause on the runner. The PR body says it was not reproduced.\n'
reset; fixes "$FX"; go
t "#949 changes review: one card, no worker-ok label (#1499)" '[ "$(grep -c "^add Queued Review follow-up: PR 12 (part of #324) -F " "$T/board.log")" = 1 ] && ! grep -q -- "worker-ok" "$T/board.log"'
t "#949 card body: code fixes and PR link, body fix dropped" 'grep -q "^1. Add a test for the empty case" "$T/mstep.txt" && grep -q "^2. Confirm the cause" "$T/mstep.txt" && ! grep -q "diff --stat" "$T/mstep.txt" && grep -q "o/p/pull/12" "$T/mstep.txt"'
t "#949 log line" 'grep -q "PR 12 (#324, claude3): review follow-up card opened (2 fixes)" <<<"$out"'
rm -f "$T/board.log"; go
t "#949 second run: no second card" '! grep -q "Review follow-up" "$T/board.log"'
reset; go
t "#949 ok review: no card" '! grep -q "Review follow-up" "$T/board.log"'
reset; fixes '1. In the PR body, replace the stat line.\n2. Add a line to the PR body naming the lesson.\n'; go
t "#949 body-only fixes: no card, log says why" '! grep -q "Review follow-up" "$T/board.log" && grep -q "PR body fixes only; no follow-up card" <<<"$out"'
reset; fixes "$FX"; BOARD_RC=1 go
t "#949 board add fails: logged, alert, merge still counted" '[ $rc = 0 ] && grep -q "review follow-up card FAILED (rc 1)" <<<"$out" && grep -q "^add-local alert PR 12: follow-up card failed" "$T/say.log" && grep -q "all gates passed, merged" <<<"$out"'
reset; fixes "$FX"; BOARD_RC=1 BOARD_ERR="board: no repo" go
t "#2320 other rc: alert names the stderr line" 'grep -q "FAILED (rc 1): board: no repo" <<<"$out" && grep -q "^add-local alert PR 12: follow-up card failed.*board: no repo" "$T/say.log"'
reset; fixes "$FX"; BOARD_RC=3 BOARD_ERR="board: #77 looks like a twin: x (override: y)" go
t "#2320 twin: one comment on the twin, no alert" '[ "$(grep -c "^say --no-ask --as L4 router #77 " "$T/say.log")" = 1 ] && ! grep -q "follow-up .* failed" "$T/say.log" && grep -q "twin of #77" <<<"$out"'
export REVIEW_GATE=block
reset; fixes "$FX"; echo '[]' >"$T/issues.json"; go
t "#949 REVIEW_GATE=block refuses changes: no merge, no card" '! merged && ! grep -q "Review follow-up" "$T/board.log" 2>/dev/null'

# #1183: review-agent inbox at the merge gate, and the 30-min hold
export REVIEW_GATE=block
IB=$T/st/review-agent/inbox.jsonl
ib() { [ "$( { wc -l <"$IB"; } 2>/dev/null || echo 0)" -eq "$1" ]; }
reset; echo '[[{"filename":"tools/hand-merge-pr"}]]' >"$T/files.json"; go
t "#1183 protected: one inbox line" 'ib 1 && grep -q "\"pr\": 12, \"head\": \"$H\", \"why\": \"protected path" "$IB" && grep -q "\"ci\": \"green\"" "$IB"'
go; t "#1183 same head twice: still one line" 'ib 1'
HD=$H2; pr; review no-blocking-findings; go
t "#1183 new head: one more line" 'ib 2 && grep -q "$H2" "$IB"'
reset; review needs-main-review; go
t "#1183 needs-main-review: one inbox line" 'ib 1 && grep -q needs-main-review "$IB"'
reset; okj thanks; rm -f "$T/rv/"*; echo x >"$T/rv/pr-12-${HD:0:12}-e3b0c442.refused"; go
t "#1183 refused: inbox line, alert at once (agent off)" 'ib 1 && grep -q "auto-review refused" "$IB" && grep -q "^add-local alert PR 12: auto-review refused" "$T/say.log"'
reset; rm -f "$T/rv/"*; echo x >"$T/rv/pr-12-${HD:0:12}-e3b0c442.refused"; go --dry-run
t "#1183 dry run: no inbox line" 'ib 0'
reset; pr ',"statusCheckRollup":[{"__typename":"CheckRun","status":"IN_PROGRESS"}]'; echo '[[{"filename":"tools/hand-merge-pr"}]]' >"$T/files.json"; go
t "#1183 CI pending: no inbox line" 'ib 0'
reset; sed -i 's/"mergeable":"MERGEABLE"/"mergeable":"CONFLICTING"/' "$T/list.json"; echo '[[{"filename":"tools/hand-merge-pr"}]]' >"$T/files.json"; go
t "#1183 conflict: no inbox line" 'ib 0'
mgr "#507 Fix thing"; echo '[[{"filename":"tools/hand-merge-pr"}]]' >"$T/files.json"; go
t "#1183 manager PR: no inbox line" 'ib 0'
# agent live (briefing-on): the refused alert waits 30 min for a brief
refd() { reset; okj thanks; rm -f "$T/rv/"*; echo x >"$T/rv/pr-12-${HD:0:12}-e3b0c442.refused"; mkdir -p "$T/st/review-agent"; : >"$T/st/review-agent/briefing-on"; }
refd; go
t "#1183 agent on, fresh line: alert held" '! grep -q "auto-review refused" "$T/say.log" 2>/dev/null && grep -q "alert held for the review agent brief" <<<"$out"'
sed -i 's/"at": [0-9]*/"at": 1000/' "$IB"; go
t "#1183 no brief in 30 min: alert fires once" '[ "$(grep -c "auto-review refused" "$T/say.log")" = 1 ]'
refd; go; mkdir -p "$T/st/review-agent/briefed"; : >"$T/st/review-agent/briefed/pr-12-${HD:0:12}"
sed -i 's/"at": [0-9]*/"at": 1000/' "$IB"; go
t "#1183 brief came: no alert, only the brief" '! grep -q "auto-review refused" "$T/say.log" 2>/dev/null && grep -q "review agent sent a brief" <<<"$out"'
go; t "#1183 brief came, next tick: still no alert" '! grep -q "auto-review refused" "$T/say.log" 2>/dev/null'

# #1357: one refresh at a time. two9 adds PR 9 (older, same gates as 12;
# CHK9 is its check rollup). slot SECS_AGO PR HEAD_BEFORE HEAD_AFTER
two9() {
  python3 -I - "$T/list.json" "$H" "${CHK9:-COMPLETED}" "${HD9:-$H}" "${RED9:-}" <<'PY'
import json,sys
p,h,st,hd=sys.argv[1:5]; c="COMPLETED" if sys.argv[5] else "-"
l=json.load(open(p)); a=dict(l[0], number=9, headRefName="claude3/900-y", headRefOid=hd)
a["statusCheckRollup"]=[{"__typename":"CheckRun","status":st,"conclusion":None if st!="COMPLETED" else ("FAILURE" if st==c else "SUCCESS")}]
json.dump([a]+l,open(p,"w"))
PY
  printf '[auto-review] no-blocking-findings (PR 9, head %s)\n' "${H:0:7}" >"$T/rv/pr-9-${H:0:12}-e3b0c442.md"
  export RP_JSON='[{"number":12,"changes":false},{"number":9,"changes":false}]'
}
slot() { printf '{"refresh":{"pr":"%s","head_before":"%s","head_after":"%s","at":%s}}' "$2" "$3" "$4" "$(( $(date +%s) - $1 ))" >"$T/st/merge-sweep.json"; }
upd() { grep -q "^pr update-branch $1 " "$T/gh.log" 2>/dev/null; }
reset; echo 3 >"$T/behind"; two9; go
t "#1357 two behind: only the older (9) is updated" 'upd 9 && ! upd 12 && grep -q "PR 12.*waits for the refresh slot (held by PR 9" <<<"$out"'
t "#1357 slot stored with the old head" 'grep -q "\"pr\": \"9\", \"head_before\": \"$H\"" "$T/st/merge-sweep.json"'
reset; echo 3 >"$T/behind"; two9; go --dry-run
t "#1357 dry run: says 9 takes the slot, no update" '! grep -q update-branch "$T/gh.log" && grep -q "PR 9.*would update the branch (takes the refresh slot)" <<<"$out"'
reset; echo 3 >"$T/behind"; CHK9=IN_PROGRESS HD9=$H2 two9; slot 60 9 "$H" ""; go
t "#1357 holder pending on its new head: 12 waits" '! upd 12 && grep -q "held by PR 9" <<<"$out"'
reset; echo 3 >"$T/behind"; CHK9=IN_PROGRESS two9; slot 60 9 "$H" ""; go
t "#1357 holder not refreshed yet: 12 waits" '! upd 12'
reset; echo 3 >"$T/behind"; slot 60 9 "$H" ""; go
t "#1357 holder merged/closed: 12 updated" 'upd 12'
reset; echo 3 >"$T/behind"; RED9=1 HD9=$H2 two9; slot 60 9 "$H" ""
RP_JSON='[{"number":12,"changes":false},{"number":9,"changes":true,"ask":"x"}]' go
t "#1357 holder CI finished red: slot frees" 'upd 12 && ! upd 9'
reset; echo 3 >"$T/behind"; CHK9=IN_PROGRESS HD9=$H2 two9; slot 60 9 "$H" "$H"; go
t "#1357 worker pushed over refreshed head: slot frees" 'upd 12'
reset; echo 3 >"$T/behind"; CHK9=IN_PROGRESS HD9=$H2 two9; slot 5500 9 "$H" ""; go
t "#1357 held over 90 min: slot frees" 'upd 12'
export RP_JSON='[{"number":12,"changes":false}]'

# #1523 livelock: PR 12 holds the slot, its CI went green, main moved
# again. refN COUNT: slot record for 12 with COUNT refreshes so far.
refN() { printf '{"refresh":{"pr":"12","head_before":"x","head_after":"%s","at":%s,"count":%s}}' "$H" "$(date +%s)" "$1" >"$T/st/merge-sweep.json"; }
printf 'tools/new-tool\n' >"$T/prf"; printf 'wiki/x.md\n' >"$T/mainf"
reset; echo 3 >"$T/behind"; refN 1; go
t "#1523 1st re-refresh: update again, count 2" 'upd 12 && ! merged && grep -q "\"count\": 2" "$T/st/merge-sweep.json"'
reset; echo 3 >"$T/behind"; refN 2; go
t "#1523 cap hit, no shared file: merged, no update" 'merged && ! upd 12 && grep -q "after 2 refreshes, but no shared file" <<<"$out"'
reset; echo 3 >"$T/behind"; refN 2; printf 'tools/new-tool\n' >"$T/mainf"; go
t "#1523 cap hit, shared file: update again" 'upd 12 && ! merged'
reset; echo 3 >"$T/behind"; slot 60 9 x x; printf 'wiki/x.md\n' >"$T/mainf"; go
t "#1523 other PR's count does not count for 12" 'upd 12 && ! merged && grep -q "\"count\": 1" "$T/st/merge-sweep.json"'
# #1527: 300 names = GitHub's compare cap, list may be partial
reset; echo 3 >"$T/behind"; refN 2; seq -f 'f%g' 300 >"$T/mainf"; go
t "#1527 300-file compare: refresh, not merge" 'upd 12 && ! merged'
reset; echo 3 >"$T/behind"; refN 2; echo CAPPED >"$T/mainf"; go
t "#1527 250+ commits (CAPPED): refresh, not merge" 'upd 12 && ! merged'
t "#1527 jq asks GitHub for the caps" 'grep -q "total_commits >= 250" "$T/gh.log"'
printf 'wiki/x.md\n' >"$T/mainf"
# replay: main moves during every CI run; the slot must advance
reset; echo 3 >"$T/behind"; n=0
for i in 1 2 3 4 5; do merged && break; n=$i; go; HD=$H; sed -i 's/"head_after": ""/"head_after": "'"$H"'"/' "$T/st/merge-sweep.json"; done
t "#1523 replay: holder merges by tick 3 (was never)" 'merged && [ $n -le 3 ]'

# #1363: one merge lock shared with hand-merge-pr
# #2466: hold the lock until go ends (a release file), not for a fixed time; 60 s cap
hold() { mkdir -p "${LOCK%/*}"; rm -f "$T/rel" "$T/held"; flock "$LOCK" bash -c 'touch "$2"; for _ in $(seq 1200); do [ -e "$1" ] && break; sleep 0.05; done' _ "$T/rel" "$T/held" & for _ in $(seq 1200); do [ -e "$T/held" ] && break; sleep 0.05; done; }
reset; hold; SWEEP_LOCK_WAIT=0 go; touch "$T/rel"; wait  # #1660: wait 0 = old try-lock
t "#1363 lock held: no merge" '[ $rc = 0 ] && ! merged'
t "#1363 lock held: logs busy" 'grep -q "merge-sweep: PR 12: merge lock busy after 0.0s, next tick" <<<"$out"'
reset; echo 3 >"$T/behind"; hold; SWEEP_LOCK_WAIT=0 go; touch "$T/rel"; wait
t "#1363 lock held, behind main: no update-branch" '! grep -q update-branch "$T/gh.log"'
# #1441: flakes run once per pass, then not again within 10 min
reset; rm -f "$T/flk.log"; touch "$T/flk.say"; go
t "#1441 flakes: ran once, rerun line logged" '[ "$(wc -l <"$T/flk.log")" = 1 ] && grep -q "flakes: rerun: run 9" <<<"$out" && ! grep -q "real: run 8" <<<"$out"'
go
t "#1441 flakes: not again within 10 min" '[ "$(wc -l <"$T/flk.log")" = 1 ]'
python3 -I -c 'import json,sys;p=sys.argv[1];d=json.load(open(p));d["flakes_at"]-=601;json.dump(d,open(p,"w"))' "$T/st/merge-sweep.json"
go
t "#1441 flakes: again after 10 min" '[ "$(wc -l <"$T/flk.log")" = 2 ]'
rm -f "$T/flk.log"; go --dry-run
t "#1441 flakes: not in --dry-run" '[ ! -e "$T/flk.log" ]'
# flakes must fit in the sweep budget left (wake kills at 300 s)
reset; rm -f "$T/flk.log"; SWEEP_BUDGET=20 go
t "#1441 flakes: skip when sweep budget used up" '[ ! -e "$T/flk.log" ] && grep -q "flakes: skip, sweep budget used up" <<<"$out"'
rm -f "$T/flk.say"
# #3176: a failed flakes run names its cause (last stderr line)
cp "$T/bin/flk" "$T/bin/flk.ok"
printf '#!/bin/sh\necho "warn" >&2\necho "gh api failed: HTTP 404" >&2\nexit 1\n' >"$T/bin/flk"
reset; go
t "#3176 flakes: rc 1 names stderr cause" 'grep -q "flakes: rerun-network-flakes rc 1: gh api failed: HTTP 404" <<<"$out"'
printf '#!/bin/sh\nexit 1\n' >"$T/bin/flk"
reset; go
t "#3176 flakes: empty stderr keeps bare rc" 'grep -q "flakes: rerun-network-flakes rc 1$" <<<"$out"'
cp "$T/bin/flk.ok" "$T/bin/flk"

reset; go
t "#1363 lock free: merged" 'merged && ! grep -q "lock busy" <<<"$out"'

# #1454: the slot holder merges -> "slot cycle N min (PR P)", fixed clock
reset
printf '{"refresh":{"pr":"12","head_before":"x","head_after":"","at":1000000000}}' >"$T/st/merge-sweep.json"
SWEEP_NOW=1000001500 go
t "#1454 slot holder merged: cycle 25 min logged" 'merged && grep -q "merge-sweep: slot cycle 25 min (PR 12)" <<<"$out"'
reset; go
t "#1454 no slot held: no cycle line" 'merged && ! grep -q "slot cycle" <<<"$out"'
reset
printf '{"refresh":{"pr":"9","head_before":"x","head_after":"","at":1000000000}}' >"$T/st/merge-sweep.json"
SWEEP_NOW=1000001500 go
t "#1454 other PR held the slot: no cycle line" '! grep -q "slot cycle" <<<"$out"'

# #1549: PRIORITY hold: an overlapping PR waits, a disjoint one merges
pri() { mkdir -p "$T/st/merge-batch"; printf '{"prs":[7],"files":["tools/hot"],"since":%s}' "$(( $(date +%s) - $1 ))" >"$T/st/merge-batch/PRIORITY"; }
reset; pri 60; echo tools/hot >"$T/prfiles.txt"; go
t "#1549 priority: overlapping PR waits" '[ $rc = 0 ] && ! merged && grep -q "waits for batch \[7\]" <<<"$out"'
reset; pri 60; echo wiki/y.md >"$T/prfiles.txt"; go
t "#1549 priority: disjoint PR merges" 'merged'
reset; pri 2760; echo tools/hot >"$T/prfiles.txt"; go
t "#1549 priority 46 min old: ignored, merges, removed" 'merged && [ ! -e "$T/st/merge-batch/PRIORITY" ]'
rm -rf "$T/st/merge-batch" "$T/prfiles.txt"

# #1583: default REFRESH_CAP 0: behind + no shared file merges at once
unset REFRESH_CAP
reset; echo 3 >"$T/behind"; printf 'wiki/x.md\n' >"$T/mainf"; go
t "#1583 cap 0 + disjoint: merged, no update" 'merged && ! upd 12'
reset; echo 3 >"$T/behind"; printf 'tools/new-tool\n' >"$T/mainf"; go
t "#1583 cap 0 + overlap: refresh" 'upd 12 && ! merged'
reset; echo 3 >"$T/behind"; echo CAPPED >"$T/mainf"; go
t "#1583 cap 0 + unreadable: refresh" 'upd 12 && ! merged'
printf 'wiki/x.md\n' >"$T/mainf"; export REFRESH_CAP=2

# #1646: board verify fails after a merge -> one alert, not just a log
reset
echo '{"body":"## How to test\n\n1. Open the app.\nTap ok if it works, problem if not."}' >"$T/body.json"
BOARD_RC=2 go
t "#1646 verify fails: one verify-failed alert" '[ "$(grep -c "^add-local alert #324 merged, board verify failed " "$T/say.log")" = 1 ]'
# #2801: a traceback logs its first and last line
reset; echo '{"body":"## How to test\n\n1. Open the app.\nTap ok if it works, problem if not."}' >"$T/body.json"
BOARD_RC=1 BOARD_VERR='Traceback (most recent call last):\n  File "x", line 1\n    a\n  File "y", line 2\n    b\nValueError: bad\n' go
t "#2801 traceback: first and last line logged" 'grep -q "Traceback (most recent call last): ... ValueError: bad" <<<"$out"'
reset; echo '{"body":"## How to test\n\n1. Open the app.\nTap ok if it works, problem if not."}' >"$T/body.json"
BOARD_RC=2 BOARD_VERR='board: #2787: secretary say refused the test steps (nothing moved): Traceback (most recent call last):\n  File "a", line 1\n    a\n  File "b", line 2\n    b\nValueError: bad\n' go
t "#2801 prefixed traceback header: cause and last line logged" 'grep -q "nothing moved" <<<"$out" && grep -q "ValueError: bad" <<<"$out"'
reset; echo '{"body":"## How to test\n\n1. Open the app.\nTap ok if it works, problem if not."}' >"$T/body.json"
BOARD_RC=1 BOARD_VERR='board: one line' go
t "#2801 one-line error: as before" 'grep -q "failed (rc 1): board: one line" <<<"$out"'
reset; echo '{"body":"## How to test\n\n1. Open the app."}' >"$T/body.json"; go
t "#1646 verify ok: no alert" '! grep -q add-local "$T/say.log" 2>/dev/null'

# #1760: worker sub-card PR "#M ... (part of #N)", M != N -> verify
reset; sed -i 's|"number":12,|"number":12,"title":"#324 Sub step (part of #300)",|' "$T/list.json"; go
t "#1760 worker #M (part of #N): verify M, not N" 'merged && grep -q "^verify 324 " "$T/board.log" && ! grep -q "^verify 300" "$T/board.log"'
# #1760 self-heal: merged in 24 h under the old skip, card still open
NOW=$(date -u +%Y-%m-%dT%H:%M:%SZ); OLD=$(date -u -d "-30 hours" +%Y-%m-%dT%H:%M:%SZ)
heal() {
  reset; echo '[]' >"$T/list.json"; rm -f "$T/sp.log"
  echo '[{"number":1557,"title":"#1755 A (part of #1728)","mergedAt":"'"$NOW"'"},{"number":1551,"title":"#1751 B (part of #1751)","mergedAt":"'"$NOW"'"},{"number":1559,"title":"#1757 C (part of #1728)","mergedAt":"'"$NOW"'"},{"number":1500,"title":"#1700 D (part of #1728)","mergedAt":"'"$OLD"'"},{"number":1560,"title":"#1758 E (part of #1728)","mergedAt":"'"$NOW"'"},{"number":1561,"title":"#1759 F (part of #1728)","mergedAt":"'"$NOW"'"},{"number":1562,"title":"#1761 G (part of #1728)","mergedAt":"'"$NOW"'"}]' >"$T/merged.json"
  echo '[{"number":1755,"status":"Now"},{"number":1751,"status":"Now"},{"number":1757,"status":"Verify"},{"number":1700,"status":"Now"},{"number":1759,"status":"Pending approval"},{"number":1761,"status":"Waiting on user"}]' >"$T/cards.json"
}
heal; SCAN_SAY=1 go
t "#1760 heal: open lead card verified, one log line" 'grep -q "^verify 1755 " "$T/board.log" && [ "$(grep -c "self-heal (#1760)" <<<"$out")" = 1 ]'
t "#1760 heal: M == N, in Verify, >24 h, closed: untouched" '! grep -Eq "^verify (1751|1757|1700|1758)" "$T/board.log"'
t "#2079 heal: Pending approval / Waiting on user: no verify" '! grep -Eq "^verify (1759|1761)" "$T/board.log"'
t "#2079 scan: hourly steps-to-pending --scan --fix, logged" 'grep -qx -- "--scan --fix -R o/p" "$T/sp.log" && grep -q "steps scan (#2079)" <<<"$out"'
rm -f "$T/board.log"; python3 -I -c 'import json,sys;p=sys.argv[1];d=json.load(open(p));d["heal_at"]=0;json.dump(d,open(p,"w"))' "$T/st/merge-sweep.json"; go
t "#1760 heal: a second sweep does nothing" '! grep -q "^verify" "$T/board.log" 2>/dev/null && ! grep -q "self-heal" <<<"$out"'
heal; go --dry-run
t "#1760 heal: dry run does nothing" '! grep -q "^verify" "$T/board.log" 2>/dev/null'

# #1837: green CI + no files = change already on main: close once, verify
reset; echo '[]' >"$T/files.json"; go
t "#1837 empty PR: comment via secretary naming the merge base, close has no --comment" '[ $rc = 0 ] && ! merged && grep -q "^say --no-ask --as L4 router o/p#12 Merge sweep: closed, already on main.*merge base abc1234def56" "$T/say.log" && grep -qx "pr close 12 -R o/p" "$T/gh.log"'
t "#1837 empty PR: card goes to Verify like a merge" 'grep -q "^verify 324 " "$T/board.log"'
t "#1837 empty PR: log line, not 'cannot decide'" 'grep -q "PR 12 (#324, claude3): empty diff, closed" <<<"$out" && ! grep -q "cannot decide" <<<"$out"'
reset; echo '[]' >"$T/files.json"; go --dry-run
t "#1837 empty PR, dry run: nothing closed or verified" '! grep -q "^pr close" "$T/gh.log" && ! grep -q "^verify" "$T/board.log" 2>/dev/null && grep -q "would close" <<<"$out"'
reset; echo '[]' >"$T/files.json"; ci failure; go
t "#1837 empty PR, red CI: not closed" '! grep -q "^pr close" "$T/gh.log"'
reset; echo '[]' >"$T/files.json"; touch "$T/close.rc"; go
t "#1837 empty PR, close fails: no verify, retry next tick" '! grep -q "^verify" "$T/board.log" 2>/dev/null && grep -q "close failed" <<<"$out"'
reset; echo '[]' >"$T/files.json"; SAY_RC=1 go
t "#1837 empty PR, secretary fails: not closed, no verify" '! grep -q "^pr close" "$T/gh.log" && ! grep -q "^verify" "$T/board.log" 2>/dev/null && grep -q "comment failed" <<<"$out"'
reset; echo 'not json' >"$T/files.json"; go
t "#1837 unreadable files: rc 2 path, not closed (#1605)" '! grep -q "^pr close" "$T/gh.log" && ! grep -q "^verify" "$T/board.log" 2>/dev/null'

echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
