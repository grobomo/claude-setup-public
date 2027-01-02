# shellcheck shell=bash disable=SC2016,SC2034,SC2120
# Shared setup for test_route_merge_green_prs*.sh (#324, split #1048): fake gh,
# secretary, board. Sourced by both parts; defines T, D, t, reset, go, ...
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
  "$D/tools/merge_lock.py" "$D/tools/refresh_slot.py" "$D/tools/merge_batch_tokens.py" "$D/tools/merge_batch_sweep.py" "$D/tools/split_followups.py" "$D/tools/merge_priority.py" "$D/tools/merge_batch_bisect.py" "$D/tools/atomic_write.py" "$D/tools/board_repo.py" "$D/tools/card_blocked.py" "$D/tools/reddit_hold.py" "$D/tools/ci_state.py" "$D/tools/pin_word.py" "$T/tools/"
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
printf '#!/bin/sh\necho x >>"%s/flk.log"\necho "$CI_REPO" >"%s/flk.repo"\n[ -e "%s/flk.say" ] || exit 0\necho "rerun: run 9 b ci (build)"\necho "real: run 8 b ci: unit: boom"\n' "$T" "$T" "$T" >"$T/bin/flk"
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

# #1099: fake steps-to-pending; stays set, the #2079 hourly scan calls it
printf '#!/bin/sh\necho "$*" >>"%s/sp.log"\n[ "$STEPS_RC" ] && exit "$STEPS_RC"\ncase "$*" in --scan*) [ "$SCAN_SAY" ] && echo "#2058: moved"; exit 0;; esac\necho "#324: has steps, moved"\n' "$T" >"$T/bin/steps-to-pending"
chmod +x "$T/bin/steps-to-pending"; export STEPS_PENDING_CMD=$T/bin/steps-to-pending  # stays set: the #2079 hourly scan calls it
