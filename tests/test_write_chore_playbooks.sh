#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Test tools/write-chore-playbooks on a fixture transcript (#4686).
set -u
cd "$(dirname "$0")/.." || exit 1
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
mkdir -p "$d/p"; cp tests/fixtures/chore-playbooks/transcript.jsonl "$d/p/"
fail=0; N=2026-12-31T12:00:00Z
tools/write-chore-playbooks --dir "$d" --out "$d/o" --now $N >/dev/null || { echo "FAIL run"; exit 1; }
n=$(ls "$d/o" | wc -l); [ "$n" = 5 ] || { echo "FAIL want 5 pages, got $n"; fail=1; }
for f in "$d"/o/*.md; do
  grep -q '^## Steps' "$f" && grep -q '^## Why' "$f" && grep -Eq '^Automation: (dl-|none yet)' "$f" || { echo "FAIL shape $f"; fail=1; }
done
grep -Eq '^    2026-12-31 +1 +1 ' "$d/o/done-already-close.md" || grep -Eq '^    2026-12-31 +2 +1 ' "$d/o/done-already-close.md" || { echo "FAIL numbers"; fail=1; }
tools/write-chore-playbooks --missing --dir "$d" --out "$d/o" --now $N || { echo "FAIL missing with pages"; fail=1; }
rm "$d/o/pr-re-review.md"
m=$(tools/write-chore-playbooks --missing --dir "$d" --out "$d/o" --now $N); rc=$?
[ $rc = 1 ] && echo "$m" | grep -q "pr-re-review" || { echo "FAIL nudge for kind with no page"; fail=1; }
tools/write-chore-playbooks --missing --dir "$d" --out "$d/o" --now 2027-02-01T00:00:00Z || { echo "FAIL window"; fail=1; }
tools/write-chore-playbooks --bogus >/dev/null 2>&1; [ $? = 2 ] || { echo "FAIL bad args"; fail=1; }
h=tools/chore-playbooks-stop-hook
o=$(echo '{}' | $h --dir "$d" --out "$d/o" --now $N)
echo "$o" | grep -q '"decision": "block"' && echo "$o" | grep -q pr-re-review || { echo "FAIL hook blocks"; fail=1; }
o=$(echo '{"stop_hook_active": true}' | $h --dir "$d" --out "$d/o" --now $N)
[ -z "$o" ] || { echo "FAIL hook loop guard"; fail=1; }
tools/write-chore-playbooks --dir "$d" --out "$d/o" --now $N >/dev/null
o=$(echo '{}' | $h --dir "$d" --out "$d/o" --now $N)
[ -z "$o" ] || { echo "FAIL hook quiet when pages exist"; fail=1; }
[ $fail = 0 ] && echo "ok write-chore-playbooks"
exit $fail
