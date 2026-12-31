#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4360: the real cleanups job list caps transcripts for the account's own
# HOME: sets cleanupPeriodDays when absent, deletes old .jsonl.gz, keeps an
# owner value. Runs the REAL job line from run-cleanups.sh on a fake HOME.
# ROOT overrides the repo root (mutation checks).
set -u
D=${ROOT:-$(cd "$(dirname "$0")/.." && pwd)}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
real=$(awk '/^  cat <<JOBS/{f=1;next} /^JOBS/{f=0} f' "$D/modules/monitoring/cleanups/run-cleanups.sh")
printf '%s\n' "$real" | grep '^set-transcript-retention ' >"$T/jobs"
ok "job line present, daily" 'grep -q "^set-transcript-retention 86400 " "$T/jobs"'
mk() { mkdir -p "$1/.claude/projects/p"; touch -d '10 days ago' "$1/.claude/projects/p/old.jsonl.gz"
  touch "$1/.claude/projects/p/new.jsonl.gz"; }
run() { HOME=$1 CLEANUPS_ROOT=$D CLEANUPS_STATE=$1/st CLEANUPS_JOBS=$T/jobs bash "$D/modules/monitoring/cleanups/run-cleanups.sh" >/dev/null 2>&1; }
# the job file holds $R and $HOME unexpanded (the script's heredoc expands them): expand here
sed -i "s|\$R|$D|g; s|\$HOME|$T/h1|g" "$T/jobs"
mk "$T/h1"
run "$T/h1"
ok "key set to 7" '[ "$(python3 -I -c "import json,sys;print(json.load(open(sys.argv[1]))[\"cleanupPeriodDays\"])" "$T/h1/.claude/settings.json")" = 7 ]'
ok "old .jsonl.gz deleted" '[ ! -e "$T/h1/.claude/projects/p/old.jsonl.gz" ]'
ok "new .jsonl.gz kept" '[ -e "$T/h1/.claude/projects/p/new.jsonl.gz" ]'
sed -i "s|$T/h1|$T/h2|g" "$T/jobs"
mk "$T/h2"; echo '{"cleanupPeriodDays": 14}' >"$T/h2/.claude/settings.json"
run "$T/h2"
ok "owner value 14 kept" 'grep -q 14 "$T/h2/.claude/settings.json" && ! grep -q "\"cleanupPeriodDays\": 7" "$T/h2/.claude/settings.json"'
ok "old file still deleted with owner value" '[ ! -e "$T/h2/.claude/projects/p/old.jsonl.gz" ]'
ok "worker prep calls the script (accounts without cleanups.timer)" 'grep -q "set-transcript-retention.sh" "$D/tools/run-worker-start-prep"'
[ $fails = 0 ] && echo "all ok" || { echo "$fails failed"; exit 1; }
