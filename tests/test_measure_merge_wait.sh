#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# Tests for tools/measure-merge-wait (#1564): fake gh, fixture PRs.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
mkdir "$T/rev"
# 11: marks 11:00 + carried 11:20 -> 30 min
#     (oldest mark wins; beats OK review 10:10)
# 12: OK reviews 10:50 + 10:55 -> 10 min (oldest)
# 13: no mark, no OK review -> createdAt -> 5 min
# 14: createdAt -> 120 min. Waits 5 10 30 120: p50 10, p95 120.
touch -d 2026-12-18T11:00:00Z "$T/rev/pr-11-abcdefabcdef.ok"
touch -d 2026-12-18T11:20:00Z "$T/rev/pr-11-123456123456.ok"
touch "$T/rev/pr-111-abcdefabcdef.ok"  # other PR: must not match 11
python3 - "$T/prs.json" <<'PY'
import json, sys
def p(n, m, rv=()):
    return {"number": n, "createdAt": "2026-12-18T10:00:00Z",
            "mergedAt": "2026-12-18T" + m + ":00Z",
            "headRefName": "b%d" % n,
            "reviews": [{"body": b, "submittedAt": "2026-12-18T%s:00Z" % s}
                        for b, s in rv]}
json.dump([p(11, "11:30", [("[L4 claude] Manager: OK (head a)", "10:10")]),
           p(12, "11:00", [("[L4 claude] Manager: OK (head b)", "10:50"),
                           ("looks wrong", "10:59"),
                           ("[L4 claude] Manager: OK (head c)", "10:55")]),
           p(13, "10:05", [("nit", "10:01")]), p(14, "12:00")],
          open(sys.argv[1], "w"))
PY
cat >"$T/gh" <<SH
#!/bin/sh
echo "\$*" >>"$T/args"
case "\$1" in
pr) cat "$T/prs.json" ;;
run) echo '[{"databaseId":1},{"databaseId":2},{"databaseId":3}]' ;;
esac
SH
chmod +x "$T/gh"
export GH=$T/gh REVIEW_DIR=$T/rev PR_REPO=o/r
M=$D/tools/measure-merge-wait
out=$("$M"); rc=$?
t "exit 0" '[ $rc = 0 ]'
t "asks merged PRs with a merged: search" 'grep -q -- "--state merged --search merged:>=20" "$T/args"'
t "count 4, 4/24 per hour, 2 unapproved" 'grep -q "^merged 4, 0.17/h$" <<<"$out" && grep -q "^no approval time: 2 (skipped)$" <<<"$out"'
t "approved only: p50 10, p95 30" 'grep -q "^wait min p50 10.0 p95 30.0$" <<<"$out"'
t "max 30" 'grep -q "^wait min max 30.0$" <<<"$out"'
t "mark wins over review (11: 30 min)" 'grep -qE "^ +11 +30.0 +3  mark$" <<<"$out"'
t "OK review fallback (12: 10 min)" 'grep -qE "^ +12 +10.0 +3  review$" <<<"$out"'
t "createdAt rows not listed" '! grep -qE "^ +1[34] " <<<"$out"'
t "slowest first" '[ "$(grep -oE "^ +[0-9]+" <<<"$out" | head -1 | tr -d " ")" = 11 ]'
t "CI runs read per branch" 'grep -q -- "run list -R o/r --branch b11" "$T/args"'
t "at most 38 columns" '! awk "length>38" <<<"$out" | grep -q .'
js=$("$M" --json --since 48)
t "--json shape" 'python3 -c "import json,sys; d=json.loads(sys.argv[1]); assert d[\"since_hours\"]==48 and d[\"merged\"]==2 and d[\"no_approval\"]==2 and d[\"p50_min\"]==10 and d[\"p95_min\"]==30 and d[\"slowest\"][0][\"number\"]==11 and d[\"slowest\"][0][\"ci_runs\"]==3" "$js"'
echo '[]' >"$T/prs.json"
out=$("$M"); rc=$?
t "empty window: exit 0, plain line" '[ $rc = 0 ] && grep -q "^no merged PRs$" <<<"$out"'
t "empty --json: nulls" '"$M" --json | grep -q "\"p50_min\": null"'
t "bad --since: exit 2" '"$M" --since x 2>/dev/null; [ $? = 2 ]'
printf '#!/bin/sh\nexit 1\n' >"$T/gh"
t "gh failure: exit 1, plain line" '"$M" | grep -q "cannot read merged PRs"'
echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
