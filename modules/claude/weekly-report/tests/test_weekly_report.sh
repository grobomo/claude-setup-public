#!/bin/bash
# #1864: weekly-report.timer runs 5 report jobs, each on its own old
# schedule, in turn, under one lock; a failure still raises OnFailure=.
# Fake job scripts in a fake root; nothing real runs.
# shellcheck disable=SC2016,SC2034,SC2317
set -u
M=$(cd "$(dirname "$0")/.." && pwd)
R=$(cd "$M/../../.." && pwd)
P=$M/run-weekly-report.py
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
t() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
F=$T/root
for f in modules/claude/daily-reflection/run-daily-reflection.py \
  modules/claude/daily-reflection/post-daily-reflection.py \
  modules/monitoring/security-digest/post-security-digest.py \
  tools/post-major-digest \
  modules/claude/continuous-work/run-weekly-process-note.sh \
  modules/monitoring/review-rcas/review-rcas.py; do
  mkdir -p "$F/$(dirname "$f")"
  printf '#!/bin/sh\necho %s >> "$LOG"\nexit 0\n' "${f##*/}" > "$F/$f"
  case $f in *.py) printf 'import os\nopen(os.environ["LOG"],"a").write("%s\\n")\n' "${f##*/}" > "$F/$f";; esac
  chmod +x "$F/$f"
done
mkdir -p "$T/on"
for j in daily-reflection post-security-digest major-digest weekly-process-note review-rcas; do : > "$T/on/$j"; done
export LOG=$T/log TZ=America/Chicago WEEKLY_REPORT_ROOT=$F \
  WEEKLY_REPORT_ENABLE_DIR=$T/on WEEKLY_REPORT_STATE_DIR=$T/st \
  WEEKLY_REPORT_SCOPE=0 SIGNALS_ISSUE=
run() { : > "$LOG"; WEEKLY_REPORT_NOW=$1 /usr/bin/python3 -I "$P" >"$T/out" 2>&1; }
ran() { sort "$LOG" | tr '\n' ' '; }
run 2026-12-21T08:30:00-06:00; rc=$?
t "1 first run: stamps only, nothing runs" '[ $rc = 0 ] && [ ! -s "$LOG" ] && [ "$(ls "$T/st" | wc -l)" = 5 ]'
# last runs: Sunday 2026-12-20 10:00 Chicago
for j in daily-reflection post-security-digest major-digest weekly-process-note review-rcas; do
  date -d 2026-12-20T10:00:00-06:00 +%s > "$T/st/$j.last"; done
run 2026-12-21T08:30:00-06:00; rc=$?
t "2 Mon 08:30: reflection, security, digest, note run; RCA review not" '[ $rc = 0 ] && [ "$(ran)" = "post-daily-reflection.py post-major-digest post-security-digest.py run-daily-reflection.py run-weekly-process-note.sh " ]'
run 2026-12-21T08:40:00-06:00
t "3 same slot again: nothing runs" '[ ! -s "$LOG" ]'
run 2026-12-21T18:05:00-06:00
t "4 18:05: only the major digest" '[ "$(ran)" = "post-major-digest " ]'
run 2026-12-27T09:01:00-06:00
t "5 next Sun 09:01 (catch-up): RCA review once, daily jobs once" '[ "$(ran)" = "post-daily-reflection.py post-major-digest post-security-digest.py review-rcas.py run-daily-reflection.py " ]'
# #3298: major-digest is skipped under replies new; runs under old, shadow, no tool
mkdir -p "$F/tools"
for w in new retired old shadow; do
  printf '#!/bin/sh\n[ "$1 $2" = "is-new replies" ] && { [ %s = new ] || [ %s = retired ]; }\n' $w $w > "$F/tools/cutover"; chmod +x "$F/tools/cutover"
  date -d 2026-12-21T10:00:00-06:00 +%s > "$T/st/major-digest.last"
  run 2026-12-21T18:05:00-06:00
  case $w in new|retired) e="";; *) e="post-major-digest ";; esac
  t "5b replies $w: major-digest step $([ -z "$e" ] && echo skipped || echo runs)" '[ "$(ran)" = "$e" ]'
