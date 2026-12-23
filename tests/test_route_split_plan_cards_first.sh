#!/usr/bin/env bash
# Split prompt tells the worker to file the newest Plan's
# "Card N:" items first (#2522, #1728).
cd "$(dirname "$0")/.." || exit 1
rules=$(python3 -I - <<'PY'
import importlib.machinery as m, sys
sys.path.insert(0, "tools")
mod = m.SourceFileLoader("rs", "tools/route-start").load_module()
print(mod.SPLIT_RULES.format(worker="w", n=1, k=2, tag="T"))
PY
)
fail=0
chk() { case "$rules" in *"$2"*) echo "PASS  $1";; *) echo "FAIL  $1"; fail=1;; esac; }
chk "rule names the Card N items" '"Card N:" items, propose each of them first'
chk "title as written" 'with the title as written'
chk "skip when main or an open PR has it" 'unless main already has it or an open PR touches its files'
chk "own ideas only for the slots left" 'only for the slots left'
chk "other rules kept" 'at least one sub-task and at most 2'
exit "$fail"
