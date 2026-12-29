#!/bin/bash
# Every background job has a page wiki/howto/job-NAME.md (#3985, part of #1728).
# Jobs: NAME.json in modules/clock/user-jobs.d, and the jobs of
# modules/monitoring/cleanups/run-cleanups.sh (heredoc lines "NAME PERIOD ...").
# tests/job-pages-allowlist.txt names jobs without a page yet; an entry that now
# has a page, or names no job, also fails, so the list only shrinks.
# ROOT overrides the repo root (mutation tests).
root=${ROOT:-$(cd "$(dirname "$0")/.." && pwd)}
cd "$root" || exit 1
allow=tests/job-pages-allowlist.txt
fail=0
{
  for f in modules/clock/user-jobs.d/*.json; do basename "$f" .json; done
  sed -n '/^jobs() {/,/^JOBS$/p' modules/monitoring/cleanups/run-cleanups.sh |
    grep -E '^[a-z][a-z0-9-]+ [0-9]+ ' | cut -d' ' -f1
} | sort -u > "${TMPDIR:-/tmp}/jobs.$$"
trap 'rm -f "${TMPDIR:-/tmp}/jobs.$$"' EXIT
jobs=${TMPDIR:-/tmp}/jobs.$$
[ -s "$jobs" ] || { echo "FAIL: found no jobs"; exit 1; }
while read -r n; do
  if grep -qxF "$n" <(grep -v '^#' $allow); then continue; fi
  p=wiki/howto/job-$n.md
  [ -f "$p" ] || { echo "FAIL: job $n has no page $p (or add it to $allow)"; fail=1; continue; }
  grep -q '^<!-- Index: ' "$p" || { echo "FAIL: $p has no Index line"; fail=1; }
done < "$jobs"
while read -r n; do
  [ -n "$n" ] || continue
  grep -qxF "$n" "$jobs" || { echo "FAIL: allowlist names $n, which is no job"; fail=1; }
  [ ! -f wiki/howto/job-"$n".md ] || { echo "FAIL: $n has a page now: delete it from $allow"; fail=1; }
done < <(grep -v '^#' $allow)
[ $fail = 0 ] && echo "ok: every job has a page or is allowlisted"
exit $fail
