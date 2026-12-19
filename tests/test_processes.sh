#!/bin/bash
# Tests for the process loader, tools/lint-processes and the
# own-process check (#1242).
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
W=${W:-$D/tools}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
ok() { echo "ok   $1"; pass=$((pass+1)); }
no() { echo "FAIL $1"; fail=$((fail+1)); }
ck() { if [ "$2" = "$3" ]; then ok "$1"; else no "$1 (got '$2')"; fi; }

mkdir -p "$T/r/wiki/processes" "$T/r/tools"
P=$T/r/wiki/processes
good() { # NAME SINGLE FIRST
cat > "$P/$1.md" <<EOT
# Process: $1
Version: 3
Use when: a $1 card
Single: $2
First: $3
## Steps
1. Do it.
   Check: it shows.
## Helpers
- \`tools/h\`: helper
## Limits
- Never.
## Evidence
### One
## Done when
- done
EOT
}
good deploy yes yes
good qa no no
echo "# Process: bad" > "$P/bad.md"
echo "x" > "$T/r/tools/h"
git -C "$T/r" init -q
git -C "$T/r" add tools/h
py() { python3 -I -c "
import sys
sys.path.insert(0, '$W')
import worker_card as w
R = '$T/r'
$1" 2>"$T/err"; }

ck "T1 good file" "$(py "p = w.process_for(['x','deploy'], R); print(p['name'], p['version'], p['single'], p['first'], len(p['hash']))")" "deploy 3 True True 8"
ck "T2 sections" "$(py "print(sorted(w.process_for(['qa'], R)['sections']))")" "['Done when', 'Evidence', 'Helpers', 'Limits', 'Steps']"
ck "T3 no label" "$(py "print(w.process_for(['x'], R))")" "None"
ck "T4 bad file fails open" "$(py "print(w.process_for(['bad'], R))")" "None"
grep -q "^process: bad file bad" "$T/err" && ok "T5 bad file logged" || no "T5 log"
ck "T6 two labels" "$(py "print(w.process_for(['qa','deploy'], R), w.process_names(['qa','deploy'], R))")" "None ['deploy', 'qa']"
grep -q "two processes: deploy, qa" "$T/err" && ok "T7 two logged" || no "T7 log"
ck "T8 traversal label" "$(py "print(w.process_for(['../x'], R), w.process_names(['README'], R))")" "None []"
printf '\xff\xfe' > "$P/junk.md"
ck "T9 binary file" "$(py "print(w.process_for(['junk'], R))")" "None"
ck "R1 single held" "$(py "print(w.process_rules('deploy', ['deploy'], R))")" "{'single': True, 'first': True, 'held': True}"
ck "R2 single free" "$(py "print(w.process_rules('deploy', ['qa'], R)['held'])")" "False"
ck "R3 not single" "$(py "print(w.process_rules('qa', ['qa'], R))")" "{'single': False, 'first': False, 'held': False}"
ck "R4 unknown" "$(py "print(w.process_rules('nope', ['nope'], R))")" "{'single': False, 'first': False, 'held': False}"

L=$D/tools/lint-processes
rm -f "$P/bad.md" "$P/junk.md"
out=$("$L" "$P"); ck "N1 lint clean" "$? $out" "0 ok   processes"
lint() { "$L" "$P" >"$T/o" 2>&1; echo $?; }
sed -i 's/^Version: 3/Version: x/' "$P/qa.md"
ck "N2 bad version" "$(lint)" 1; grep -q "qa.md: Version" "$T/o" && ok "N2b msg" || no "N2b"
good qa no no
sed -i 's/   Check: it shows.//' "$P/qa.md"
ck "N3 step w/o check" "$(lint)" 1
good qa no no
sed -i 's#tools/h#tools/gone#' "$P/qa.md"
ck "N4 missing helper" "$(lint)" 1
good qa no no
echo y > "$T/r/tools/untracked"; sed -i 's#tools/h#tools/untracked#' "$P/qa.md"
ck "N5 untracked helper" "$(lint)" 1; grep -q "not tracked" "$T/o" && ok "N5b msg" || no "N5b"
good qa no no
yes -- "- x" | head -70 >> "$P/qa.md"
ck "N6 too long" "$(lint)" 1; grep -q "lines, max 80" "$T/o" && ok "N6b msg" || no "N6b"
good qa no no
sed -i '/^## Limits/d' "$P/qa.md"
ck "N7 missing section" "$(lint)" 1
good qa no no
sed -i 's#`tools/h`#`../h`#' "$P/qa.md"
ck "N8 dotdot helper" "$(lint)" 1
ck "N9 real tree" "$("$L" >/dev/null; echo $?)" 0

C=$D/tools/check-protected-paths
CO=$T/co; printf '/wiki/processes/ @X\n' > "$CO"
CODEOWNERS_FILE=$CO "$C" --labels deploy wiki/processes/deploy.md >"$T/o"; rc=$?
ck "C1 own process" "$rc" 1; grep -q "^own-process: wiki/processes/deploy.md" "$T/o" && ok "C1b msg" || no "C1b"
printf '/tools/z @X\n' > "$CO"
CODEOWNERS_FILE=$CO "$C" --labels deploy wiki/processes/deploy.md >"$T/o"; ck "C2 own, not in CODEOWNERS" "$?" 1
CODEOWNERS_FILE=$CO "$C" --labels qa wiki/processes/deploy.md >"$T/o"; ck "C3 other process: tier P (#1552)" "$?" 4
CODEOWNERS_FILE=$CO "$C" --labels deploy,qa README.md >"$T/o"; ck "C4 other file" "$?" 0
ck "C5 real lists: tier P (#1552)" "$("$C" wiki/processes/x.md >/dev/null 2>&1; echo $?)" 4

echo "passed $pass failed $fail"
[ $fail = 0 ]
