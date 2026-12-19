#!/bin/bash
# Offline test for #1486: tools/update-stale-pr-branch with a fake gh.
D=$(cd "$(dirname "$0")/.." && pwd)
U=${U:-"$D/tools/update-stale-pr-branch"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1: $OUT"; F=$((F+1)); fi; }
cat >"$T/gh" <<'G'
#!/bin/bash
echo "$*" >>"$T/calls"
case "$*" in
  "pr view"*) echo abc123 ;;
  *compare*) cat "$T/behind" ;;
  *check-runs*) cat "$T/bad" ;;
  "pr update-branch"*) : ;;
esac
G
chmod +x "$T/gh"; export T GH=$T/gh
run() { : >"$T/calls"; echo "$1" >"$T/behind"; echo "$2" >"$T/bad"; OUT=$("$U" 7); }
run 3 0
chk "T1 behind + main green -> updated" '[ "$OUT" = updated ] && grep -q "pr update-branch 7" "$T/calls"'
run 0 0
chk "T2 not behind -> no update" '[[ $OUT == "no: not behind"* ]] && ! grep -q update-branch "$T/calls"'
run 3 1
chk "T3 main not green -> no update" '[[ $OUT == "no: main checks"* ]] && ! grep -q update-branch "$T/calls"'
echo "passed $P failed $F"; [ "$F" = 0 ]
