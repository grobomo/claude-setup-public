#!/bin/bash
# shellcheck disable=SC2016,SC2034,SC2119,SC2120  # eval strings; pr args
# tools/route-merge-green-prs raises pain (#1990, rca-0030): a protected
# PR whose .ok is for an older head calls PAIN_CMD once with the kind,
# source and fingerprint of modules/pain/rcas.d 0030; a current
# .ok or no .ok raises nothing. Harness copied from
# tests/test_route_merge_green_prs.sh. M=path overrides the tool.
# the same gates a worker's self-merge uses.
set -u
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
  "$D/tools/merge_lock.py" "$D/tools/refresh_slot.py" "$D/tools/ci_state.py" "$D/tools/pin_word.py" "$D/tools/merge_batch_tokens.py" "$D/tools/merge_batch_sweep.py" "$D/tools/split_followups.py" "$D/tools/merge_priority.py" "$D/tools/merge_batch_bisect.py" "$D/tools/board_repo.py" "$D/tools/card_blocked.py" "$D/tools/reddit_hold.py" "$T/tools/"
cp "$D/.github/CODEOWNERS" "$T/.github/"
# review-worker-pr must never run: the sweep reads saved reviews
printf '#!/bin/sh\necho ran >>"%s/review.ran"\nexit 2\n' "$T" >"$T/tools/review-worker-pr"
cat >"$T/bin/gh" <<EOF
#!/bin/bash
echo "\$*" >>"$T/gh.log"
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
  echo '{"state":"open","draft":false,"head":{"ref":"claude3/324-x","sha":"'"$HD"'"}}' >"$T/view.json"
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
nopr() { python3 -I -c 'import json,sys;d=json.load(open(sys.argv[1]));d.pop("blockers_at",0);d.pop("flakes_at",0);d.pop("cursor",0);d.pop("heal_at",0);d.pop("healed",0);sys.exit(1 if d else 0)' "$T/st/merge-sweep.json"; }
go() { out=$("$SW" "$@" 2>&1); rc=$?; }
cp "${M:-$D/tools/route-merge-green-prs}" "$SW"
# Fake pain-raise: one JSON line of its argv per call.
printf '#!/usr/bin/python3 -I\nimport json,sys\nopen(sys.argv[0]+".log","a").write(json.dumps(sys.argv[1:])+"\\n")\nsys.exit(int(open(sys.argv[0]+".rc").read()) if __import__("os").path.exists(sys.argv[0]+".rc") else 0)\n' >"$T/pain"
chmod +x "$T/pain"; export PAIN_CMD=$T/pain
mok12() { echo "manager-ok #12 $HD" >"$T/rv/pr-12-${HD:0:12}.ok"; chmod 600 "$T/rv/pr-12-${HD:0:12}.ok"; }
stale() { reset; : >"$T/pain.log"; rm -f "$T/pain.rc"; echo '[[{"filename":"tools/hand-merge-pr"}]]' >"$T/files.json"
  echo "manager-ok #12 old" >"$T/rv/pr-12-aaaaaaaaaaaa.ok"; chmod 600 "$T/rv/pr-12-aaaaaaaaaaaa.ok"; }
cmp() { python3 -I - "$D" "$T/pain.log" <<'P'
import json, sys
d, log = sys.argv[1], sys.argv[2]
sys.path.insert(0, d + "/modules/pain")
import fingerprint
sig = json.load(open(d + "/modules/pain/rcas.d/0030.json"))["signal"]
calls = [json.loads(l) for l in open(log) if l.strip()]
if len(calls) != 1:
    sys.exit("calls: %d" % len(calls))
a = calls[0]
o = {a[i][2:]: a[i + 1] for i in range(0, len(a) - 1, 2)}
want = fingerprint.fingerprint(sig["source"], sig["kind"], sig["subject"])
got = fingerprint.fingerprint(o.get("source"), o.get("kind"), o.get("subject"))
ok = (o.get("kind") == sig["kind"] and o.get("source") == sig["source"]
      and got == want and o.get("severity") == str(sig["severity"]))
sys.exit(0 if ok else "mismatch: %r" % o)
P
}
stale; go
t "stale .ok: one pain call matching rca 0030" 'cmp'
t "stale .ok: alert still queued, exit 0" '[ $rc = 0 ] && grep -q "head moved after your OK" "$T/say.log"'
go
t "repeat tick: same key, so pain-raise stores once" '[ "$(wc -l <"$T/pain.log")" = 1 ] && grep -q verdict-stale-12-0123456789ab "$T/pain.log"'
stale; echo 7 >"$T/pain.rc"; go
t "pain-raise fails: exit 0, alert still queued" '[ $rc = 0 ] && grep -q "head moved after your OK" "$T/say.log"'
stale; PAIN_CMD=/nonexistent go
t "pain-raise missing: exit 0, alert still queued" '[ $rc = 0 ] && grep -q "head moved after your OK" "$T/say.log"'
stale; go --dry-run
t "dry run: no pain call" '[ ! -s "$T/pain.log" ]'
reset; : >"$T/pain.log"; rm -f "$T/rv/"*; echo '[[{"filename":"tools/hand-merge-pr"}]]' >"$T/files.json"; mok12; go
t "current .ok: no pain call" '[ ! -s "$T/pain.log" ]'
reset; : >"$T/pain.log"; rm -f "$T/rv/"*; echo '[[{"filename":"tools/hand-merge-pr"}]]' >"$T/files.json"; go
t "no .ok at all: no pain call" '[ ! -s "$T/pain.log" ]'
echo "$pass passed, $fail failed"; [ "$fail" = 0 ]
