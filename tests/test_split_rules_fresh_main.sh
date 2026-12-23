#!/usr/bin/env bash
# Split prompt reads a fresh origin/main,
# not the last PR branch (#2430, #1728).
cd "$(dirname "$0")/.." || exit 1
pass=0 fail=0
ok() { echo "PASS  $1"; pass=$((pass+1)); }
no() { echo "FAIL  $1"; fail=$((fail+1)); }
# Print the first "How:" bullet of SPLIT_RULES.
first=$(python3 -I - <<'PY'
import importlib.machinery as m, sys
sys.path.insert(0, "tools")
mod = m.SourceFileLoader(
    "rs", "tools/route-start").load_module()
how = mod.SPLIT_RULES.split("How:\n", 1)[1]
print(how.split("\n", 1)[0])
PY
)
case "$first" in
*"git fetch, then git switch --detach origin/main"*)
  ok "first step: switch to origin/main";;
*) no "first step lacks the switch: $first";;
esac
case "$first" in
*"git show origin/main:PATH"*"git grep PATTERN origin/main"*)
  ok "fallback when the switch fails";;
*) no "no fallback for a failed switch";;
esac
case "$first" in
*"say so in your last message"*)
  ok "fallback is reported";;
*) no "fallback is not reported";;
esac
echo "pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
