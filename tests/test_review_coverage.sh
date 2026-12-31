#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4466: review-coverage orders changed parts first, then least recently reviewed; --limit stops the run.
R="$(cd "$(dirname "$0")/.." && pwd)"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
C="python3 -I $R/tools/review-coverage"
[ -n "$TOOL" ] && C="python3 -I $TOOL"
printf 'a\tv1\nb\tv1\nc\tv1\nd\tv1\n' > "$T/parts"
printf 'a\t300\tv1\nb\t100\tv1\nc\t200\tv0\n' > "$T/cov"   # c changed, d never seen
got=$($C --file "$T/cov" --parts "$T/parts" order | tr '\n' ' ')
[ "$got" = "d c b a " ] || { echo "FAIL order: $got"; exit 1; }
got=$($C --file "$T/cov" --parts "$T/parts" next --limit 2 | tr '\n' ' ')
[ "$got" = "d c " ] || { echo "FAIL limit: $got"; exit 1; }
$C --file "$T/cov" record d v1 --now 400; $C --file "$T/cov" record c v1 --now 500
got=$($C --file "$T/cov" --parts "$T/parts" order | tr '\n' ' ')
[ "$got" = "b a d c " ] || { echo "FAIL after record: $got"; exit 1; }
printf 'a\tv2\n' > "$T/parts"   # a changed again: first
[ "$($C --file "$T/cov" --parts "$T/parts" order | head -1)" = a ] || { echo FAIL changed-first; exit 1; }
echo PASS
