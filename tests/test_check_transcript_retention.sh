#!/bin/bash
# Tests for tests/live/check-transcript-retention.sh (#4368) on a fake HOME.
# shellcheck disable=SC2016,SC2034,SC1091
. "$(dirname "$0")/lib/hermetic-header.sh"
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
X=$D/tests/live/check-transcript-retention.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
t() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
mkdir -p "$T/h1/.claude/projects/p"; touch "$T/h1/.claude/projects/p/new.jsonl.gz"
t "fresh home passes (script sets the key first)" 'bash "$X" "$T/h1" >/dev/null'
t "key now in settings.json" 'grep -q cleanupPeriodDays "$T/h1/.claude/settings.json"'
mkdir -p "$T/h2/.claude/projects/p"; echo '{}' >"$T/h2/.claude/settings.json"
touch -d '9 days ago' "$T/h2/.claude/projects/p/old.jsonl.gz"
t "old gz is pruned first, so it passes" 'bash "$X" "$T/h2" >/dev/null && [ ! -e "$T/h2/.claude/projects/p/old.jsonl.gz" ]'
# a stub script that fixes nothing: the check must see the bad home and fail
mkdir -p "$T/h3/.claude/projects/p"; echo '{"x":1}' >"$T/h3/.claude/settings.json"
touch -d '9 days ago' "$T/h3/.claude/projects/p/old.jsonl.gz"
t "stub script that does nothing: old gz is reported" 'mkdir -p "$T/d3/tests/live" "$T/d3/modules/claude/claude-user"; cp "$X" "$T/d3/tests/live/"; printf "#!/bin/sh\nexit 0\n" >"$T/d3/modules/claude/claude-user/set-transcript-retention.sh"; ! bash "$T/d3/tests/live/check-transcript-retention.sh" "$T/h3" >"$T/out"; grep -q "FAIL cleanupPeriodDays" "$T/out" && grep -q "FAIL 1 .jsonl.gz" "$T/out"'
exit $fail
