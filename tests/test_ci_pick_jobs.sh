#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# Tests for tools/ci-pick-jobs (#1333): a main push
# is diffed against its first parent; schedule and
# workflow_dispatch run everything; doubt -> all.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
ok() { pass=$((pass + 1)); echo "ok   $1"; }
no() { fail=$((fail + 1)); echo "FAIL $1"; }
t() { if eval "$2"; then ok "$1"; else no "$1"; fi; }

# Fixture repo with copies of both tools.
R=$T/r
mkdir -p "$R/tools" "$R/modules/solo" "$R/wiki"
cp "$D/tools/ci-pick-jobs" "$D/tools/select-ci-jobs" "$R/tools/"
cat >"$R/w.yml" <<'Y'
on:
  push:
    paths: ["modules/**"]
jobs:
  solo:
    steps:
      - run: bash modules/solo/tests/t.sh
permissions: {}
Y
touch "$R/modules/solo/README.md" "$R/wiki/a.md"
g() { git -C "$R" -c user.name=t -c user.email=t@t "$@"; }
g init -q -b main
g add -A
g commit -qm base
# Second commit changes only the solo module.
echo x >"$R/modules/solo/x.sh"
g add -A
g commit -qm solo
ALL='jobs=["*"]'
# pick EVENT REF: run the tool in the fixture.
pick() {
  : >"$T/out"
  CI_WORKFLOW=$R/w.yml REPO_ROOT=$R GITHUB_EVENT_NAME=$1 \
    GITHUB_REF=$2 GITHUB_OUTPUT=$T/out \
    bash "$R/tools/ci-pick-jobs" >/dev/null 2>&1
  tail -n 1 "$T/out"
}
t "main push: first-parent diff -> only the changed job" \
  '[ "$(pick push refs/heads/main)" = "jobs=[\"solo\"]" ]'
t "schedule -> all" '[ "$(pick schedule refs/heads/main)" = "$ALL" ]'
t "workflow_dispatch -> all" \
  '[ "$(pick workflow_dispatch refs/heads/main)" = "$ALL" ]'
# A merge commit: diff is against the first parent only.
g checkout -q -b side
echo y >"$R/modules/solo/side.sh"; g add -A; g commit -qm side
g checkout -q main
echo z >"$R/wiki/z.md"; g add -A; g commit -qm wiki2
g merge -q --no-ff side -m merge
t "main merge commit: diff vs first parent (side solo file -> solo)" \
  '[ "$(pick push refs/heads/main)" = "jobs=[\"solo\"]" ]'
# Empty diff (an empty commit) fails open.
g commit -q --allow-empty -m empty
t "empty diff -> all" '[ "$(pick push refs/heads/main)" = "$ALL" ]'
# Only unwatched files fail open too.
echo q >"$R/wiki/c.md"; g add -A; g commit -qm wikionly
t "unwatched-only diff -> all" '[ "$(pick push refs/heads/main)" = "$ALL" ]'
# Root commit: no parent -> all.
g checkout -q --orphan fresh
g commit -q --allow-empty -m root
t "no first parent -> all" '[ "$(pick push refs/heads/main)" = "$ALL" ]'
t "branch push without origin/main -> all" \
  '[ "$(pick push refs/heads/feat)" = "$ALL" ]'

# Static: the real workflow. Skipped until the manager applies
# the workflow edit (worker tokens cannot push it, #1333).
W=$D/.github/workflows/test-modules.yml
if grep -q "tools/ci-pick-jobs" "$W"; then
  t "workflow: push paths list kept" \
    'grep -q "^    paths: \[\"modules/" "$W"'
  t "workflow: schedule trigger present" \
    'grep -q "^  schedule:" "$W" && grep -q "cron:" "$W"'
  t "workflow: workflow_dispatch kept" 'grep -q "^  workflow_dispatch:" "$W"'
  t "workflow: changes step uses ci-pick-jobs, no main shortcut" \
    'grep -q "tools/ci-pick-jobs" "$W" && ! grep -q "refs/heads/main \] && all" "$W"'
  t "workflow: main runs never cancelled" \
    'grep -q "cancel-in-progress: .{{ github.ref != .refs/heads/main. }}" "$W"'
  t "workflow: ci-pick-jobs is in the paths list" \
    'grep -q "\"tools/ci-pick-jobs\"" "$W"'
else
  echo "skip workflow checks: not yet switched to ci-pick-jobs"
fi

echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
