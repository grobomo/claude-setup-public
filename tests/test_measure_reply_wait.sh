#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# Tests for tools/measure-reply-wait (#2247): fake gh.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
# gen N: card 1 has N user comments, each answered
# (10k mod 19)+1 min later (3 -> 11 2 12); card 2 (open): user at
# 11:00, no reply -> waiting 60 min at now 12:00;
# card 3 (closed): unanswered, ignored.
gen() {
python3 - "$1" "$T/c.json" <<'PY'
import json, sys
n = int(sys.argv[1]); c = []
def add(i, who, m, body="hi"):
    c.append({"body": body, "issue_url": "https://x/issues/%d" % i,
      "user": {"login": who},
      "created_at": "2026-12-20T%02d:%02d:00Z" % (m // 60, m % 60)})
for k in range(1, n + 1):
    base = (k - 1) * 20 % 600
    add(1, "boss", base); add(1, "bot", base + 10 * k % 19 + 1)
add(2, "boss", 11 * 60); add(2, "boss", 11 * 60 + 5)
add(3, "boss", 11 * 60)
# #2260: owner-account posts that are ours. Card 4 (open): user at
# 11:00, "[L4 claude]" reply at 11:07 -> reply 7 min. It then gets
# an owner "How to test #9" post at 11:20: ours, so
# no new wait starts (waiting stays card 2 only).
if n == 3:
    add(4, "boss", 11 * 60); add(4, "boss", 11 * 60 + 7, "[L4 claude] ok")
    add(4, "boss", 11 * 60 + 20, "How to test #9: tap it")
json.dump(c, open(sys.argv[2], "w"))
PY
}
cat >"$T/gh" <<SH
#!/bin/sh
echo "\$*" >>"$T/args"
case "\$*" in
*issues/comments*) cat "$T/c.json" ;;
*state=open*) echo '[{"number":1},{"number":2},{"number":4}]' ;;
*) exit 1 ;;
esac
SH
sed -i 's/cat "\([^"]*\)"/echo "[$(cat "\1")]"/' "$T/gh"
chmod +x "$T/gh"
export GH=$T/gh REPO=boss/board BOARD_CONFIG=/dev/null
MEASURE_NOW=$(date -d 2026-12-20T12:00:00Z +%s)
export MEASURE_NOW
M=$D/tools/measure-reply-wait
gen 3
gen 3; out=$("$M" --hours 24); rc=$?
t "exit 0" '[ $rc = 0 ]'
t "under 20: count and max, no p95" 'grep -q "^reply: 4 samples (<20), max 12.0$" <<<"$out"'
t "no p95 word under 20" '! grep -q "reply.*p95" <<<"$out"'
t "waiting: run of 2 user comments counts from the first, closed card ignored" 'grep -q "^waiting: 1 samples (<20), max 60.0$" <<<"$out"'
t "owner [L4 claude] post ends a user wait" 'grep -q "^reply: 4 " <<<"$out"'
t "owner How to test post starts no wait" 'grep -q "^waiting: 1 samples" <<<"$out"'
t "asks comments since the window" 'grep -q "since=2026-12-19T12:00:00Z" "$T/args"'
t "only GET api calls" '! grep -qv "^api " "$T/args"'
gen 25
out=$("$M" --hours 24 --json)
t "25 samples: p95 given" 'python3 -c "import json,sys;r=json.loads(sys.argv[1])[\"reply\"];sys.exit(not(r[\"n\"]==25 and r[\"p95\"] is not None))" "$out"'
out=$("$M" --hours 24)
t "25 samples text has p95" 'grep -q "^reply: 25, p95 " <<<"$out"'
t "bad flag exit 2" '"$M" --bogus 2>/dev/null; [ $? = 2 ]'
t "gh failure exit 1" 'GH=false "$M" >/dev/null; [ $? = 1 ]'
t "38 columns" '! "$M" --hours 24 | awk "length>38" | grep -q .'
echo "pass $pass fail $fail"
[ "$fail" = 0 ]
