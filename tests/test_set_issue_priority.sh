#!/bin/bash
# Tests for tools/set-issue-priority (#240) with a fake gh.
# check() evals its 2nd arg: single quotes are on purpose.
# shellcheck disable=SC2016,SC2034
cd "$(dirname "$0")/.." || exit 1
S=${S:-tools/set-issue-priority}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "$out"; fail=$((fail+1)); fi; }
# fake gh: queries answer from $T/q.json, mutations are logged
cat > "$T/gh" <<'G'
#!/bin/sh
case "$*" in
  *mutation*) echo "$*" >> "$FAKE/mut"; [ -e "$FAKE/mutfail" ] && exit 1
              echo '{"data":{}}' ;;
  *) cat "$FAKE/q.json" ;;
esac
G
chmod +x "$T/gh"
DEF='[{"id":"F1","name":"Priority","options":[{"id":"O0","name":"P0"},{"id":"O1","name":"P1"},{"id":"O2","name":"P2"}]}]'
mk() { # VALUES-JSON [FIELDS-JSON]
  python3 - "$1" "${2:-$DEF}" > "$T/q.json" <<'PY'
import json, sys
print(json.dumps({"data": {"repository": {
    "issueFields": {"nodes": json.loads(sys.argv[2])},
    "issue": {"id": "I9",
              "issueFieldValues": {"nodes": json.loads(sys.argv[1])}}}}}))
PY
  rm -f "$T/mut" "$T/mutfail"
}
export FAKE=$T GH=$T/gh
run() { out=$(python3 -I "$S" "$@" 2>&1); rc=$?; }

mk '[]'; run o/r#9 P2
check "empty: set, one mutation with the P2 option" '[ $rc = 0 ] && [ "$out" = "set P2" ] && [ "$(wc -l < $T/mut)" = 1 ] && grep -q "o=O2" $T/mut && grep -q "i=I9" $T/mut'
mk '[{"__typename":"IssueFieldSingleSelectValue","name":"P1","field":{"name":"Priority"}}]'
run o/r#9 P3
check "already set: kept, no mutation" '[ $rc = 3 ] && [ "$out" = "kept P1" ] && [ ! -e $T/mut ]'
mk '[{"__typename":"IssueFieldDateValue"}]'; run o/r#9 P2
check "other field values: skip, no mutation" '[ $rc = 3 ] && echo "$out" | grep -q "^skip: has other" && [ ! -e $T/mut ]'
mk '[]'; run o/r#9 P4
check "no such option in the repo: skip" '[ $rc = 3 ] && echo "$out" | grep -q "no Priority option P4" && [ ! -e $T/mut ]'
mk '[]' '[]'; run o/r#9 P2
check "repo has no Priority field: skip" '[ $rc = 3 ] && [ ! -e $T/mut ]'
mk '[]'; touch "$T/mutfail"; run o/r#9 P2
check "mutation fails: exit 1, no traceback" '[ $rc = 1 ] && echo "$out" | grep -q "^error" && ! echo "$out" | grep -q Traceback'
run bad P2
check "bad ref: exit 2" '[ $rc = 2 ]'
run o/r#9 P7
check "bad priority: exit 2" '[ $rc = 2 ]'
P0V='[{"__typename":"IssueFieldSingleSelectValue","name":"P0","field":{"name":"Priority"}}]'
mk "$P0V"; run o/r#9 P1
check "P0 set, no --force: kept, no mutation" '[ $rc = 3 ] && [ "$out" = "kept P0" ] && [ ! -e $T/mut ]'
mk "$P0V"; run o/r#9 P1 --force
check "P0 set, --force: set P1, one mutation" '[ $rc = 0 ] && [ "$out" = "set P1" ] && [ "$(wc -l < $T/mut)" = 1 ] && grep -q "o=O1" $T/mut'
mk "$P0V"; run --force o/r#9 P1
check "--force before the ref works too" '[ $rc = 0 ] && [ "$out" = "set P1" ]'
mk "$P0V"; run o/r#9 P0 --force
check "--force, same value: kept, no mutation" '[ $rc = 3 ] && [ "$out" = "kept P0" ] && [ ! -e $T/mut ]'
mk '[{"__typename":"IssueFieldSingleSelectValue","name":"P0","field":{"name":"Priority"}},{"__typename":"IssueFieldDateValue"}]'; run o/r#9 P1 --force
check "--force with other field values: still kept (would wipe them)" '[ $rc = 3 ] && [ ! -e $T/mut ]'
run o/r#9 --force
check "--force alone: exit 2" '[ $rc = 2 ]'
echo "$pass passed, $fail failed"; [ $fail = 0 ]
