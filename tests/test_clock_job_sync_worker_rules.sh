#!/bin/bash
# Test for the clock user job sync-worker-rules (#2654): hourly manifest;
# with a fake WORKER_RUN and a changed RULES file the job runs --fix once,
# a second run copies nothing; remote workers (not in getent) are skipped.
D=$(cd "$(dirname "$0")/.." && pwd)
J=${J:-"$D/modules/clock/user-jobs.d"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
chk "manifest: every 4 ticks, timeout 120" \
  "python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); sys.exit(0 if m==dict(every=4,timeout=120) else 1)' '$J/sync-worker-rules.json'"
chk "job is executable" "[ -x '$J/sync-worker-rules' ]"
chk "job listed by jobs.py" \
  "CLOCK_JOBS_DIR='$J' python3 -I '$D/modules/clock/jobs.py' --list-jobs | grep -q '^sync-worker-rules'"
mkdir -p "$T/home/.claude"
printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "%s/calls"\nHOME="%s/home" exec "$@"\n' "$T" "$T" > "$T/fakerun"
chmod +x "$T/fakerun"
printf 'my rules v1\n' > "$T/rules"
printf 'block head\nblock body\n' > "$T/block"
run() { RULES="$T/rules" BLOCK="$T/block" WORKER_RUN="$T/fakerun" SYNC_WORKERS="claude2" "$J/sync-worker-rules" 2>"$T/err"; }
copies() { grep -c 'mv ' "$T/calls" 2>/dev/null || true; }
out=$(run)
chk "differs: prints rules synced: claude2" "[ \"$out\" = 'rules synced: claude2' ]"
chk "differs: one copy" "[ \"\$(copies)\" = 1 ]"
chk "worker file has my rules" "grep -qx 'my rules v1' '$T/home/.claude/CLAUDE.md'"
out=$(run)
chk "same: prints nothing" "[ -z \"$out\" ]"
chk "same: no second copy" "[ \"\$(copies)\" = 1 ]"
printf 'my rules v2\n' > "$T/rules"
out=$(run)
chk "changed again: synced and 2 copies" "[ \"$out\" = 'rules synced: claude2' ] && [ \"\$(copies)\" = 2 ]"
out=$(SYNC_WORKERS="" run)
chk "no local workers: nothing happens" "[ -z \"$out\" ] && [ \"\$(copies)\" = 2 ]"
chk "job exits 0 on a failing tool" "SYNC_TOOL=/bin/false SYNC_WORKERS=claude2 '$J/sync-worker-rules' 2>/dev/null"
echo "passed $P, failed $F"
[ "$F" = 0 ]
