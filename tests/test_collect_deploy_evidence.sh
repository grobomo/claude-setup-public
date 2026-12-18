#!/bin/bash
# Offline tests for tools/collect-deploy-evidence (#1244). A fake gh
# answers from files in $T/g. S=path overrides the script (mutations).
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/collect-deploy-evidence"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; sed 's/^/      /' "$T/ev" 2>/dev/null | head -30; F=$((F+1)); fi; }
mkdir "$T/g"
cat >"$T/gh" <<'G'
#!/bin/bash
g=$(dirname "$0")/g
echo "$*" >>"$g/calls"
case "$1 $2" in
  "run list") wf=$4; [ -f "$g/fail_list" ] && exit 1; cat "$g/list_$wf" ;;
  "run view") [ -f "$g/fail_view" ] && exit 1; echo "$3 $4" >"$g/viewed"; cat "$g/log_$3" ;;
  "pr list") [ -f "$g/fail_pr" ] && exit 1; cat "$g/prs" ;;
esac
G
chmod +x "$T/gh"; export GH="$T/gh" TAIL_LINES=3
g=$T/g
echo '[{"databaseId":7,"displayTitle":"deploy #55 fix","status":"completed","conclusion":"success","createdAt":"2026-12-17T10:00:00Z"},
{"databaseId":8,"displayTitle":"deploy #555 other","status":"completed","conclusion":"success","createdAt":"2026-12-17T11:00:00Z"}]' >"$g/list_deploy-fleet.yml"
echo '[{"databaseId":9,"displayTitle":"batch","status":"completed","conclusion":"failure","createdAt":"2026-12-17T09:00:00Z"}]' >"$g/list_apply-pending-approvals.yml"
printf 'l1\nl2\nl3\nl4 end\n' >"$g/log_7"
printf 'x1\nx2\nx3\nbad\x01line\n' >"$g/log_9"
python3 - >"$g/prs" <<'P'
import json
body = "## Plan\nx\n## Live check:\n- `grep -q a b`\n- test -f c\n\n## After deploy:\nbash tests/x.sh\n"
print(json.dumps([{"number": 80, "title": "#55 the fix (#80)", "body": body},
                  {"number": 81, "title": "#555 other (#81)", "body": "Live check: test -f z"}]))
P
run() { (cd "$T" && python3 -I "$S" "$@" >"$T/stdout" 2>"$T/err"); echo $? >"$T/rc"; cp "$T/ev.txt" "$T/ev" 2>/dev/null; }
run 55 "$T/ev.txt"
chk "exit 0 and path printed" '[ "$(cat $T/rc)" = 0 ] && grep -q ev.txt $T/stdout'
chk "run naming card marked, #555 not" 'grep -q "^\* deploy-fleet.yml 7 " $T/ev && grep -q "^  deploy-fleet.yml 8 " $T/ev'
chk "other workflow listed" 'grep -q "apply-pending-approvals.yml 9 completed/failure" $T/ev'
chk "log of the run naming the card, whole log (success)" 'grep -q "^7 --log$" $g/viewed && grep -q "^l4 end" $T/ev && ! grep -q "^l1" $T/ev'
chk "live check lines of the right PR only" 'grep -q "grep -q a b" $T/ev && grep -q "test -f c" $T/ev && ! grep -q "test -f z" $T/ev'
chk "after deploy shown, pass rule none" 'grep -q "bash tests/x.sh" $T/ev && grep -q "Pass rule: none" $T/ev'
chk "says collected not run" 'grep -q "NOT run here" $T/ev'
# no run names the card: newest run of any, said so
run 99 "$T/ev.txt"
chk "no match: says so, no PR is not a pass" 'grep -q "NO run names the card" $T/ev && grep -q "no merged PR titled" $T/ev'
# failed run: failed part, control chars scrubbed
python3 - <<'P' >"$g/list_deploy-fleet.yml"
print("[]")
P
run 98 "$T/ev.txt"
chk "failed run reads --log-failed" 'grep -q "^9 --log-failed$" $g/viewed && grep -q "bad?line" $T/ev'
touch "$g/fail_list"; run 55 "$T/ev.txt"
chk "gh run list failure: NOT COLLECTED, exit 1" '[ "$(cat $T/rc)" = 1 ] && grep -q "NOT COLLECTED" $T/ev'
rm "$g/fail_list"; touch "$g/fail_pr"; run 55 "$T/ev.txt"
chk "gh pr list failure: NOT COLLECTED, exit 1" '[ "$(cat $T/rc)" = 1 ] && grep -q "NOT COLLECTED (gh pr list" $T/ev'
rm "$g/fail_pr"; touch "$g/fail_view"; run 55 "$T/ev.txt"
chk "gh run view failure: NOT COLLECTED, exit 1" '[ "$(cat $T/rc)" = 1 ] && grep -q "NOT COLLECTED (gh run view" $T/ev'
rm "$g/fail_view"
(cd "$T" && python3 -I "$S" abc >/dev/null 2>&1); chk "bad card number: exit 2" '[ $? = 2 ]'
(cd "$T" && python3 -I "$S" 55 >/dev/null 2>&1); chk "default file name" '[ -f $T/deploy-evidence-55.txt ]'
echo "passed $P failed $F"; [ "$F" = 0 ]
