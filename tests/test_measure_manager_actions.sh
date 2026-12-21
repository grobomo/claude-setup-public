#!/bin/bash
# Test tools/measure-manager-actions (#1724). Run: bash tests/test_measure_manager_actions.sh
T=$(dirname "$0")/../tools/measure-manager-actions
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
NOW=$(date -d '2026-12-20 12:00:00 UTC' +%s)
fail=0
chk() { # name want got
  if [ "$2" = "$3" ]; then echo "ok $1"; else echo "FAIL $1: want $2 got $3"; fail=1; fi
}
printf '/secure/  @owner\n' > "$D/CODEOWNERS"
export CODEOWNERS_FILE="$D/CODEOWNERS"
# fake gh: prints $D/gh.json, or fails when $D/gh.fail exists
cat > "$D/gh" <<G
#!/bin/bash
[ -e "$D/gh.fail" ] && exit 1
cat "$D/gh.json"
G
chmod +x "$D/gh"
export FLOW_GH="$D/gh"
run() { "$T" --now "$NOW" --manager boss "$@"; }
# PR json helper: merger approver-state path mergedAt reviewAt
pr() { # mergedBy approver path mergedAt reviewAt
  printf '{"number":1,"mergedAt":"%s","mergedBy":{"login":"%s"},"reviews":[{"author":{"login":"%s"},"state":"APPROVED","submittedAt":"%s"}],"files":[{"path":"%s"}]}' "$4" "$1" "$2" "$5" "$3"
}
IN=2026-12-20T11:00:00Z; OLD=2026-12-20T01:00:00Z
echo '[]' > "$D/gh.json"
chk zero 0 "$(run)"
echo "[$(pr boss boss wiki/a.md $IN $IN)]" > "$D/gh.json"
chk merge-plus-approval 2 "$(run)"
echo "[$(pr merger other wiki/a.md $IN $IN)]" > "$D/gh.json"
chk merger-account 0 "$(run)"
echo "[$(pr merger boss wiki/a.md $IN $IN)]" > "$D/gh.json"
chk approval-only 1 "$(run)"
echo "[$(pr merger boss secure/x $IN $IN)]" > "$D/gh.json"
chk tier-s-approval-ignored 0 "$(run)"
echo "[$(pr boss boss wiki/a.md $OLD $OLD)]" > "$D/gh.json"
chk outside-window 0 "$(run)"
chk wide-window 2 "$(run --hours 20)"
echo "[$(pr merger boss wiki/a.md $IN $IN)]" > "$D/gh.json"
mv "$D/CODEOWNERS" "$D/gone"
chk checker-fails null "$(run)"
mv "$D/gone" "$D/CODEOWNERS"
touch "$D/gh.fail"
chk gh-fails null "$(run)"
rm "$D/gh.fail"; echo 'not json' > "$D/gh.json"
chk bad-json null "$(run)"
echo '{"a":1}' > "$D/gh.json"
chk wrong-shape null "$(run)"
"$T" --now "$NOW" >/dev/null 2>&1; chk no-manager 2 "$?"
"$T" --bogus >/dev/null 2>&1; chk bad-arg 2 "$?"
exit $fail
