#!/bin/bash
# check-transcript-retention.sh (#4368, part of #4360): live check of the
# EFFECT of set-transcript-retention. cleanupPeriodDays is in
# HOME/.claude/settings.json and no HOME/.claude/projects .jsonl.gz is
# older than 8 days (the cap is 7; one day of slack for the daily job).
# Usage: bash tests/live/check-transcript-retention.sh [HOME_DIR]
# First applies the idempotent script (what the daily job runs) so a
# deploy just before the first daily run is not a false alarm.
# Trade-off (#4381): this can hide a daily job that never runs, since the
# check repairs the settings key itself. The .jsonl.gz age check is not
# affected: the script never deletes or compresses transcripts.
set -u
D=$(cd "$(dirname "$0")/../.." && pwd)
H=${1:-$HOME}
sh "$D/modules/claude/claude-user/set-transcript-retention.sh" "$H" >/dev/null 2>&1
fail=0
if python3 -I -c 'import json,sys;sys.exit(0 if isinstance(json.load(open(sys.argv[1])).get("cleanupPeriodDays"),int) else 1)' "$H/.claude/settings.json" 2>/dev/null; then
    echo "ok   cleanupPeriodDays set in settings.json"
else
    echo "FAIL cleanupPeriodDays missing in $H/.claude/settings.json"; fail=1
fi
old=$(find "$H/.claude/projects" -type f -name '*.jsonl.gz' -mtime +8 2>/dev/null | wc -l)
if [ "$old" = 0 ]; then
    echo "ok   no .jsonl.gz older than 8 days"
else
    echo "FAIL $old .jsonl.gz older than 8 days under $H/.claude/projects"; fail=1
fi
exit $fail
