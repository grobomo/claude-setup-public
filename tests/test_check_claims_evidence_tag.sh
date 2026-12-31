#!/usr/bin/env bash
# Tests #4084: an "(evidence N)" tag picks the entry in code; the model's
# pick is ignored, the verbatim pass runs on entry N first, and a
# "Plan:" spec is no result claim for claim-gate.
# Usage: bash tests/test_check_claims_evidence_tag.sh
set -u
. "$(dirname "$0")/lib/hermetic-header.sh"
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
E1="$ROOT/tests/.cet-1.$$.tmp"; E2="$ROOT/tests/.cet-2.$$.tmp"
trap 'rm -rf "$T" "$E1" "$E2"' EXIT INT TERM
export CHECK_CLAIMS_STATE=$T/st CHECK_CLAIMS_TIMEOUT=4 PAIN_CMD=true
export CHECK_CLAIMS_MODEL="python3 -I $T/fake.py"
R1=${E1#"$ROOT/"}; R2=${E2#"$ROOT/"}; export R1 R2
cat > "$T/fake.py" <<'PY'
import json, os, re, sys
s = sys.stdin.read()
if "list the factual claims" in s:
    # always picks entry 2 (wrong), quote = the text in marks, else the line
    out = []
    for l in s.splitlines():
        m = re.search(r'"[^"]+"', l)
        if "(evidence" in l:
            if os.environ.get("MARKQ") == "2":
                for q in re.findall(r'"[^"]+"', l):
                    out.append({"claim": "c", "quote": q, "evidence": os.environ["R2"]})
                continue
            out.append({"claim": "c", "quote": m.group(0) if m and os.environ.get("MARKQ") else l.strip(), "evidence": os.environ["R2"]})
    print(json.dumps({"claims": out})); sys.exit(0)
if "TWOFACT" in os.environ:
    cl, rest = s.split("CLAIM:", 1)[1].split("\n", 1)
    ok = all(w in rest for w in ("ALPHA", "BETA", "GAMMA") if w in cl)
    print(json.dumps({"verdict": "yes" if ok else "no"})); sys.exit(0)
open(os.environ["LOG"], "a").write("verdict-call\n")
print(json.dumps({"verdict": "yes" if "GOODMARK" in s else "no"}))
PY
export LOG=$T/calls
echo "the suite output says passed 25, failed 0 of the suite GOODMARK" > "$E1"
echo "unrelated other text" > "$E2"
cc() { python3 -I "$ROOT/tools/check-claims" "$T/reply" 2>"$T/err"; }
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1 (err: $(cat "$T/err"))"; fail=$((fail+1)); fi; }
# wrong-entry case 1: verbatim quote in entry 1, model names entry 2
printf '%s\n' 'Result: "passed 25, failed 0 of the suite" is shown (evidence 1)' "Evidence: $R1 $R2" > "$T/reply"
MARKQ=1 cc; check "verbatim quote, tag 1, model picks 2: allow" '[ $? -eq 0 ]'
check "no model verdict call" '[ ! -e "$LOG" ]'
# wrong-entry case 2: not verbatim; the model must be shown entry 1
printf '%s\n' 'The suite is green (evidence 1)' "Evidence: $R1 $R2" > "$T/reply"
rm -f "$LOG"; unset MARKQ
cc; check "paraphrase, tag 1, model picks 2: judged on entry 1: allow" '[ $? -eq 0 ]'
check "two verdict calls (majority, #4252)" '[ "$(wc -l < "$LOG")" = 2 ]'
# the tag wins even when the model is right about another entry
printf '%s\n' 'The suite is green (evidence 2)' "Evidence: $R1 $R2" > "$T/reply"
cc; check "tag 2 points at unrelated entry: refused" '[ $? -eq 1 ]'
printf '%s\n' 'The suite is green (evidence 7)' "Evidence: $R1 $R2" > "$T/reply"
cc; check "tag beyond the entries: model pick used (entry 2, unrelated): refused" '[ $? -eq 1 ]'
# claim-gate: Plan: spec is exempt, a result line is not
export STATE_DIR=$T/gs; mkdir -p "$STATE_DIR"
printf '#!/bin/bash\nexit 0\n' > "$T/hook"; chmod +x "$T/hook"; export CLAIM_GATE_HOOK=$T/hook
G="$ROOT/tools/claim-gate"
printf '%s\n' '[L4] Plan: the bug is fixed when X. Done when tests pass.' | "$G" t >"$T/out" 2>&1
check "Plan: spec with fixed/Done when: allowed" '[ $? -eq 0 ]'
printf '%s\n' '## Plan' 'it will be fixed' '## Result' 'the bug is fixed' | "$G" t >"$T/out" 2>&1
check "result after a ## Plan section: still refused" '[ $? -eq 2 ]'
printf '%s\n' 'Plan: the bug is fixed when X.' '' 'The bug is fixed.' | "$G" t >"$T/out" 2>&1
check "result paragraph after an inline Plan: line: still refused" '[ $? -eq 2 ]'
printf '%s\n' 'Plan:' '- it will be fixed' '- Done when tests pass' '' 'The bug is fixed.' | "$G" t >"$T/out" 2>&1
check "bare Plan: then a list then a result: result still refused" '[ $? -eq 2 ]'
printf '%s\n' 'Plan:' '- it will be fixed' '- Done when tests pass' | "$G" t >"$T/out" 2>&1
check "bare Plan: with its list only: allowed" '[ $? -eq 0 ]'
# #4124: result words inside a Plan block are checked
printf '%s\n' 'Plan:' 'Fixed it. All 40 tests pass.' | "$G" t >"$T/out" 2>&1
check "bare Plan: then result on next line: refused" '[ $? -eq 2 ]'
printf '%s\n' '[L4 claude] Plan: fixed, all tests pass.' | "$G" t >"$T/out" 2>&1
check "tagged Plan: with a result: refused" '[ $? -eq 2 ]'
printf '%s\n' 'Plan: next step. The bug is fixed.' | "$G" t >"$T/out" 2>&1
check "result sentence in a Plan: paragraph: refused" '[ $? -eq 2 ]'
printf '%s\n' 'Fixed it after the rebase, all tests pass.' | "$G" t >"$T/out" 2>&1
check "'Fixed it after the rebase, all tests pass.': refused (pass is not guarded)" '[ $? -eq 2 ]'
python3 -I - "$ROOT/modules/runner/start-planner-run" > "$T/render" <<'PY'
import importlib.machinery as m, importlib.util as u, sys
ld = m.SourceFileLoader("spr", sys.argv[1])
mod = u.module_from_spec(u.spec_from_loader("spr", ld)); ld.exec_module(mod)
it = {"step": "S1", "title": "Check results in Plan blocks",
      "problem": "The gate hides a whole Plan block.",
      "found": "tools/claim_gate.py:44 says a block is hidden.",
      "approach": "Split into sentences; the gate will check each.",
      "files": ["tools/claim_gate.py"],
      "accept": "tests/x.sh prints ok."}
print(mod.render([it], False), end="")
PY
"$G" t < "$T/render" >"$T/out" 2>&1
check "real start-planner-run render(): allowed" '[ $? -eq 0 ]'
printf '%s\n' "Plan: x" "Done when: grep -n 'decision 0259' tools/route-cards-to-workers prints nothing and grep -c 'decision 0261' prints 2; tests/test_route_p0_overflow.sh still passes." | "$G" t >"$T/out" 2>&1
check "real manager Done when spec line: allowed" '[ $? -eq 0 ]'
printf '%s\n' 'The bug is fixed.' | "$G" t >"$T/out" 2>&1
check "plain result without evidence: refused" '[ $? -eq 2 ]'
# #4114: a line with two tags maps each quote to the tag after it
TE() { python3 -I - "$ROOT/tools/check-claims" "$1" "$2" <<'PY' 2>&1
import importlib.machinery as m, importlib.util as u, sys
ld = m.SourceFileLoader("cc", sys.argv[1])
mod = u.module_from_spec(u.spec_from_loader("cc", ld)); ld.exec_module(mod)
try:
    print(mod.tagged_entry(sys.argv[2], sys.argv[3]))
except mod.Refuse:
    print("refuse")
PY
}
two='A is "x1" (evidence 1). B is "y2" (evidence 2).'
r1=$(TE '"x1"' "$two"); r2=$(TE '"y2"' "$two")
r3=$(TE '"z3"' '(evidence 1) (evidence 2) then "z3"')
r4=$(TE '"z3"' '(evidence 1) then "z3"')
export r1 r2 r3 r4
check "two tags: x1 -> 1" '[ "$r1" = 1 ]'
check "two tags: y2 -> 2" '[ "$r2" = 2 ]'
check "two tags, none after quote: refused" '[ "$r3" = refuse ]'
check "one tag before quote: kept (1)" '[ "$r4" = 1 ]'
# #4513: an Evidence: line that opens a numbered list starts at entry 1
EE() { cat > "$T/ee.in"; python3 -I - "$ROOT/tools/check-claims" "$T/ee.in" <<'PY' 2>&1
import importlib.machinery as m, importlib.util as u, sys
ld = m.SourceFileLoader("cc", sys.argv[1])
mod = u.module_from_spec(u.spec_from_loader("cc", ld)); ld.exec_module(mod)
print(" ".join(mod.evidence_entries(open(sys.argv[2]).read())))
PY
}
own=$(printf 'Evidence:\n1. %s\n2. %s\n' "$R1" "$R2" | EE)
inl=$(printf 'Evidence: 1. %s\n2. %s\n' "$R1" "$R2" | EE)
inp=$(printf 'Evidence: 1) %s\n2) %s\n' "$R1" "$R2" | EE)
one=$(printf 'Evidence: 1. %s 2. %s\n' "$R1" "$R2" | EE)
export own inl inp one
check "own-line numbered list: two paths" '[ "$own" = "$R1 $R2" ]'
check "inline numbered list: same two paths" '[ "$inl" = "$own" ]'
check "inline 1) form: same two paths" '[ "$inp" = "$own" ]'
check "entries 1 and 2 on one Evidence: line: same two paths" '[ "$one" = "$own" ]'
printf '%s\n' 'The suite is green (evidence 2)' "Evidence: 1. $R1" "2. $R2" > "$T/reply"
cc; check "inline list, tag 2 judged against the second file: refused" '[ $? -eq 1 ]'
printf '%s\n' 'The suite is green (evidence 1)' "Evidence: 1. $R1" "2. $R2" > "$T/reply"
cc; check "inline list, tag 1 judged against the first file: allow" '[ $? -eq 0 ]'
# #4600: each tagged fact of one line is judged on its own entry
echo "ALPHA is here" > "$E1"; echo "BETA is here" > "$E2"
export TWOFACT=1 MARKQ=2
printf '%s\n' '"ALPHA found" (evidence 1) and "BETA found" (evidence 2)' "Evidence: $R1 $R2" > "$T/reply"
cc; check "two facts, entries 1 and 2, both true: allow" '[ $? -eq 0 ]'
printf '%s\n' '"ALPHA found" (evidence 1) and "GAMMA found" (evidence 2)' "Evidence: $R1 $R2" > "$T/reply"
cc; check "two facts, second false: refused" '[ $? -eq 1 ]'
echo "pass=$pass fail=$fail"; [ "$fail" = 0 ]
