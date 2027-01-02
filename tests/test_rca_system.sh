#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4782: every new wiki/rca page has "System that prevents it" (lint + delegate gate).
# Run: bash tests/test_rca_system.sh
cd "$(dirname "$0")/.." || exit 1
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
fail=0
t() { local n=$1; shift
  if "$@"; then echo "ok - $n"; else echo "FAIL - $n"; fail=1; fi; }
good='# RCA: x

## Symptom
s

## System that prevents it
Enforced by: tools/check-rca-system (dl-0123abcd)
Proof signal: pages added without the part per week: 0
Check: tools/check-rca-system

## Fix
f'
mk() { mkdir -p "$1/wiki/rca"; printf '%s\n' "$3" >"$1/wiki/rca/$2"; }
R=$D/r
mk "$R" 0001-old-page.md "# old page, no part"
mk "$R" 0192-last-old.md "# old page 192"
mk "$R" 0200-good.md "$good"
tools/check-rca-system "$R" >"$D/o"; t "good + old pages pass" [ $? = 0 ]
for v in 'no-section:## Symptom' \
  'no-enforced:Proof signal: repeats per week: 0' \
  'no-proof:Enforced by: tools/x' \
  'enforced-vague:Enforced by: be careful\nProof signal: repeats per week: 0' \
  'proof-no-number:Enforced by: tools/x\nProof signal: fewer repeats please' \
  'proof-short:Enforced by: tools/x\nProof signal: zero' \
  'no-check:Enforced by: tools/x\nProof signal: repeats per week: 0' \
  'check-shell:Enforced by: tools/x\nProof signal: repeats per week: 0\nCheck: rm -rf x' \
  'check-manual-bare:Enforced by: tools/x\nProof signal: repeats per week: 0\nCheck: manual' ; do
  n=${v%%:*}; body=${v#*:}
  P=$D/p-$n; mk "$P" 0201-bad.md "$(printf '# RCA\n\n## System that prevents it\n%b\n\n## Fix\nf' "$body")"
  [ "$n" = no-section ] && mk "$P" 0201-bad.md "# RCA
## Symptom
s"
  tools/check-rca-system "$P" >"$D/o"; rc=$?
  t "$n refused" [ "$rc" = 1 ]
  t "$n names the page" grep -q 0201-bad "$D/o"
done
# the part outside its section does not count
P=$D/p-outside; mk "$P" 0202-outside.md "# RCA
## System that prevents it
nothing here
## Fix
Enforced by: tools/x
Proof signal: repeats per week: 0"
tools/check-rca-system "$P" >/dev/null; t "lines outside the section refused" [ $? = 1 ]
# dl- key counts as Enforced by
P=$D/p-dl; mk "$P" 0203-dl.md "# RCA
## System that prevents it
Enforced by: dl-7646600c
Proof signal: repeats per month: 0
Check: manual nothing measures it yet"
tools/check-rca-system "$P" >/dev/null; t "dl- key accepted" [ $? = 0 ]
# the real tree is clean
tools/check-rca-system >"$D/o"; t "real wiki/rca clean" [ $? = 0 ]
# delegate gate: a tree copy with fixture pages
T=$D/tree; mkdir -p "$T/tools"
cp tools/delegate tools/delegate_steps.py tools/delegate_ledger.py tools/rca_system.py "$T/tools/"
mkdir -p "$T/modules/runner"; cp modules/runner/delegate_spec.py modules/runner/spec_brief.py "$T/modules/runner/"
mk "$T" 0001-old-page.md "# old"
mk "$T" 0300-bad.md "# RCA bad"
mk "$T" 0301-good.md "$good"
export STATE_DIR=$D/s
"$T/tools/delegate" --draft "Fix timer. RCA: wiki/rca/0300-bad.md" 2>"$D/e" >/dev/null; rc=$?
t "gate refuses a page without the part ($rc)" [ "$rc" = 2 ]
t "gate says what is missing" grep -q "System that prevents it" "$D/e"
"$T/tools/delegate" --draft "Fix timer. RCA: wiki/rca/0301-good.md" >/dev/null 2>&1; rc=$?
t "gate accepts a page with the part ($rc)" [ "$rc" = 0 ]
"$T/tools/delegate" --draft "Fix timer. RCA: wiki/rca/0001-old-page.md" >/dev/null 2>&1; rc=$?
t "gate accepts an old page ($rc)" [ "$rc" = 0 ]
exit $fail
