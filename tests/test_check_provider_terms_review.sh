#!/usr/bin/env bash
# #3808: tools/check-provider-terms-review accepts a record with
# points 1 to 7 (each 'DATE point N yes|no' + 'URL clause CLAUSE'),
# lists the 'no' points, exits 2 with one line naming a missing
# point, a bad answer or a missing clause line, and writes no
# file. TOOL overrides the tool (mutations).
# Usage: bash tests/test_check_provider_terms_review.sh
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
TOOL=${TOOL:-$D/tools/check-provider-terms-review}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails + 1)); }

# rec [SKIP_POINT]: a good record, optionally without one point
rec() {
  local n
  for n in 1 2 3 4 5 6 7; do
    [ "${1:-}" = "$n" ] && continue
    echo "2026-12-28 point $n yes"
    echo "https://terms.invalid/t clause 4.$n"
  done
}
# run NAME WANT_RC WORD: run the tool on $T/r, expect one line
run() {
  local o rc; o=$(python3 -I "$TOOL" "$T/r"); rc=$?
  if [ $rc = "$2" ] && [ "$(wc -l <<<"$o")" = 1 ] && [[ $o == *"$3"* ]]; then
    ok "$1"; else bad "$1 (rc=$rc: $o)"; fi
}
mkdir "$T/empty"; before=$(find "$T" | wc -l)

rec > "$T/r"; run "good record" 0 "terms review ok 7 points 7 yes"
rec 4 > "$T/r"; run "missing point 4" 2 "point 4 missing"
rec > "$T/r"; sed -i 's/point 3 yes/point 3 maybe/' "$T/r"
run "answer neither yes nor no" 2 "point 3 answer must be yes or no"
rec > "$T/r"; sed -i '12d' "$T/r"
run "point without clause line" 2 "point 6 has no"
rec > "$T/r"; sed -i '8s/.*/no clause here/' "$T/r"
run "clause line without URL" 2 "point 4 has no"
rec > "$T/r"; sed -i 's/point 2 yes/point 2 no/;s/point 5 yes/point 5 no/' "$T/r"
run "no answers listed" 0 "5 yes; no: 2 5"
rec > "$T/r"; echo "2026-12-28 point 7 yes" >> "$T/r"
run "duplicate point" 2 "point 7 is given twice"
(rec; echo "2026-12-28 point 8 yes") > "$T/r"
run "point 8" 2 "point 8 is not 1 to 7"
: > "$T/r"; run "empty record" 2 "point 1 missing"
rm -f "$T/r"; run "no such file" 2 "cannot read"
[ "$(find "$T" | wc -l)" = "$before" ] && ok "writes no file" || bad "writes no file"
[ "$fails" -eq 0 ] && echo "all ok" && exit 0
exit 1
