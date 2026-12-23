#!/bin/bash
# Tests for tools/check-protected-paths (#285): a PR touching a
# protected path is never self-merged (exit != 0), others pass.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
CK=${CK:-$D/tools/check-protected-paths}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
ok() { echo "ok   $1"; pass=$((pass+1)); }
no() { echo "FAIL $1"; fail=$((fail+1)); }
# r: run the checker on args, keep rc and output.
r() { "$CK" "$@" </dev/null >"$T/o" 2>"$T/e"; rc=$?; }

# ---- protected: one per CODEOWNERS group (real list) ----
for f in modules/claude/gsu-run/claude-sudo-window.sh \
  modules/claude/gsu-run/tests/new.sh \
  modules/claude/claude-user/create-claude-user.sh \
  modules/vps-builder/roles/vps_deploy_user/tasks/main.yml \
  tools/setup-worker-account \
  tools/as-worker tools/sync-worker-rules .gitattributes \
  tools/self-merge-pr tests/test_self_merge_pr.sh \
  wiki/howto/self-merge-worker-prs.md \
  modules/claude/continuous-work/block-sudo-probes.py \
  modules/claude/continuous-work/guard-protected-merge.py \
  .github/protected-tier-p \
  .github/CODEOWNERS .github/workflows/test-modules.yml \
  CODEOWNERS docs/CODEOWNERS tools/check-protected-paths \
  tests/test_check_protected_paths.sh \
  wiki/plans/workers-do-all-work.md \
  tools/hand-merge-pr tools/approve-pr tools/carry-pr-ok \
  tools/merge_lock.py tools/refresh_slot.py tools/build-merge-batch tools/deploy-main \
  tests/test_hand_merge_pr.sh tests/test_hand_merge_carry.sh \
  tests/test_approve_pr.sh tests/test_carry_pr_ok.sh \
  tests/test_build_merge_batch.sh tests/test_deploy_main.sh \
  tools/route-merge-green-prs tools/rerun-network-flakes \
  tools/merge_batch_tokens.py tests/test_route_merge_green_prs.sh \
  tests/test_rerun_network_flakes.sh tests/test_merge_batch_skip.sh \
  tools/merge_lock.py; do
  r "$f"
  if [ $rc = 1 ] && grep -q "^protected: " "$T/o"; then
    ok "P $f"; else no "P $f (rc $rc)"; fi
done

# ---- tier P only (#1552): exit 4, "tier-p:" lines ----
for f in tools/worker_card.py tools/review-worker-pr \
  tools/grade-worker-pr tools/route-prs tools/route-new-thing \
  wiki/processes/x.md wiki/howto/review-worker-prs.md \
  modules/review-agent/prompt.md \
  modules/claude/continuous-work/keep-working-on-stop.py \
  modules/claude/continuous-work/stop-rules/99-new.yaml \
  modules/claude/continuous-work/write-stop-rules-bundle.sh \
  modules/claude/office-watchdog/x modules/claude/alarm-agent/y \
  tools/worker-alarm ./tools/worker_card.py tools/../tools/route-act \
  tools/check-claims tools/secretary tools/keep-output \
  tools/claim_gate.py tools/claim-gate; do
  r "$f"
  if [ $rc = 4 ] && grep -q "^tier-p: " "$T/o" &&
    ! grep -q "^protected: " "$T/o"; then
    ok "TP $f"; else no "TP $f (rc $rc)"; fi
done
# both tiers -> tier S (1); a tier S glob beats tier P's route-*
r tools/route-prs tools/hand-merge-pr
if [ $rc = 1 ]; then ok "S+P -> 1"; else no "S+P ($rc)"; fi
r tools/route-merge-green-prs
if [ $rc = 1 ] && ! grep -q "^tier-p" "$T/o"; then
  ok "route-merge-green-prs stays S"; else no "rmgp ($rc)"; fi
TIER_P_FILE=$T/missing r tools/route-prs
if [ $rc = 0 ] && grep -q "no tier P list" "$T/e"; then
  ok "missing tier P list -> empty, warned"
else no "missing tier P ($rc)"; fi
printf 'tools/x\n' >"$T/tp"
TIER_P_FILE=$T/tp r README.md
if [ $rc = 2 ]; then ok "bad tier P line -> 2"
else no "bad tier P line ($rc)"; fi

