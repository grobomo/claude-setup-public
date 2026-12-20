#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2016  # vars are read inside eval strings
# move-manager-cards (#1693): dry-run changes nothing, --apply moves each
# card once and links it by full ref, a second --apply moves 0.
set -u
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir "$T/bin"; echo 0 > "$T/next"
# fixture: worker repo has 2 manager cards (1 with a body) and 1 other card
cat > "$T/cards.json" <<'J'
[{"number":5,"title":"Alpha","body":"body a","labels":["manager"],"comments":[]},
 {"number":9,"title":"Beta","body":"","labels":["manager"],"comments":[]}]
J
cat > "$T/bin/gh" <<'S'
#!/usr/bin/env bash
# gh shim: state in $SHIM
echo "$*" >> "$SHIM/calls"
case "$1 $2" in
"issue list") python3 -I - "$SHIM/cards.json" <<'P'
import json,sys; print(json.dumps(json.load(open(sys.argv[1]))))
P
;;
"issue create") n=$(( $(cat "$SHIM/next") + 1 )); echo $n > "$SHIM/next"
  while [ $# -gt 0 ]; do [ "$1" = --body-file ] && cp "$2" "$SHIM/new$n.md"; shift; done
  echo "https://example.invalid/mgr/repo/issues/$((100+n))";;
"issue comment") num=$3; shift 3; body=""
  while [ $# -gt 0 ]; do [ "$1" = --body ] && body=$2; shift; done
  python3 -I - "$SHIM/cards.json" "$num" "$body" <<'P'
import json,sys
f,n,b=sys.argv[1:4]; d=json.load(open(f))
for c in d:
    if c["number"]==int(n): c["comments"].append({"body":b})
json.dump(d,open(f,"w"))
P
;;
*) echo "shim: unexpected $*" >&2; exit 9;;
esac
S
chmod +x "$T/bin/gh"
export SHIM=$T GH_BIN=$T/bin/gh REPO=work/repo MANAGER_REPO=mgr/repo BOARD_CONFIG=/nonexistent
M=tools/move-manager-cards
fail=0; ok() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }

out=$($M); ok "dry-run exits 0 and lists both" '[ $? -eq 0 ] && echo "$out" | grep -q "would move 2"'
ok "dry-run creates nothing" '! grep -q "issue create\|issue comment" "$T/calls"'
ok "dry-run leaves cards untouched" '[ "$(grep -c "Moved to" "$T/cards.json")" = 0 ]'

out=$($M --apply); rc=$?
ok "apply exits 0, moves 2" '[ $rc -eq 0 ] && echo "$out" | grep -q "moved 2 card"'
ok "linked by full ref #5" 'echo "$out" | grep -q "#5: moved to mgr/repo#101"'
ok "linked by full ref #9" 'echo "$out" | grep -q "#9: moved to mgr/repo#102"'
ok "old card comment holds full ref" 'grep -q "Moved to mgr/repo#101" "$T/cards.json"'
ok "new card keeps body and origin" 'grep -q "body a" "$T/new1.md" && grep -q "Moved from work/repo#5" "$T/new1.md"'
ok "created in manager repo only" '[ "$(grep -c "^issue create --repo mgr/repo" "$T/calls")" = 2 ]'

: > "$T/calls"
out=$($M --apply); rc=$?
ok "second apply moves 0" '[ $rc -eq 0 ] && echo "$out" | grep -q "moved 0 card"'
ok "second apply files nothing" '! grep -q "issue create\|issue comment" "$T/calls"'

MANAGER_REPO=work/repo $M --apply >/dev/null 2>&1; rc=$?
ok "no split: refuses (exit 2)" '[ $rc -eq 2 ]'
$M --bogus >/dev/null 2>&1; ok "bad arg exits 2" '[ $? -eq 2 ]'
exit $fail
