#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Test tools/count-hand-chores on the fixture transcript (#4580).
set -u
cd "$(dirname "$0")/.." || exit 1
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
mkdir -p "$d/p"; cp tests/fixtures/hand-chores/transcript.jsonl "$d/p/"
fail=0
out=$(tools/count-hand-chores --dir "$d" --now 2026-12-30T12:00:00Z) || { echo "FAIL exit"; exit 1; }
want() { # chore calls minutes
  echo "$out" | grep -Eq "^all +$1 +$2 +[0-9.]+% +$3\$" || { echo "FAIL $1: want $2 calls $3 min"; echo "$out"; fail=1; }
}
want code-read 3 14.0
want pr-review 2 4.0
want board 1 2.0
want items 1 2.0
want alarm-dig 1 2.0
want delegate 1 2.0
want qa-notes 1 2.0
want evidence 1 2.0
want worktrees 1 2.0
want cleanup 1 2.0
want steps 1 2.0
want edit-wiki 1 2.0
want other-bash 1 0.0
echo "$out" | grep -Eq '^all +TOTAL +16 +38.0$' || { echo "FAIL total (a line with no timestamp must be skipped)"; fail=1; }
# other-bash stays under 10 percent of calls
echo "$out" | awk '$2=="other-bash"{gsub("%","",$4); if ($4+0 >= 10) exit 1}' || { echo "FAIL other-bash >= 10%"; fail=1; }
# window: nothing in the last 24 h of a later "now"
tools/count-hand-chores --dir "$d" --now 2027-01-05T00:00:00Z | grep -Eq 'TOTAL +0 ' || { echo "FAIL window"; fail=1; }
# per day column
tools/count-hand-chores --dir "$d" --now 2026-12-30T12:00:00Z --by-day | grep -q '^2026-12-30 ' || { echo "FAIL by-day"; fail=1; }
tools/count-hand-chores --bogus >/dev/null 2>&1; [ $? -eq 2 ] || { echo "FAIL bad args exit"; fail=1; }
[ $fail -eq 0 ] && echo "ok count-hand-chores"
exit $fail
