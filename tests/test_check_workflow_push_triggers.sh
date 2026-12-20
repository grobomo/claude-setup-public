#!/usr/bin/env bash
# Tests for tools/check-workflow-push-triggers (#1438): no workflow
# may have an unrestricted push next to pull_request (two runs per
# PR push), except scan-private-data.yml.
# Usage: bash tests/test_check_workflow_push_triggers.sh
# shellcheck disable=SC2016,SC2034
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
C=$ROOT/tools/check-workflow-push-triggers
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
run() { out=$(python3 -I "$C" "$@" 2>&1); rc=$?; }
# yml NAME BODY: write fixture NAME.yml, print its path
yml() { printf '%s\n' "$2" > "$T/$1.yml"; echo "$T/$1.yml"; }

f=$(yml both 'on:
  push:
    paths: ["a/**"]
  pull_request:
    paths: ["a/**"]
jobs: {}')
run "$f"
check "1 push without branches + pull_request fails" '[ $rc -eq 1 ] && [[ "$out" == *"both.yml: push has no branches"* ]]'

f=$(yml main 'on:
  push:
    branches: [main]  # PRs via pull_request
    paths: ["a/**"]
  pull_request:
  workflow_dispatch:
jobs: {}')
run "$f"
check "2 push on main only passes" '[ $rc -eq 0 ] && [ -z "$out" ]'

f=$(yml pushonly 'on:
  push:
  workflow_dispatch:')
run "$f"
check "3 push without pull_request passes" '[ $rc -eq 0 ]'

f=$(yml inline 'on: [push, pull_request]')
run "$f"
check "4 inline on: list fails" '[ $rc -eq 1 ] && [[ "$out" == *inline.yml* ]]'

f=$(yml late 'on:
  pull_request:
    branches: [main]
  push:
    paths: ["x"]')
run "$f"
check "5 branches under pull_request does not cover push" '[ $rc -eq 1 ]'

mkdir -p "$T/x"
printf 'on:\n  push:\n  pull_request:\n' > "$T/x/scan-private-data.yml"
run "$T/x/scan-private-data.yml"
check "6 scan-private-data is the named exception" '[ $rc -eq 0 ]'

cd "$ROOT" && run
check "7 repo workflows are clean" '[ $rc -eq 0 ]'

echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
