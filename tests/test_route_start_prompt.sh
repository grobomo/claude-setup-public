#!/usr/bin/env bash
# Worker prompt asks for a "How to test" PR
# section (#451: the router posts it).
cd "$(dirname "$0")/.." || exit 1
pass=0 fail=0
ok() { echo "PASS  $1"; pass=$((pass+1)); }
no() { echo "FAIL  $1"; fail=$((fail+1)); }
P=tools/route-start
if grep -qF '"## How to test" section' "$P"
then ok "prompt asks for How to test"
else no "prompt lacks How to test"; fi
if grep -qF 'Tap ok if it works, problem if not.' "$P"
then ok "prompt gives the ok|problem line"
else no "prompt lacks the ok|problem line"; fi
if grep -qF 'tools/next-wiki-number wiki/rca' "$P"
then ok "prompt names next-wiki-number"
else no "prompt lacks next-wiki-number"; fi
if grep -qF "FLAG: can't do: WHY" "$P"
then ok "no-plan prompt tells the worker how to hand back (#830)"
else no "prompt lacks the can't-do flag"; fi
if grep -qF 'tools/grade-worker-pr --fix-stat BODYFILE' "$P"
then ok "prompt runs --fix-stat before preflight (#926)"
else no "prompt lacks --fix-stat"; fi
echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
