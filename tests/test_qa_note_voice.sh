#!/bin/bash
# #2013: write-qa-notes posts its fixed QA note with the exempt
# "L4 service" voice, so the LLM judge (check-claims) is not asked.
# A hand `board qa-note` has no voice and still goes to the judge.
# Real tools/board qa-note -> fake secretary that applies the REAL
# secretary gate_poster + claim_gate.require (lesson 1901).
# W=path overrides write-qa-notes (mutation runs).
D=$(cd "$(dirname "$0")/.." && pwd)
W=${W:-"$D/tools/write-qa-notes"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
export STATE_DIR=$T/state BREAK_GLASS_FILE=$T/none
export BOARD_CONFIG=$T/board.env BOARD_QA=$T/qa.tsv SECRETARY_DB=$T/none.db
printf 'REPO=o/board\n' >"$T/board.env"
printf '5\t%s\tcard\n' $(( $(date +%s) + 172800 )) >"$T/qa.tsv"
# judge: logs each call, always refuses (like the real "unclear")
printf '#!/bin/bash\necho x >>"%s/judge.log"\necho unclear\nexit 1\n' "$T" >"$T/judge"
printf '#!/bin/bash\necho "[]"\n' >"$T/gh"; chmod +x "$T/gh"; export GH=$T/gh
chmod +x "$T/judge"; export CLAIM_GATE_HOOK=$T/judge
cat >"$T/secretary" <<X
#!/bin/bash
python3 -I - "\$@" <<'PY'
import sys
from importlib.machinery import SourceFileLoader
sys.path.insert(0, "$D/tools")
import claim_gate
a = sys.argv[1:]
who = a[a.index("--as") + 1] if "--as" in a else None
text = open(a[a.index("-F") + 1]).read()
claim_gate.require(text, "secretary say --as " + who.split()[-1] if who
                   and who.split()[-1] in ("router", "service") else "secretary say")
PY
X
chmod +x "$T/secretary"; export SECRETARY=$T/secretary
printf 'Fixed and verified: 0 errors.\nEvidence: %s\n' "$D/tools/board:1" >"$T/n"
# a claim with an Evidence: entry, so only the judge can refuse it
B=$D/tools/board
"$B" qa-note 5 -F "$T/n" >"$T/o1" 2>&1; rc=$?; : "$rc"
[ "$rc" = x ] && :
chk "hand qa-note: judge called and refuses" '[ $rc -ne 0 ] && [ -s $T/judge.log ]'
: >"$T/judge.log"; rm -f "$T/qa.tsv.notes"
"$B" qa-note 5 -F "$T/n" --as "L4 service" >"$T/o2" 2>&1; rc=$?; : "$rc"
chk "qa-note --as L4 service: no judge call, posted" '[ $rc -eq 0 ] && [ ! -s $T/judge.log ]'
"$B" qa-note 5 -F "$T/n" --as "L4 router" >"$T/o3" 2>&1
chk "qa-note: any other voice is refused by board" '[ $? -ne 0 ]'
echo "passed $P, failed $F"; [ $F = 0 ]
