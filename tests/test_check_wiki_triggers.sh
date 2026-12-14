#!/bin/bash
# #438: check-wiki must run on pull_request with the same
# paths as push, so a bad page fails the PR, not main.
# Optional arg: workflow file (default: the real one).
D=$(cd "$(dirname "$0")/.." && pwd)
W=${1:-$D/.github/workflows/check-wiki.yml}
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
paths() { # paths line under trigger $1
  awk -v t="  $1:" '$0==t{f=1;next} f&&/^    paths:/{print;exit} /^  [a-z_]+:/{f=0}' "$W"
}
push=$(paths push); pr=$(paths pull_request)
if [ -n "$push" ]; then ok "push has paths"
else no "push has no paths"; fi
if [ -n "$pr" ]; then ok "pull_request has paths"
else no "pull_request trigger missing"; fi
if [ -n "$pr" ] && [ "$push" = "$pr" ]; then ok "same paths"
else no "paths differ"; fi
exit $fail