done
rm "$F/tools/cutover"
date -d 2026-12-21T10:00:00-06:00 +%s > "$T/st/major-digest.last"; run 2026-12-21T18:05:00-06:00
t "5c no switch tool reads as old: digest runs" '[ "$(ran)" = "post-major-digest " ]'
printf '#!/bin/sh\necho post-major-digest >> "$LOG"\nexit 3\n' > "$F/tools/post-major-digest"
rm "$T/on/post-security-digest"
run 2026-12-28T08:30:00-06:00; rc=$?
t "6 a failed job: the next still runs, exit 1, FAIL named" '[ $rc = 1 ] && grep -q run-weekly-process-note.sh "$LOG" && grep -q "FAIL major-digest" "$T/out"'
t "7 a job turned off does not run" '! grep -q post-security-digest "$LOG"'
: > "$LOG"; WEEKLY_REPORT_NOW=2026-12-28T08:31:00-06:00 /usr/bin/python3 -I "$P" --now review-rcas >/dev/null 2>&1
t "8 --now runs one job at once" '[ "$(ran)" = "review-rcas.py " ]'
# installer first run (#1864 review): --now loads the unit's env files
SD=$F/modules/monitoring/security-digest/post-security-digest.py
printf 'import os\nopen(os.environ["LOG"],"a").write(os.environ.get("DIGEST_REPO","-")+" "+os.environ.get("DIGEST_ISSUE","-")+"\\n")\n' > "$SD"
mkdir -p "$T/h/.config/claude-setup"
printf 'DIGEST_REPO=o/r\nDIGEST_ISSUE=7\n' > "$T/h/.config/claude-setup/security-digest.env"
: > "$LOG"; env -u DIGEST_REPO -u DIGEST_ISSUE HOME=$T/h /usr/bin/python3 -I "$P" --now post-security-digest >/dev/null 2>&1; rc=$?
t "8b --now reads security-digest.env" '[ $rc = 0 ] && [ "$(cat "$LOG")" = "o/r 7" ]'
: > "$LOG"; DIGEST_REPO=x/y HOME=$T/h /usr/bin/python3 -I "$P" --now post-security-digest >/dev/null 2>&1
t "8c a set value wins over the file" '[ "$(cat "$LOG")" = "x/y 7" ]'
S=$M/weekly-report.service
t "9 one lock: one ExecStart, under flock" '[ "$(grep -c ^ExecStart= "$S")" = 1 ] && grep -q "^ExecStart=/usr/bin/flock -w [0-9]* %h/.cache/weekly-report.lock " "$S"'
t "10 OnFailure= raises pain" 'grep -qx "OnFailure=weekly-report-failed.service" "$S" && [ -f "$M/weekly-report-failed.service" ]'
t "11 timer keeps every old slot, persistent" 'grep -qx "OnCalendar=\*-\*-\* 05,08,18:00:00 America/Chicago" "$M/weekly-report.timer" && grep -qx "OnCalendar=\*-\*-\* 07:00:00" "$M/weekly-report.timer" && grep -qx "OnCalendar=Sun \*-\*-\* 09:00:00 America/Chicago" "$M/weekly-report.timer" && grep -qx Persistent=true "$M/weekly-report.timer"'
t "13b usage job is listed hourly, env file loaded by the unit (#1948)" 'grep -q "^claude-usage-report" "$T/l" 2>/dev/null || /usr/bin/python3 -I "$P" --list | grep -q "^claude-usage-report"; grep -qx "EnvironmentFile=-%h/.config/claude-setup/usage-report.env" "$S" && grep -qx "OnCalendar=hourly" "$M/weekly-report.timer"'
old='daily-reflection|major-digest|post-security-digest|review-rcas|weekly-process-note'
t "12 old units gone from modules and installers" '[ -z "$(cd "$R/modules" && ls */*/*.timer */*/*.service | grep -E "/($old)\.(timer|service)$")" ] && ! grep -rqE "enable --now ($old)\.timer|cp .*($old)\.(timer|service)" "$R/modules" --include=*.sh'
t "13 job commands are the old ones" '/usr/bin/python3 -I "$P" --list > "$T/l"; grep -q "run-daily-reflection.py" "$T/l" && grep -q "post-daily-reflection.py" "$T/l" && grep -q "report-worker-signals 7" "$T/l"'
t "15 old claude-usage-report.timer is retired (#2575)" 'grep -qx "claude-usage-report weekly-report.timer 1948" "$R/modules/claude/continuous-work/retired-units.d/claude-usage-report"'
if command -v systemd-analyze >/dev/null; then
  for e in "*-*-* 05,08,18:00:00 America/Chicago" "*-*-* 07:00:00" "Sun *-*-* 09:00:00 America/Chicago"; do
    t "14 calendar valid: $e" 'systemd-analyze calendar "$e" >/dev/null 2>&1'
  done
fi
exit $fail
