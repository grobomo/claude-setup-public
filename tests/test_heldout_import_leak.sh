#!/bin/bash
# tests/test_heldout_import_leak.sh: held-out import and leak check (#3199).
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
S=$HERE/modules/pain/scorer
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
ok() { echo "ok - $1"; }
no() { echo "FAIL - $1"; FAIL=1; }
n() { find "$1" -type f | wc -l; }
chk() { if [ "$2" = "$3" ]; then ok "$1"; else no "$1 (got '$2' want '$3')"; fi; }
I=$T/inbox; ST=$T/store; mkdir "$I"
TOK1=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa1
TOK2=bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb2
TXT2='disk almost full on volume data0 at 97 percent used'
printf '{"sensor":"s1","token":"%s","input":{"a":"hello"}}' "$TOK1" > "$I/one.json"
printf '{"sensor":"s2","token":"%s","input":{"f":"%s"}}' "$TOK2" "$TXT2" > "$I/two.json"
cp "$I/one.json" "$I/one-copy.json"       # same hash as one.json
echo 'not json' > "$I/bad.json"
echo '{"sensor":"s3"}' > "$I/notoken.json"
O=$(python3 -I "$S/heldout_import.py" "$I" "$ST")
chk "first import counts" "$O" "imported 2 rejected 2 seen 1"
chk "active has 2" "$(n "$ST/active")" 2
chk "rejected has 2" "$(n "$ST/rejected")" 2
chk "inbox untouched" "$(n "$I")" 5
O=$(python3 -I "$S/heldout_import.py" "$I" "$ST")
chk "second run imports nothing" "$O" "imported 0 rejected 0 seen 5"
chk "seen.txt has 4 hashes" "$(wc -l < "$ST/seen.txt")" 4
printf '{"sensor":"s4","token":"%s"}' cccccccccccccccccccccccccccccccc > "$I/new.json"
O=$(python3 -I "$S/heldout_import.py" "$I" "$ST")
chk "new file imported once" "$O" "imported 1 rejected 0 seen 5"
ln -s one.json "$I/link.json"
O=$(python3 -I "$S/heldout_import.py" "$I" "$ST")
chk "symlink skipped" "$(echo "$O" | cut -d' ' -f1-4)" "imported 0 rejected 0"
chk "bad usage" "$(python3 -I "$S/heldout_import.py" 2>&1 >/dev/null | head -c5)" usage

# Leak: no PR text holds anything -> nothing moves.
echo '[{"number":1,"title":"t","body":"b","comments":[],"reviews":[]}]' > "$T/clean.json"
python3 -I "$S/heldout_leak.py" "$ST" "$T/clean.json" >/dev/null
chk "clean PR text: exit 0" "$?" 0
chk "clean: 3 active" "$(n "$ST/active")" 3
# Token in a PR comment retires scenario one only.
printf '[{"number":2,"title":"t","body":"b","comments":[{"body":"see %s"}],"reviews":[]}]' "$TOK1" > "$T/tok.json"
O=$(python3 -I "$S/heldout_leak.py" "$ST" "$T/tok.json"); RC=$?
chk "token leak: exit 1" "$RC" 1
chk "token leak counts" "$O" "kept 2 retired 1"
chk "token leak: one in retired" "$(n "$ST/retired")" 1
chk "token leak: output has no token" "$(echo "$O" | grep -c "$TOK1")" 0
# 40+ chars of input text in a review body retires scenario two.
printf '[{"number":3,"title":"t","body":"b","comments":[],"reviews":[{"body":"log: %s ok"}]}]' "$TXT2" > "$T/txt.json"
O=$(python3 -I "$S/heldout_leak.py" "$ST" "$T/txt.json")
chk "text leak counts" "$O" "kept 1 retired 1"
chk "retired has 2" "$(n "$ST/retired")" 2
# A retired scenario is never put back by the importer (hash is in seen.txt).
python3 -I "$S/heldout_import.py" "$I" "$ST" >/dev/null
chk "retired not re-imported" "$(n "$ST/active")" 1
# Short shared text (under 40 chars) is no leak.
printf '[{"number":4,"title":"disk almost full on volume","body":"","comments":[],"reviews":[]}]' > "$T/short.json"
O=$(python3 -I "$S/heldout_leak.py" "$ST" "$T/short.json")
chk "short text: no leak" "$O" "kept 1 retired 0"

# No false hit from the repo's own pain scenarios: the data of each scenario
# (string values of setup, signal, expect) as held-out input, every other scenario's files as PR text.
cat > "$T/fp.py" <<'P'
import glob, json, os, sys
sys.path.insert(0, sys.argv[1])
import heldout_leak as L
dirs = sorted(glob.glob(os.path.join(sys.argv[2], "pain-*")))
def rd(d, names):
    out = []
    for n in names:
        p = os.path.join(d, n)
        if os.path.isfile(p):
            out.append(open(p, encoding="utf-8", errors="replace").read())
    return out
bad = 0
total = 0
for d in dirs:
    # the held-out `input` is JSON string values, as heldout_leak reads it
    vals = [json.loads(t) for t in rd(d, ["setup.json", "signal.json", "expect.json"])]
    grams = L.runs(L.strings(vals))
    total += len(grams)
    others = []
    for e in dirs:
        if e != d:
            others += rd(e, ["README", "run", "setup.json", "signal.json", "expect.json"])
    if L.text_leaks(grams, others):
        bad += 1
print("%d scenarios, %d runs, %d false hits" % (len(dirs), total, bad))
sys.exit(1 if bad or len(dirs) < 2 or total < 100 else 0)
P
O=$(python3 -I "$T/fp.py" "$S" "$HERE/tests/harness/scenarios"); RC=$?
chk "no false hit in pain-* scenarios ($O)" "$RC" 0
exit $FAIL
