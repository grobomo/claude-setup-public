#!/bin/bash
# Tests #1698 (B10 of #1420): answer-flag and hand-merge-pr put their
# replies through the evidence gate; route-prs posts nothing. Fake gh
# and fake model (check-claims runs for real); fake secretary and
# route-act record calls. No network, temp state dir.
# shellcheck disable=SC2016
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
export STATE_DIR=$T/state CHECK_CLAIMS_STATE=$T/cstate; mkdir -p "$STATE_DIR"
unset CLAIM_GATE_HOOK BREAK_GLASS_FILE CLAIM_GATE_MACHINE
printf '#!/bin/bash\n[ "$2" = repos/o/r/issues/7 ] && exit 0\nexit 1\n' >"$T/gh"; chmod +x "$T/gh"
export GH=$T/gh CHECK_CLAIMS_GH=$T/gh
# fake model: lists one claim resting on tools/claim-gate:1; verdict from FAKE_VERDICT
cat >"$T/fake.py" <<'PY'
import json, os, sys
s = sys.stdin.read()
if "list the factual claims" in s:
    print(json.dumps({"claims": [{"claim": "merged", "quote": "merged",
                                   "evidence": "tools/claim-gate:1"}]}))
else:
    print(json.dumps({"verdict": os.environ.get("FAKE_VERDICT", "yes")}))
PY
export CHECK_CLAIMS_MODEL="python3 -I $T/fake.py"
printf '#!/bin/bash\necho "$*" >>%s/log\n' "$T" >"$T/sec"
printf '#!/bin/bash\necho "act $*" >>%s/log\n' "$T" >"$T/act"
chmod +x "$T/sec" "$T/act"
echo '{"card": 5, "kind": "flag"}' >"$T/flags"
export SECRETARY=$T/sec ROUTE_ACT_CMD=$T/act ROUTE_FLAGS=$T/flags
af() { rm -f "$T/log"; out=$("$ROOT/tools/answer-flag" 5 "$@" 2>&1); rc=$?; }
posted() { grep -q '^say #5' "$T/log" 2>/dev/null; }

# answer-flag
af "go on, no result here"
check "answer-flag: plain reply posts" "[ \$rc -eq 0 ] && posted"
af "The bug is merged."
check "answer-flag: uncited claim refused, nothing posted, no relabel" "[ \$rc -eq 2 ] && ! [ -e $T/log ]"
af "The bug is merged.
Evidence: o/r#7"
check "answer-flag: cited claim posts and relabels" "[ \$rc -eq 0 ] && posted && grep -q 'act relabel 5' $T/log"
out=$(CHECK_CLAIMS_STATE=$T/cs2 FAKE_VERDICT=no "$ROOT/tools/answer-flag" 5 "The bug is merged.
Evidence: o/r#7" 2>&1); rc=$?
check "answer-flag: the model's no refuses" "[ \$rc -eq 2 ] && echo \"\$out\" | grep -q 'check-claims refused'"
printf 'The bug is merged.\n' >"$T/body"
af -F "$T/body"
check "answer-flag -F: uncited claim refused" "[ \$rc -eq 2 ] && ! [ -e $T/log ]"
CLAIM_GATE_MACHINE=answer-flag af "The bug is merged."
check "answer-flag: a stray CLAIM_GATE_MACHINE exempts nothing" "[ \$rc -eq 2 ]"
now=$(date +%s)
printf 'reason: test\nexpires: %s\n' $((now+600)) >"$STATE_DIR/break-glass-pipeline"
af "The bug is merged."
check "answer-flag: break-glass flag allows" "[ \$rc -eq 0 ] && posted"
check "answer-flag: break-glass use is logged" "grep -q 'break-glass used: claim_gate | reason: test | poster: answer-flag' $STATE_DIR/break-glass.log"
rm -f "$STATE_DIR/break-glass-pipeline" "$STATE_DIR/break-glass.log"

# hand-merge-pr: say_note (the python function after_merge calls)
hm() { rm -f "$T/log"; out=$(PR_REPO=o/r python3 -I - "$@" 2>&1 <<PY
import importlib.machinery, importlib.util, sys
l = importlib.machinery.SourceFileLoader("h", "$ROOT/tools/hand-merge-pr")
m = importlib.util.module_from_spec(importlib.util.spec_from_loader("h", l)); l.exec_module(m)
sys.exit(m.say_note("$T/sec", "o/board#50", "PR " + sys.argv[1] + " merged by hand: fine.", sys.argv[1]))
PY
); rc=$?; export rc; }
hm 7
check "hand-merge-pr: note cites its PR and posts" "[ \$rc -eq 0 ] && grep -q 'say --no-ask o/board#50 PR 7 merged by hand' $T/log && grep -q 'Evidence: o/r#7' $T/log"
hm 99
check "hand-merge-pr: PR that does not exist: refused, nothing posted" "[ \$rc -ne 0 ] && ! [ -e $T/log ] && echo \"\$out\" | grep -q 'refused by the evidence gate'"
CHECK_CLAIMS_STATE=$T/cs3 FAKE_VERDICT=no hm 7
check "hand-merge-pr: the model's no refuses" "[ \$rc -eq 1 ] && ! [ -e $T/log ]"
printf 'reason: test\nexpires: %s\n' $((now+600)) >"$STATE_DIR/break-glass-pipeline"
FAKE_VERDICT=no hm 99
check "hand-merge-pr: break-glass flag allows" "[ \$rc -eq 0 ] && [ -e $T/log ]"
check "hand-merge-pr: break-glass use is logged" "grep -q 'poster: hand-merge-pr' $STATE_DIR/break-glass.log"
rm -f "$STATE_DIR/break-glass-pipeline"
check "hand-merge-pr: no exemption left in the gate" "! grep -q hand-merge-pr $ROOT/tools/claim_gate.py"

# route-prs: reads only
out=$(grep -nE '(gh|GH\}?)[" ,]+(issue|pr)[" ,]+(comment|create|review)|"(issue|pr)", "(comment|create|review)"|-X", "POST"|"say"|SECRETARY' "$ROOT/tools/route-prs")
check "route-prs posts nothing (no comment, review, POST or secretary call)" "[ -z \"\$out\" ]"
echo "pass=$pass fail=$fail"; [ $fail -eq 0 ]