# ---- not protected ----
for f in README.md tools/ship tools/board-copy wiki/lessons.md \
  modules/claude/continuous-work/claude-wake.timer \
  modules/claude/claude-user/README.md tools/route \
  wiki/plans/other.md xtools/worker_card.py \
  sub/.github/x tools/worker_card.py.bak; do
  r "$f"
  if [ $rc = 0 ] && [ ! -s "$T/o" ]; then
    ok "N $f"; else no "N $f (rc $rc)"; fi
done

# ---- a mixed PR: one protected file blocks it; stdin works ----
printf 'README.md\ntools/as-worker\nwiki/lessons.md\n' >"$T/in"
"$CK" <"$T/in" >"$T/o" 2>&1; rc=$?
if [ $rc = 1 ] && [ "$(cat "$T/o")" = "protected: tools/as-worker" ]
then ok "mixed PR on stdin -> blocked, names the file"
else no "mixed PR on stdin (rc $rc)"; fi

# ---- fail closed ----
r
if [ $rc = 2 ]; then ok "no files -> 2"; else no "no files ($rc)"; fi
for bad in 'tools/x @o' '/a/!b @o' '/a/[ab] @o'; do
  printf '%s\n' "$bad" >"$T/co"
  CODEOWNERS_FILE=$T/co r README.md
  if [ $rc = 2 ]; then ok "bad line '$bad' -> 2"
  else no "bad line '$bad' ($rc)"; fi
done
printf '# only comments\n\n' >"$T/co"
CODEOWNERS_FILE=$T/co r README.md
if [ $rc = 2 ]; then ok "empty list -> 2"; else no "empty ($rc)"; fi
CODEOWNERS_FILE=$T/missing r README.md
if [ $rc = 2 ]; then ok "missing file -> 2"; else no "missing ($rc)"; fi

# ---- pattern forms (GitHub: "/dir" without "/" covers its files) ----
printf '/a/dir @o\n/b/** @o\n/c/*.sh @o\n' >"$T/co"
for c in 1:a/dir 1:a/dir/x/y 0:a/dirx 1:b/q/r 0:bb/q \
  1:c/x.sh 0:c/d/x.sh 0:c/x.shx; do
  CODEOWNERS_FILE=$T/co r "${c#*:}"
  if [ $rc = "${c%%:*}" ]; then ok "form ${c#*:} -> $rc"
  else no "form ${c#*:} ($rc)"; fi
done

# ---- every CODEOWNERS pattern matches a tracked file ----
# A typo would protect nothing, silently.
if git -C "$D" rev-parse --git-dir >/dev/null 2>&1; then
  git -C "$D" ls-files >"$T/all"
  # The checker's own test file and CODEOWNERS may be untracked in a
  # fresh worktree; add them so the check does not depend on staging.
  printf '%s\n' .github/CODEOWNERS .github/protected-tier-p \
    tests/test_check_protected_paths.sh \
    tools/check-protected-paths >>"$T/all"
  cat "$D/.github/CODEOWNERS" "$D/.github/protected-tier-p" |
  grep -v '^#' | awk 'NF{print $1}' |
  while read -r p; do
    case $p in /CODEOWNERS|/docs/CODEOWNERS) continue ;; esac
    echo "$p @o" >"$T/co"
    CODEOWNERS_FILE=$T/co "$CK" <"$T/all" >/dev/null 2>&1
    if [ $? = 1 ]; then echo "ok   live $p"
    else echo "FAIL stale $p"; fi
  done >"$T/live"
  cat "$T/live"
  pass=$((pass+$(grep -c '^ok' "$T/live")))
  fail=$((fail+$(grep -c '^FAIL' "$T/live")))
fi

# ---- a bare PR number fails closed (#1250) ----
for a in 981 '#981'; do
  r "$a"
  if [ $rc = 2 ] && grep -q 'looks like a PR number' "$T/e" && [ ! -s "$T/o" ]; then
    ok "PR number arg $a"; else no "PR number arg $a (rc $rc)"; fi
  printf '%s\n' tools/self-merge-pr "$a" | "$CK" >"$T/o" 2>"$T/e"; rc=$?
  if [ $rc = 2 ] && grep -q 'looks like a PR number' "$T/e"; then
    ok "PR number stdin $a"; else no "PR number stdin $a (rc $rc)"; fi
done
mkdir "$T/tree"
: >"$T/tree/777"
(cd "$T/tree" && "$CK" 777 >"$T/o" 2>"$T/e"); rc=$?
if [ $rc = 0 ] && [ ! -s "$T/e" ]; then ok "digits-only real file is a path"
else no "digits-only real file (rc $rc)"; fi

echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
