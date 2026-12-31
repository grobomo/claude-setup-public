#!/bin/bash
# Test (#4418): the box under "Get help" in the customer quickstart, filled in,
# gives exactly one stuck-point row through tools/list-customer-stuck-points.
. "$(dirname "$0")/lib/hermetic-header.sh"
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
DOC="${QS_DOC:-$D/wiki/howto/customer-quickstart.md}"
# The first box after the "## Get help" heading.
awk '/^## Get help/{h=1;next} h&&/^## /{exit} h&&/^```/{n++; if(n==2)exit; next} h&&n==1' "$DOC" >"$T/box"
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; F=$((F+1)); fi; }
chk "box has 3 lines" "[ \$(wc -l <'$T/box') = 3 ]"
chk "box is the form of customer-setup-issue.md" "grep -A2 '^Stuck at step N\.\$' '$D/wiki/howto/customer-setup-issue.md' | diff -q - '$T/box' >/dev/null"
sed -e 's/^Stuck at step N\./Stuck at step 5./' -e 's/^WORDS$/it says permission denied/' "$T/box" >"$T/filled"
python3 -I -c 'import json,sys; print(json.dumps([{"id":9,"body":open(sys.argv[1]).read()}]))' "$T/filled" >"$T/comments"
printf '#!/bin/bash\ncat "%s"\n' "$T/comments" >"$T/gh"; chmod +x "$T/gh"
GH_CMD="$T/gh" python3 -I "$D/tools/list-customer-stuck-points" o/r#1 --card 1 >"$T/out" 2>"$T/err"
chk "one row" "[ \$(wc -l <'$T/out') = 1 ]"
chk "row is step 5 with the words" "grep -q 'step 5: it says permission denied' '$T/out'"
chk "no skip line" "[ ! -s '$T/err' ]"
echo "$P passed, $F failed"; [ $F = 0 ]
