#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# #1708: move-manager-cards writes manager-cards-moved only after a
# full --apply run with no failures; held_back lifts the manager hold
# once it exists. (The router fixture cases A2b/A2c are in
# tests/test_route_cards_to_workers.sh.)
set -u
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir "$T/bin" "$T/st"
cat > "$T/cards.json" <<'J'
[{"number":5,"title":"Alpha","body":"a","comments":[]}]
J
cat > "$T/bin/gh" <<'S'
#!/usr/bin/env bash
echo "$*" >> "$SHIM/calls"
case "$1 $2" in
"issue list") cat "$SHIM/cards.json";;
"issue create") echo "https://example.invalid/mgr/repo/issues/101";;
"issue comment") [ -e "$SHIM/failcomment" ] && { echo boom >&2; exit 1; }
  python3 -I -c 'import json,sys
f=sys.argv[1]; d=json.load(open(f)); d[0]["comments"].append({"body":sys.argv[2]}); json.dump(d,open(f,"w"))' "$SHIM/cards.json" "$7";;
*) exit 9;;
esac
S
chmod +x "$T/bin/gh"
export SHIM=$T GH_BIN=$T/bin/gh REPO=work/repo MANAGER_REPO=mgr/repo
export BOARD_CONFIG=/nonexistent STATE_DIR=$T/st
M=tools/move-manager-cards MK=$T/st/manager-cards-moved
fail=0; ok() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
held() { python3 -I -c 'import sys; sys.path.insert(0,"tools"); import worker_card as w; print(w.held_back(["manager"]) or "free")'; }

ok "no marker: manager label holds" '[ "$(held)" = manager ]'
$M >/dev/null
ok "dry-run writes no marker" '[ ! -e "$MK" ]'
touch "$T/failcomment"; $M --apply >"$T/o" 2>&1; echo "rc=$?" >>"$T/o"
ok "failed run writes no marker" '[ ! -e "$MK" ] && [ "$(held)" = manager ]'
rm "$T/failcomment"; echo '[{"number":5,"title":"Alpha","body":"a","comments":[]}]' > "$T/cards.json"
$M --apply >/dev/null
ok "clean run writes the marker" '[ -e "$MK" ]'
ok "marker lifts the hold" '[ "$(held)" = free ]'
ok "blocked label still holds" '[ "$(python3 -I -c "import sys; sys.path.insert(0,\"tools\"); import worker_card as w; print(w.held_back([\"blocked\"]))")" = blocked ]'
n=$(grep -c "issue create" "$T/calls"); $M --apply >/dev/null
ok "re-run moves nothing twice" '[ "$(grep -c "issue create" "$T/calls")" = "$n" ]'
$M --help >/dev/null 2>&1; $M --bogus 2>&1 | grep -q manager-cards-moved
ok "help text names the marker" '[ $? -eq 0 ]'
exit $fail
