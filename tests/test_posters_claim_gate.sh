#!/bin/bash
# #1698 (B10 of #1420): answer-flag, hand-merge-pr and route-prs
# go through the evidence gate (decision 0140). Fake gh, fake
# check-claims hook ("fake model"), fake secretary; temp state.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
fail=0
check() { if eval "$2"; then echo "PASS  $1"; else echo "FAIL  $1: $out"; fail=1; fi; }
export STATE_DIR=$T/state; mkdir -p "$STATE_DIR"
printf '#!/bin/bash\n[ "$2" = repos/o/r/issues/5 ] && exit 0\nexit 1\n' >"$T/gh"
printf '#!/bin/bash\necho "$*" >>%s/sec.log\n' "$T" >"$T/sec"
printf '#!/bin/bash\necho "act $*" >>%s/sec.log\n' "$T" >"$T/act"
printf '#!/bin/bash\nexit 0\n' >"$T/hook"   # fake model: always agrees
chmod +x "$T/gh" "$T/sec" "$T/act" "$T/hook"
export GH=$T/gh CLAIM_GATE_HOOK=$T/hook SECRETARY=$T/sec ROUTE_ACT_CMD=$T/act
export ROUTE_FLAGS=$T/flags REPO=own/board
echo '{"card": 9, "kind": "flag"}' >"$T/flags"
AF=$ROOT/tools/answer-flag

# answer-flag
out=$("$AF" 9 "Fixed, all tests pass." 2>&1); rc=$?
check "answer-flag: uncited claim refused" "[ $rc -eq 2 ]"
check "answer-flag: refused means no post, no relabel" "[ ! -e $T/sec.log ]"
out=$("$AF" 9 "Fixed.
Evidence: o/r#5" 2>&1); rc=$?
check "answer-flag: cited claim posts and relabels" "[ $rc -eq 0 ] && grep -q '^say own/board#9' $T/sec.log && grep -q 'act relabel 9' $T/sec.log"
rm -f "$T/sec.log"
printf 'Fixed it.\n' >"$T/reply"
out=$("$AF" 9 -F "$T/reply" 2>&1); rc=$?
check "answer-flag -F: uncited refused" "[ $rc -eq 2 ] && [ ! -e $T/sec.log ]"
printf 'reason: test\nexpires: %s\n' $(( $(date +%s) + 600 )) >"$T/bg"
out=$(BREAK_GLASS_FILE=$T/bg "$AF" 9 "Fixed it." 2>&1); rc=$?
check "answer-flag: break-glass allows" "[ $rc -eq 0 ] && grep -q '^say own/board#9' $T/sec.log"
check "answer-flag: break-glass logged" "grep -q 'poster: answer-flag' $STATE_DIR/break-glass.log"

# hand-merge-pr: its lines state "merged", so they need evidence
G=$ROOT/tools/claim-gate
out=$(echo "PR 8 merged by hand: part of this card." | "$G" hand-merge-pr 2>&1); rc=$?
check "hand-merge-pr text without evidence refused (no exemption)" "[ $rc -eq 2 ]"
out=$(printf 'PR 8 merged by hand: part of this card.\nEvidence: o/r#5\n' | "$G" hand-merge-pr 2>&1); rc=$?
check "hand-merge-pr text with PR evidence allowed" "[ $rc -eq 0 ]"
check "hand-merge-pr adds Evidence to both say lines" "[ \$(grep -c '{ev}' $ROOT/tools/hand-merge-pr) -ge 2 ] && grep -qF 'Evidence: {env'  $ROOT/tools/hand-merge-pr"
check "hand-merge-pr no longer sets the exemption" "! grep -q 'CLAIM_GATE_MACHINE' $ROOT/tools/hand-merge-pr"

# route-prs only reads: it must not post anywhere
out=$(grep -nE '"(issue|pr)", *"(comment|create|review)"|secretary|--method.*(POST|PATCH)|-X.*POST' "$ROOT/tools/route-prs" | grep -v '^[0-9]*:[ ]*#')
check "route-prs posts nothing (nothing to gate)" "[ -z \"\$out\" ]"
exit $fail
