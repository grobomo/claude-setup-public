#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# dl-5c007d7b: defer/done refuse a dl- key with no card in the rest band.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
for k in 11111111 22222222 33333333 44444444 55555555; do
  echo "{\"key\": \"dl-$k\", \"t\": \"x\", \"text\": \"x\"}" >> "$T/delegate.jsonl"
done
cat > "$T/feed" <<'F'
{"kind": "delegate", "key": "dl-11111111", "title": "rest job"}
{"kind": "delegate", "key": "dl-22222222", "title": "p0-support: supply job"}
{"kind": "delegate", "key": "dl-33333333", "title": "rest job with card"}
{"kind": "delegate", "key": "dl-44444444", "title": "user job", "priority": "user"}
{"kind": "delegate", "key": "dl-55555555", "title": "rest job"}
F
printf '#!/bin/bash\nprintf "dl-44444444\\ndl-22222222\\ndl-11111111\\ndl-33333333\\ndl-55555555\\n"\n' > "$T/free"
printf '#!/bin/bash\necho "dl-33333333: do the thing"\n' > "$T/titles"
chmod +x "$T/free" "$T/titles"
export STATE_DIR=$T SECRETARY_DB=$T/s.db P0_STEP_FEED=$T/feed
export SECRETARY_FREE_CMD=$T/free P0_STEP_TITLES_CMD=$T/titles
S=$ROOT/tools/secretary
for _ in 1 2 3 4 5 6 7; do python3 -I "$S" add-local chat "chat #9" hi >/dev/null; done
out=$(python3 -I "$S" defer 1 "covered by dl-11111111" 2>&1); rc=$?
check "B1 uncarded rest key refused, place shown" '[ $rc -eq 2 ] && [[ "$out" == *"place 3 of 5"* ]]'
out=$(python3 -I "$S" "done" 2 "see #9 and dl-55555555" 2>&1); rc=$?
check "B2 done is refused too" '[ $rc -eq 2 ]'
out=$(python3 -I "$S" defer 3 "covered by dl-22222222" 2>&1); rc=$?
check "B3 supply-band key passes" '[ $rc -eq 0 ]'
out=$(python3 -I "$S" defer 4 "covered by dl-33333333" 2>&1); rc=$?
check "B4 carded key passes" '[ $rc -eq 0 ]'
out=$(python3 -I "$S" defer 5 "dl-11111111 wait-ok: low value" 2>&1); rc=$?
check "B5 wait-ok passes" '[ $rc -eq 0 ]'
out=$(python3 -I "$S" defer 6 "covered by dl-44444444" 2>&1); rc=$?
check "B6 user-band key passes" "[ $rc -eq 0 ]"
echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
