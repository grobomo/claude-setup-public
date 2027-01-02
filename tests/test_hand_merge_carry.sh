#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# #1287: tools/hand-merge-pr with an approve-pr .ok file for an older
# head. REAL guard, protected-path checker, carry-pr-ok and git; fake gh.
# The PR touches a protected path and the .ok is for head H.
# #1432: no OK review on GitHub, so every case is refused: the local
# .ok file is no stand-in for a "Manager: OK" review (decision 0068).
# The guard alone carries a formal OK across a main merge (#1334).
set -u
export MANAGER_LOGIN=boss  # #1545
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
ok() { echo "ok   $1"; pass=$((pass+1)); }
no() { echo "FAIL $1"; fail=$((fail+1)); }
t() { if eval "$2"; then ok "$1"; else no "$1"; fi; }
# a git hook (pre-push) exports GIT_DIR and friends: without this the
# test would commit into the real repo
# shellcheck disable=SC2046
unset $(git rev-parse --local-env-vars)
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@x GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@x
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export XDG_STATE_HOME=$T/xdg  # #1363: test-only merge lock
M=$T/modules/claude/continuous-work
mkdir -p "$M" "$T/tools" "$T/.github" "$T/bin" "$T/rv"
cp "$D/modules/claude/continuous-work/guard-protected-merge.py" \
   "$D/modules/claude/continuous-work/block-sudo-probes.py" "$M/"
cp "$D/tools/hand-merge-pr" "$D/tools/route-merge-green-prs" "$D/tools/carry-pr-ok" \
   "$D/tools/self-merge-pr" "$D/tools/approve-pr" "$D/tools/claim_gate.py" "$D/tools/public_text.py" \
   "$D/tools/check-protected-paths" "$D/tools/gh_limit.py" \
   "$D/tools/steps-to-pending" "$D/tools/duty-ledger" "$D/tools/board_repo.py" "$D/tools/card_blocked.py" "$D/tools/reddit_hold.py" "$D/tools/merge_lock.py" "$D/tools/refresh_slot.py" "$D/tools/ci_state.py" "$D/tools/pin_word.py" "$D/tools/merge_batch_tokens.py" "$D/tools/merge_batch_sweep.py" "$D/tools/split_followups.py" "$D/tools/merge_priority.py" "$D/tools/merge_batch_bisect.py" "$D/tools/atomic_write.py" "$D/tools/atomic_write.py" "$T/tools/"
cp "$D/.github/CODEOWNERS" "$T/.github/"
cat >"$T/bin/gh" <<EOF
#!/bin/bash
echo "\$*" >>"$T/gh.log"
case "\$*" in "api repos/"*"/labels?per_page=100") cat "$T/labels.json" 2>/dev/null || echo '[]'; exit 0 ;; esac
H=\$(cat "$T/head")
case "\$*" in
  "pr update-branch"*) exit 0 ;;
  "pr merge"*) exit 0 ;;
  *statusCheckRollup*) echo '{"statusCheckRollup":[]}' ;;
  *"json comments"*) echo '{"comments":[]}' ;;
  *title,body*) python3 -I -c 'import json,sys;print(json.dumps(dict(zip(["title","body","headRefOid","state"],sys.argv[1:]))))' "#10 Do a thing" "## How to test
1. Look." "\$H" OPEN ;;
  *"number,url"*) echo "{\"number\":7,\"headRefOid\":\"\$H\",\"url\":\"https://github.com/o/r/pull/7\"}" ;;
  *headRefOid,url*) echo "{\"number\":7,\"headRefOid\":\"\$H\",\"url\":\"https://github.com/o/r/pull/7\"}" ;;
  *compare*) echo 0 ;;
  *pulls/7/files) echo '[[{"filename":"tools/check-protected-paths"}]]' ;;
  *pulls/7/reviews) echo '[[]]' ;;
  *issues/7/comments) echo '[[]]' ;;
  *) exit 1 ;;
esac
EOF
printf '#!/bin/sh\nexit 0\n' >"$T/bin/board"; printf '#!/bin/sh\nexit 0\n' >"$T/bin/secretary"
printf '#!/bin/sh\nexit 0\n' >"$T/bin/accept"
chmod +x "$T/bin/"*
export PATH=$T/bin:$PATH REVIEW_DIR=$T/rv CARRY_GIT_DIR=$T/w GH=$T/bin/gh REPO=o/board PR_REPO=o/r
export BOARD=$T/bin/board SECRETARY=$T/bin/secretary ACCEPT_CMD=$T/bin/accept
export MANAGER_DUTIES_LOG=$T/duties.jsonl CLAUDECODE=1 CLAUDE_AGENT=claude
g() { [ "$(git -C "$T/w" rev-parse --show-toplevel 2>/dev/null)" = "$T/w" ] || { echo "FAIL: $T/w is not its own repo"; exit 1; }; git -C "$T/w" "$@" >/dev/null 2>&1; }
scen() {
  rm -rf "$T/o.git" "$T/w"
  git init -q --bare -b main "$T/o.git"; git clone -q "$T/o.git" "$T/w" 2>/dev/null
  g checkout -q -b main
  printf 'a\n' >"$T/w/a.txt"; printf 'b\n' >"$T/w/b.txt"; g add .; g commit -qm base; g push -q origin main
  g checkout -q -b pr; echo p >>"$T/w/a.txt"; g add .; g commit -qm pr1
  git -C "$T/w" rev-parse HEAD >"$T/okhead"
  g checkout -q main; echo m >>"$T/w/b.txt"; g add .; g commit -qm m1; g push -q origin main
  g checkout -q pr; g merge -q --no-edit origin/main
}
newhead() { git -C "$T/w" rev-parse HEAD >"$T/head"; g push -q -f origin "HEAD:refs/pull/7/head"; : >"$T/gh.log"; }
hm() { out=$(python3 -I "$T/tools/hand-merge-pr" 7 2>&1); rc=$?; }
mkok() { o=$(cat "$T/okhead"); rm -f "$T/rv/"*.ok; printf 'manager-ok #7 %s\n' "$o" >"$T/rv/pr-7-${o:0:12}.ok"; chmod 600 "$T/rv/pr-7-${o:0:12}.ok"; }
merged() { grep -q '^pr merge 7' "$T/gh.log"; }

scen; newhead; mkok; hm
t "OK file on the old head, main merged in, no OK review: refused" '[ $rc = 1 ] && ! merged && grep -q "touches protected paths" <<<"$out"'
scen; echo extra >>"$T/w/a.txt"; g add .; g commit -qm extra; newhead; mkok; hm
t "extra commit after the merge: refused, no merge" '[ $rc = 1 ] && ! merged && grep -q "touches protected paths" <<<"$out"'
scen; newhead; echo '1111111111111111111111111111111111111111' >"$T/okhead"; mkok; hm
t "OK on a head not in history: refused" '[ $rc = 1 ] && ! merged'
echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
