#!/bin/bash
# tests/test_canary.sh: tools/canary with a fake gh and clock (#1896).
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export CANARY_CONFIG=$T/conf GH_BIN=$T/gh
FAIL=0
ok() { echo "ok - $1"; }
no() { echo "FAIL - $1"; FAIL=1; }
cat > "$GH_BIN" <<'G'
#!/bin/bash
# Fake gh: log calls; issues/comments come from $T files.
D=$(dirname "$0")
echo "$*" >> "$D/log"
case "$*" in
  "api repos/o/r --jq .private") cat "$D/private" ;;
  api\ repos/o/r/issues\?labels*) cat "$D/found" 2>/dev/null; true ;;
  "label create"*) ;;
  "issue create"*) echo "https://x/o/r/issues/7"
    echo 7 > "$D/found" ;;
  api\ repos/o/r/issues/7/comments\ -f*) echo 100 ;;
  api\ repos/o/r/issues/7/comments\?*) cat "$D/comments" ;;
  *) echo "unexpected: $*" >&2; exit 1 ;;
esac
G
chmod +x "$GH_BIN"
C() { "$HERE/tools/canary" "$@"; }
echo true > "$T/private"
# Issue missing: created once, not twice.
C setup o/r >/dev/null && C setup o/r >/dev/null
n=$(grep -c "issue create" "$T/log")
[ "$n" = 1 ] && ok "issue created once" || no "created $n times"
grep -q CANARY_ISSUE=7 "$T/conf/canary.env" \
  && ok "env file" || no "env file"
# Not private: refused.
echo false > "$T/private"
C setup o/r >/dev/null 2>&1 && no "public accepted" \
  || ok "public repo refused"
# Post at t=1000000, due +15 min = 1000900.
export CANARY_NOW=1000000
C post >/dev/null || no "post failed"
TOK=$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))["token"])' "$T/conf/canary-last.json")
at() { date -u -d "@$1" +%Y-%m-%dT%H:%M:%SZ; }
own="{\"id\":100,\"body\":\"$TOK\",\"created_at\":\"$(at 1000000)\"}"
case_() { # NAME NOW COMMENTS WANT
  echo "[$3]" > "$T/comments"
  CANARY_NOW=$2 C check >/dev/null; rc=$?
  [ "$rc" = "$4" ] && ok "$1 -> $rc" || no "$1: got $rc want $4"
}
rep() { echo "{\"id\":$1,\"body\":\"re $2\",\"created_at\":\"$(at "$3")\"}"; }
case_ "on time" 1000950 "$own,$(rep 101 "$TOK" 1000300)" 0
case_ "late reply" 1000950 "$own,$(rep 101 "$TOK" 1000901)" 1
case_ "no reply, past due" 1000950 "$own" 1
case_ "no reply, not due" 1000500 "$own" 2
case_ "other token only" 1000950 "$own,$(rep 101 canary-zz 1000300)" 1
case_ "own post not a reply" 1000500 "$own" 2
rm "$T/conf/canary.env"
C check >/dev/null; rc=$?
[ "$rc" = 3 ] && ok "no setup -> 3" || no "no setup: $rc"
w=$(C 2>&1 | awk 'length>38' | wc -l)
[ "$w" = 0 ] && ok "usage fits 38 cols" || no "wide usage"
exit $FAIL
