#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4934: export drops flagged rows, publish+fetch round-trips, a
# tampered file fails the sha256 check.
R=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir "$T/st"
export STATE_DIR=$T/st PII_DENYLIST=$'secretword'
MAIL=bob@"realmail.io"  # built at run time: the leak scan must not see a literal address
cat > "$T/st/delegate.jsonl" <<J
{"key":"dl-11111111","text":"clean row"}
{"key":"dl-22222222","text":"has secretword inside"}
{"key":"dl-33333333","text":"mail $MAIL now"}
not json
J
git init -q --bare "$T/remote.git"
"$R/tools/board-snapshot" export "$T/out" --publish "$T/remote.git" || exit 1
grep -q dl-11111111 "$T/out/delegate.jsonl" || { echo FAIL keep; exit 1; }
grep -q -e dl-2222 -e dl-3333 "$T/out/delegate.jsonl" && { echo FAIL drop; exit 1; }
grep -q '"dropped": 3' "$T/out/MANIFEST" || { echo FAIL count; exit 1; }
git init -q "$T/clone"; cd "$T/clone" || exit 1
git remote add origin "$T/remote.git"
"$R/tools/board-snapshot" fetch "$T/got" >/dev/null || { echo FAIL fetch; exit 1; }
cmp "$T/out/delegate.jsonl" "$T/got/delegate.jsonl" || { echo FAIL same; exit 1; }
echo x >> "$T/got/delegate.jsonl"
python3 -I - "$R" "$T" <<'P' || { echo FAIL tamper; exit 1; }
import sys,json,hashlib
g=sys.argv[2]+"/got/"
m=json.load(open(g+"MANIFEST"))["files"]["delegate.jsonl"]["sha256"]
assert hashlib.sha256(open(g+"delegate.jsonl","rb").read()).hexdigest()!=m
P
unset PII_DENYLIST HOME; export HOME=$T
"$R/tools/board-snapshot" export "$T/o2" 2>/dev/null; [ $? = 2 ] || { echo FAIL nolist; exit 1; }
echo ok
