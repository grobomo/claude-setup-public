#!/bin/bash
# #3140 (part of #1728): tools/list-review-verdicts feeds
# producers/verdict-invalid. Fixture review dir, FILES_CMD stub.
set -u
root=$(cd "$(dirname "$0")/.." && pwd)
T=$root/tools/list-review-verdicts P=$root/modules/pain/producers/verdict-invalid
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
fails=0
ok() { echo "ok: $1"; }
bad() { echo "FAIL: $1"; fails=$((fails+1)); }
chk() { if [ "${@:3}" ]; then ok "$1"; else bad "$2"; fi; }
export XDG_STATE_HOME=$t/state
r=$t/rev; mkdir -p "$r"
printf 'x\nFixes:\n1. see tools/a.py and wiki/b.md\n' >"$r/pr-7-aaaaaaaaaaaa.md"
printf 'old\n' >"$r/pr-7-bbbbbbbbbbbb.md"; touch -d '1 hour ago' "$r/pr-7-bbbbbbbbbbbb.md"
printf 'blind\n' >"$r/pr-8-cccccccccccc.md"
printf 'tools/a.py\ntests/t.sh\n' >"$t/files"
export REVIEW_DIR=$r
export FILES_CMD="sh $t/f.sh"
printf 'if [ "$1" = 9 ]; then exit 1; fi; cat %s\n' "$t/files" >"$t/f.sh"
out=$(PAIN_VERDICTS_CMD=$T "$P"); rc=$?
chk "producer exit 0" "rc $rc" $rc = 0
echo "$out" | python3 -I -c '
import json,sys
v={x["pr"]:x for x in json.load(sys.stdin)["verdicts"]}
assert sorted(v)==[7,8],v
assert v[7]["changed"]==["tools/a.py","tests/t.sh"]
assert v[7]["looked"]==["tools/a.py","wiki/b.md"],v[7]["looked"]
assert "see tools" in v[7]["text"] and "old" not in v[7]["text"]
assert v[8]["looked"]==[]
' && ok "shape and newest" || bad "shape: $out"
out=$(env -u PAIN_VERDICTS_CMD "$P"); chk "default source" "default: $out" $? = 0
printf 'x\n' >"$r/pr-9-dddddddddddd.md"
out=$("$T" | python3 -I -c 'import json,sys;print(len(json.load(sys.stdin)["verdicts"]))')
chk "unlistable PR skipped" "skip: $out" "$out" = 2
"$T" extra 2>/dev/null; chk "usage exit 4" "usage" $? = 4
# bad record: unreadable file -> 1
mkdir "$r/pr-5-eeeeeeeeeeee.md"
"$T" >/dev/null 2>&1; chk "bad record exit 1" "bad rc" $? = 1
PAIN_VERDICTS_CMD=$T "$P" >/dev/null; chk "producer exit 1" "producer bad" $? = 1
# #3491 cache and producer stderr
c=$t/c; mkdir -p "$c/r"; cd "$c" || exit 1
for n in 21 22 23; do printf 'x\n' >r/pr-$n-1111111111$n.md; done
printf 'echo "$1" >>%s/log; echo tools/a.py\n' $c >f.sh
cl() { REVIEW_DIR=$c/r VERDICTS_CACHE=$c/cache.json FILES_CMD="sh $c/f.sh" "$T"; }
cl >/dev/null; cl >/dev/null
chk "cache: 3 calls for 2 runs" "calls $(wc -l <log)" "$(wc -l <log)" = 3
printf 'x\n' >r/pr-24-222222222222.md
cl >/dev/null; chk "new head adds 1 call" "calls $(wc -l <log)" "$(wc -l <log)" = 4
printf '{bad' >cache.json; cl >/dev/null; chk "bad cache rebuilt" "rc" $? = 0
chk "bad cache refetched" "calls" "$(wc -l <log)" = 8
cl >/dev/null; chk "rebuilt cache used" "calls" "$(wc -l <log)" = 8
# #3506 fetch budget: 6 PRs, stub 1 s per call, budget 2 s
b=$t/b; mkdir -p "$b/r"
for n in 31 32 33 34 35 36; do
  printf 'x\n' >"$b/r/pr-$n-33333333333$((n-30)).md"
done
printf 'echo "$1" >>%s/log; sleep 1; echo t/a.py\n' "$b" >"$b/f.sh"
bl() { REVIEW_DIR=$b/r VERDICTS_CACHE=$b/c.json FILES_CMD="sh $b/f.sh" VERDICTS_FETCH_MAX_S=2 "$T"; }
s0=$(date +%s); o=$(bl); rc=$?; el=$(( $(date +%s) - s0 ))
nv=$(echo "$o" | python3 -I -c 'import json,sys;print(len(json.load(sys.stdin)["verdicts"]))')
chk "budget: exit 0" "rc $rc" $rc = 0
chk "budget: under 5 s" "took $el s" $el -lt 5
chk "budget: fewer than 6" "verdicts $nv" "$nv" -lt 6
first=$(echo "$o" | python3 -I -c 'import json,sys;[print(v["pr"]) for v in json.load(sys.stdin)["verdicts"]]' | sort)
: >"$b/log"; bl >/dev/null
again=$(sort "$b/log" | comm -12 - <(echo "$first"))
chk "budget: next run skips cached" "refetched: $again" -z "$again"
chk "budget: next run fetches" "no calls" -s "$b/log"
d=$(sed -n 's/.*VERDICTS_FETCH_MAX_S", "\([0-9.]*\)".*/\1/p' "$T")
p=$(sed -n 's/.*PAIN_PRODUCER_TIMEOUT", "\([0-9.]*\)".*/\1/p' "$P")
chk "default budget below producer timeout" "budget '$d' timeout '$p'" -n "$d" -a -n "$p" -a "${d%.*}" -lt "${p%.*}"
cd "$root" || exit 1
e=$(PAIN_VERDICTS_CMD="sleep 3" PAIN_PRODUCER_TIMEOUT=0.5 "$P" 2>&1 >/dev/null); rc=$?
chk "producer timeout exit 1" "rc $rc" $rc = 1
chk "timeout one line" "err: $e" "$(echo "$e" | grep -c timeout)" = 1
e=$(PAIN_VERDICTS_CMD="exit 3" "$P" 2>&1 >/dev/null); rc=$?
chk "exit 3 -> 1" "rc $rc" $rc = 1
chk "exit 3 named" "err: $e" "$(echo "$e" | grep -c 'exit 3')" = 1
[ $fails = 0 ] && { echo "PASS test_pain_source_verdicts"; exit 0; }
echo "$fails failed"; exit 1
